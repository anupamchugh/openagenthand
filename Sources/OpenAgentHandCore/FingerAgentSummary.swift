import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Bounded summary of recent bridge/MacItWork events for a single robot-hand finger,
/// designed to feed on-device Apple Foundation Models without leaking raw prompts or secrets.
public struct FingerEventSummary: Codable, Equatable, Sendable {
    public let roleName: String
    public let stateLabel: String
    public let recentDetails: [String]

    public init(roleName: String, stateLabel: String, recentDetails: [String]) {
        self.roleName = roleName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.stateLabel = stateLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recentDetails = recentDetails
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .suffix(20)
            .map { String($0.prefix(160)) }
    }

    public var renderedDigest: String {
        let header = "Finger role: \(roleName) | Current state: \(stateLabel)"
        guard !recentDetails.isEmpty else {
            return "\(header)\nRecent events: none"
        }
        let lines = recentDetails.map { "- \($0)" }.joined(separator: "\n")
        return "\(header)\nRecent events:\n\(lines)"
    }
}

/// Safe, approval-first next-step proposal shown on a pinched finger's card.
public struct FingerActionPlan: Codable, Equatable, Sendable {
    public let headline: String
    public let summary: String
    public let suggestedChips: [String]
    public let requiresExplicitApproval: Bool

    public init(
        headline: String,
        summary: String,
        suggestedChips: [String],
        requiresExplicitApproval: Bool = true
    ) {
        self.headline = headline
        self.summary = summary
        self.suggestedChips = Array(suggestedChips.prefix(4))
        self.requiresExplicitApproval = requiresExplicitApproval
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
extension FingerEventSummary: PromptRepresentable {
    public var promptRepresentation: Prompt {
        Prompt {
            renderedDigest
        }
    }
}

@available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
@Generable
public struct GeneratedFingerActionPlan: Equatable, Sendable {
    @Guide(description: "Short 3-to-6-word status headline for the pinched finger.")
    public var headline: String

    @Guide(description: "One concise sentence summarizing what happened on this finger.")
    public var summary: String

    @Guide(description: "Up to 3 short action chip labels the owner can tap.", .maximumCount(3))
    public var suggestedChips: [String]

    public func toPlan() -> FingerActionPlan {
        FingerActionPlan(
            headline: headline,
            summary: summary,
            suggestedChips: suggestedChips,
            requiresExplicitApproval: true
        )
    }
}
#endif

/// Summarizes a pinched finger's recent event stream on-device via Apple Foundation Models,
/// falling back deterministically when Apple Intelligence is unavailable.
public enum FingerAgentCoach {
    public static func summarize(_ summary: FingerEventSummary) async -> FingerActionPlan {
        let fallback = deterministicPlan(for: summary)
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard case .available = model.availability else { return fallback }
            do {
                let session = LanguageModelSession(
                    model: model,
                    instructions: Instructions {
                        "You summarize one agent finger in Open Agent Hand."
                        "Use only the supplied event labels. Never invent commands or claim an action already ran."
                    }
                )
                return try await session.respond(generating: GeneratedFingerActionPlan.self) {
                    summary
                }.content.toPlan()
            } catch {
                return fallback
            }
        }
        #endif
        return fallback
    }

    public static func deterministicPlan(for summary: FingerEventSummary) -> FingerActionPlan {
        let lowerState = summary.stateLabel.lowercased()
        if lowerState.contains("fail") || lowerState.contains("error") {
            return FingerActionPlan(
                headline: "\(summary.roleName) needs attention",
                summary: summary.recentDetails.last ?? "The latest run reported a failure.",
                suggestedChips: ["Inspect failure", "Rerun command", "Clear feed"],
                requiresExplicitApproval: true
            )
        }
        if lowerState.contains("wait") || lowerState.contains("need") {
            return FingerActionPlan(
                headline: "\(summary.roleName) is waiting on you",
                summary: summary.recentDetails.last ?? "Review the pending decision before approving.",
                suggestedChips: ["Open Needs You", "Inspect log"],
                requiresExplicitApproval: true
            )
        }
        return FingerActionPlan(
            headline: "\(summary.roleName): \(summary.stateLabel)",
            summary: summary.recentDetails.last ?? "No recent events recorded on this finger.",
            suggestedChips: ["Inspect events", "Send message"],
            requiresExplicitApproval: true
        )
    }
}
