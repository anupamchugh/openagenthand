import Foundation
import OpenAgentHandCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Proposes a short flight plan made only of typed commands. The on-device model drafts it when
/// available; otherwise a fixed demo plan stands in. Either way the user approves before it runs.
enum FlightPlanner {
    struct Result {
        let plan: DroneFlightPlan
        let source: String
    }

    static func propose(goal: String, fleet: DroneFleet) async -> Result {
        #if canImport(FoundationModels)
        if #available(iOS 26, macOS 26, *), SystemLanguageModel.default.isAvailable,
           let plan = try? await modelPlan(goal: goal, fleet: fleet) {
            return Result(plan: plan, source: "On-device model")
        }
        #endif
        return Result(plan: demoPlan(for: fleet), source: "Demo plan (on-device model unavailable)")
    }

    /// Climb, nudge forward and come home with the first craft that is flying.
    static func demoPlan(for fleet: DroneFleet) -> DroneFlightPlan {
        let craft = fleet.crafts.first(where: \.isAirborne)?.kind ?? .saucer
        return DroneFlightPlan([.init(craft, .climb), .init(craft, .nudgeForward), .init(craft, .nudgeForward), .init(craft, .returnHome)])
    }

    #if canImport(FoundationModels)
    @available(iOS 26, macOS 26, *)
    private static func modelPlan(goal: String, fleet: DroneFleet) async throws -> DroneFlightPlan {
        let flying = fleet.crafts.filter(\.isAirborne).map(\.kind.rawValue).joined(separator: ", ")
        let session = LanguageModelSession(instructions: """
            You plan short flights for five toy craft in a simulator: saucer, frisbee, spaceship, quadcopter, lantern.
            Use at most 6 steps. Only craft that are already flying can move. Never take off and never stop.
            Finish every craft you move with hover, land or returnHome.
            """)
        let response = try await session.respond(
            to: "Flying now: \(flying.isEmpty ? "none" : flying). Goal: \(goal)",
            generating: GeneratedFlightPlan.self
        )
        return try DroneFlightPlan(parsing: response.content.steps.map { "\($0.craft) \($0.command)" }.joined(separator: "\n"))
    }
    #endif
}

#if canImport(FoundationModels)
@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedFlightPlan {
    @Guide(description: "The steps in order", .maximumCount(6))
    var steps: [GeneratedFlightStep]
}

@available(iOS 26, macOS 26, *)
@Generable
struct GeneratedFlightStep {
    @Guide(.anyOf(["saucer", "frisbee", "spaceship", "quadcopter", "lantern"]))
    var craft: String
    @Guide(.anyOf(["hover", "nudgeForward", "climb", "descend", "land", "returnHome"]))
    var command: String
}
#endif
