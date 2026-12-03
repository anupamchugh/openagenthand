import Foundation
import Observation
import OpenAgentHandCore

/// Owns the simulated fleet and turns buttons, gestures and approved plans into typed commands.
@MainActor
@Observable
final class FleetStore {
    let link = SimulatedDroneLink()
    private(set) var fleet = DroneFleet()
    var selected: CraftKind = .saucer
    private(set) var status = "All craft are on their pads. Press Take off to start."
    private(set) var lastGesture: DroneGesture?
    private(set) var proposal: DroneFlightPlan?
    private(set) var proposalProblems: [DroneFlightPlan.Problem] = []
    private(set) var proposalSource = ""
    private(set) var isPlanning = false
    private(set) var runningStep: Int?

    private let runID = UUID()
    private var router = DroneGestureRouter()
    private var pinches = PinchRecognizer()
    private var watchdog = DroneWatchdog()
    private var watching = false
    private var planTask: Task<Void, Never>?

    var snapshot: AgentSnapshot { fleet.snapshot(runID: runID) }

    // MARK: Commands

    func takeOffAll() {
        Task {
            try? await link.takeOff(nil)
            status = "Taking off · every craft rises to hover"
            refresh()
        }
    }

    func send(_ command: DroneCommand, source: String = "Button") {
        let craft = selected
        if command == .stop { cancelPlan() }
        Task {
            try? await link.send(command, to: craft)
            status = command == .stop
                ? "\(source) · stop · every craft holds still. Open palm to resume."
                : "\(source) · \(command.title.lowercased()) · \(craft.title)"
            refresh()
        }
    }

    /// Advances the simulation one frame and runs the watchdog.
    func tick(seconds: Double, instantly: Bool) {
        link.advance(by: seconds, instantly: instantly)
        if watching, watchdog.check(at: ProcessInfo.processInfo.systemUptime) {
            link.holdAll()
            cancelPlan()
            status = "No hand for 0.5 s · every craft hovers"
        }
        refresh()
    }

    // MARK: Camera

    func cameraStarted() {
        watching = true
        watchdog.start(at: ProcessInfo.processInfo.systemUptime)
        router = DroneGestureRouter()
        pinches = PinchRecognizer()
    }

    func cameraStopped() {
        watching = false
        lastGesture = nil
    }

    func handle(_ frame: CameraCapture.Frame) {
        if frame.hand != nil { watchdog.handSeen(at: frame.time) }
        if let agent = pinches.update(frame.hand, at: frame.time) {
            selected = CraftKind(agent: agent)
            status = "Pinch · selected \(selected.title) on the \(agent.finger.lowercased()) finger"
            return
        }
        let gesture = frame.hand.flatMap(DroneGesture.init)
        lastGesture = gesture
        if let command = router.update(gesture, at: frame.time) {
            send(command, source: "Gesture")
        }
    }

    // MARK: Plans

    func propose(goal: String) {
        isPlanning = true
        Task {
            let result = await FlightPlanner.propose(goal: goal, fleet: fleet)
            proposal = result.plan
            proposalSource = result.source
            proposalProblems = result.plan.problems(startingFrom: fleet)
            isPlanning = false
        }
    }

    func dismissProposal() {
        proposal = nil
        proposalProblems = []
    }

    /// Runs the approved plan one step at a time, waiting for each craft to settle.
    func approveProposal() {
        guard let plan = proposal, plan.problems(startingFrom: fleet).isEmpty else { return }
        proposal = nil
        planTask = Task {
            for (offset, step) in plan.steps.enumerated() {
                guard !Task.isCancelled else { break }
                runningStep = offset + 1
                try? await link.send(step.command, to: step.craft)
                status = "Plan step \(offset + 1) of \(plan.steps.count) · \(step.craft.title) \(step.command.title.lowercased())"
                for _ in 0..<80 where link.current[step.craft].phase == .moving {
                    try? await Task.sleep(for: .milliseconds(100))
                    if Task.isCancelled { break }
                }
            }
            if !Task.isCancelled { status = "Plan finished" }
            runningStep = nil
        }
    }

    private func cancelPlan() {
        planTask?.cancel()
        planTask = nil
        runningStep = nil
    }

    private func refresh() {
        let current = link.current
        if current != fleet { fleet = current }
    }
}
