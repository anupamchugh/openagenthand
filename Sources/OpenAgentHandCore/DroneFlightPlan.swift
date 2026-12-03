import Foundation

public struct DroneFlightStep: Codable, Equatable, Sendable {
    public var craft: CraftKind
    public var command: DroneCommand

    public init(_ craft: CraftKind, _ command: DroneCommand) {
        self.craft = craft
        self.command = command
    }
}

/// A short list of typed commands an agent proposes and the user approves before it runs.
public struct DroneFlightPlan: Codable, Equatable, Sendable {
    public static let maximumSteps = 8

    public enum Problem: Error, Equatable, Sendable {
        case empty
        case tooLong(Int)
        case unknownStep(String)
        /// Stop belongs to the user's fist, not to a plan.
        case containsStop(step: Int)
        /// Plans cannot take off; the craft must already be flying.
        case craftGrounded(CraftKind, step: Int)
        case aboveCeiling(CraftKind, step: Int)
        /// Each craft must finish hovering, landed or home.
        case unsafeEnding(CraftKind)
    }

    public var steps: [DroneFlightStep]

    public init(_ steps: [DroneFlightStep]) {
        self.steps = steps
    }

    /// Reads lines or semicolon-separated steps such as `saucer climb; frisbee nudgeForward`.
    public init(parsing text: String) throws(Problem) {
        var steps: [DroneFlightStep] = []
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == ";" || $0 == "," }) {
            let words = raw.split(separator: " ").map { String($0) }
            guard !words.isEmpty else { continue }
            guard words.count == 2,
                  let craft = CraftKind(rawValue: words[0].lowercased()),
                  let command = DroneCommand.allCases.first(where: { $0.rawValue.lowercased() == words[1].lowercased() })
            else { throw .unknownStep(raw.trimmingCharacters(in: .whitespaces)) }
            steps.append(DroneFlightStep(craft, command))
        }
        self.init(steps)
    }

    /// Every problem with running this plan from `fleet`, found by flying it in a copy.
    public func problems(startingFrom fleet: DroneFleet) -> [Problem] {
        guard !steps.isEmpty else { return [.empty] }
        var problems: [Problem] = []
        if steps.count > Self.maximumSteps { problems.append(.tooLong(steps.count)) }
        var trial = fleet
        var lastCommand: [CraftKind: DroneCommand] = [:]
        for (offset, step) in steps.enumerated() {
            let number = offset + 1
            if step.command == .stop {
                problems.append(.containsStop(step: number))
                continue
            }
            guard trial[step.craft].isAirborne else {
                problems.append(.craftGrounded(step.craft, step: number))
                continue
            }
            if step.command == .climb, trial[step.craft].position.y + fleet.limits.stepDistance > fleet.limits.ceiling + 1e-9 {
                problems.append(.aboveCeiling(step.craft, step: number))
            }
            trial.apply(step.command, to: step.craft)
            trial.advance(by: 0, instantly: true)
            lastCommand[step.craft] = step.command
        }
        for kind in CraftKind.allCases {
            if let last = lastCommand[kind], ![.hover, .land, .returnHome].contains(last) {
                problems.append(.unsafeEnding(kind))
            }
        }
        return problems
    }
}
