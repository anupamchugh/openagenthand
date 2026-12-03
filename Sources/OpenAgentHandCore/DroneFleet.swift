import Foundation

/// The five simulated craft, one per finger.
public enum CraftKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case saucer, frisbee, spaceship, quadcopter, lantern

    public var id: Self { self }

    public init(agent: Agent) {
        self = switch agent {
        case .coordinator: .saucer
        case .researcher: .frisbee
        case .builder: .spaceship
        case .reviewer: .quadcopter
        case .tester: .lantern
        }
    }

    public var agent: Agent {
        switch self {
        case .saucer: .coordinator
        case .frisbee: .researcher
        case .spaceship: .builder
        case .quadcopter: .reviewer
        case .lantern: .tester
        }
    }

    public var title: String {
        switch self {
        case .saucer: "Saucer"
        case .frisbee: "Frisbee"
        case .spaceship: "Spaceship"
        case .quadcopter: "Quadcopter"
        case .lantern: "Lantern"
        }
    }
}

/// Distances in metres, speeds in metres per second. y points up; forward is −z.
public struct DroneLimits: Equatable, Sendable {
    public var hoverAltitude = 1.0
    public var lowestHover = 0.3
    public var ceiling = 2.0
    /// Horizontal distance a craft may stray from its home pad.
    public var tether = 2.5
    /// How far one nudge, climb or descent moves.
    public var stepDistance = 0.4
    public var speed = 0.5

    public init() {}
}

public struct CraftState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable {
        case grounded, hovering, moving, stopped
    }

    public let kind: CraftKind
    public let home: SIMD3<Double>
    public internal(set) var position: SIMD3<Double>
    public internal(set) var target: SIMD3<Double>
    public internal(set) var phase: Phase = .grounded
    public internal(set) var lastCommand: DroneCommand?
    /// Set by return home: descend once the craft is over its pad.
    var landsOnArrival = false

    init(kind: CraftKind, home: SIMD3<Double>) {
        self.kind = kind
        self.home = home
        position = home
        target = home
    }

    public var isAirborne: Bool { phase != .grounded }

    public var summary: String {
        let altitude = String(format: "%.1f m", position.y)
        return switch phase {
        case .grounded: "\(kind.title) · on its pad"
        case .hovering: "\(kind.title) · hovering at \(altitude)"
        case .moving: "\(kind.title) · \(lastCommand?.title.lowercased() ?? "moving") · \(altitude)"
        case .stopped: "\(kind.title) · stopped at \(altitude) · open palm to resume"
        }
    }
}

/// A deterministic fleet simulation. Commands set targets; `advance` moves craft toward them.
public struct DroneFleet: Equatable, Sendable {
    public let limits: DroneLimits
    public private(set) var crafts: [CraftState]
    public var selected: CraftKind = .saucer

    public init(limits: DroneLimits = DroneLimits()) {
        self.limits = limits
        let spacing = 0.9
        crafts = CraftKind.allCases.enumerated().map { index, kind in
            CraftState(kind: kind, home: [(Double(index) - 2) * spacing, 0, 0])
        }
    }

    public subscript(kind: CraftKind) -> CraftState {
        crafts[index(kind)]
    }

    /// Lifts one craft, or all of them, to hover altitude. Only the take-off button calls this.
    public mutating func takeOff(_ kind: CraftKind? = nil) {
        for i in crafts.indices where kind == nil || crafts[i].kind == kind {
            guard crafts[i].phase == .grounded else { continue }
            crafts[i].target = crafts[i].position + [0, limits.hoverAltitude, 0]
            crafts[i].phase = .moving
            crafts[i].lastCommand = nil
        }
    }

    /// Applies a command. `stop` always halts the whole fleet, whichever craft is named.
    public mutating func apply(_ command: DroneCommand, to kind: CraftKind) {
        if command == .stop {
            for i in crafts.indices where crafts[i].isAirborne {
                halt(i, as: .stopped)
                crafts[i].lastCommand = .stop
            }
            return
        }
        let i = index(kind)
        var craft = crafts[i]
        // Gestures never take off, and a stopped craft only resumes through hover, land or home.
        guard craft.isAirborne else { return }
        if craft.phase == .stopped, ![.hover, .land, .returnHome].contains(command) { return }
        craft.landsOnArrival = false
        switch command {
        case .hover:
            craft.target = craft.position
        case .nudgeForward:
            craft.target = clampedToTether(craft.position + [0, 0, -limits.stepDistance], home: craft.home)
        case .climb:
            craft.target = craft.position
            craft.target.y = min(craft.position.y + limits.stepDistance, limits.ceiling)
        case .descend:
            craft.target = craft.position
            craft.target.y = max(craft.position.y - limits.stepDistance, limits.lowestHover)
        case .land:
            craft.target = [craft.position.x, 0, craft.position.z]
        case .returnHome:
            craft.target = [craft.home.x, max(craft.position.y, limits.lowestHover), craft.home.z]
            craft.landsOnArrival = true
        case .stop:
            break
        }
        craft.lastCommand = command
        craft.phase = craft.target == craft.position ? .hovering : .moving
        crafts[i] = craft
    }

    /// The watchdog's response: every moving craft holds where it is.
    public mutating func holdAll() {
        for i in crafts.indices where crafts[i].phase == .moving {
            halt(i, as: .hovering)
            crafts[i].lastCommand = .hover
        }
    }

    /// Moves every craft toward its target. With `instantly` (Reduce Motion), craft jump there.
    public mutating func advance(by seconds: Double, instantly: Bool = false) {
        for i in crafts.indices where crafts[i].phase == .moving {
            var craft = crafts[i]
            let offset = craft.target - craft.position
            let distance = (offset * offset).sum().squareRoot()
            let reach = limits.speed * max(seconds, 0)
            if instantly || distance <= reach {
                craft.position = craft.target
                if craft.landsOnArrival {
                    craft.landsOnArrival = false
                    craft.target.y = 0
                    if instantly { craft.position = craft.target }
                }
                if craft.position == craft.target {
                    craft.phase = craft.position.y <= 0 ? .grounded : .hovering
                }
            } else {
                craft.position += offset / distance * reach
            }
            crafts[i] = craft
        }
    }

    /// One event per craft, in finger order, so each finger shows its craft's state.
    public func snapshot(runID: UUID) -> AgentSnapshot {
        AgentSnapshot(runID: runID, events: crafts.enumerated().map { offset, craft in
            let phase: AgentEvent.Phase = switch craft.phase {
            case .grounded: .done
            case .hovering: .waiting
            case .moving: .working
            case .stopped: .failed
            }
            return AgentEvent(id: offset + 1, agent: craft.kind.agent, phase: phase, detail: String(craft.summary.prefix(100)))
        })
    }

    private func index(_ kind: CraftKind) -> Int {
        CraftKind.allCases.firstIndex(of: kind)!
    }

    private mutating func halt(_ i: Int, as phase: CraftState.Phase) {
        crafts[i].target = crafts[i].position
        crafts[i].landsOnArrival = false
        crafts[i].phase = phase
    }

    private func clampedToTether(_ point: SIMD3<Double>, home: SIMD3<Double>) -> SIMD3<Double> {
        let flat = SIMD2(point.x - home.x, point.z - home.z)
        let length = (flat * flat).sum().squareRoot()
        guard length > limits.tether else { return point }
        let clamped = flat / length * limits.tether
        return [home.x + clamped.x, point.y, home.z + clamped.y]
    }
}
