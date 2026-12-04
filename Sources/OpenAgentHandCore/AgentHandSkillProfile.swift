import Foundation

/// The five finger-bound agent roles for Open Agent Hand.
public enum AgentHandRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case chugyCoordinator
    case breaklineMovement
    case swiggyCommerce
    case checkmateCouncil
    case orbitsPlaces

    public var id: Self { self }

    public var displayName: String {
        switch self {
        case .chugyCoordinator: "Chugy Coordinator"
        case .breaklineMovement: "Breakline Movement"
        case .swiggyCommerce: "Swiggy Commerce"
        case .checkmateCouncil: "Checkmate Council"
        case .orbitsPlaces: "Orbits Places"
        }
    }

    public var finger: String {
        switch self {
        case .chugyCoordinator: "Thumb"
        case .breaklineMovement: "Index"
        case .swiggyCommerce: "Middle"
        case .checkmateCouncil: "Ring"
        case .orbitsPlaces: "Little"
        }
    }

    /// Bridges to the existing 5-finger `Agent` enum used by `HandPose` and `PinchRecognizer`.
    public var legacyAgent: Agent {
        switch self {
        case .chugyCoordinator: .coordinator
        case .breaklineMovement: .researcher
        case .swiggyCommerce: .builder
        case .checkmateCouncil: .reviewer
        case .orbitsPlaces: .tester
        }
    }

    public init(agent: Agent) {
        switch agent {
        case .coordinator: self = .chugyCoordinator
        case .researcher: self = .breaklineMovement
        case .builder: self = .swiggyCommerce
        case .reviewer: self = .checkmateCouncil
        case .tester: self = .orbitsPlaces
        }
    }

    /// Returns the adjacent finger role when stepping forward or backward.
    public func stepped(by delta: Int) -> AgentHandRole {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return self }
        let nextIndex = (index + delta % all.count + all.count) % all.count
        return all[nextIndex]
    }
}

/// A dormant-by-default skill descriptor bound to a single finger role.
public struct AgentHandSkill: Codable, Equatable, Identifiable, Sendable {
    public var id: AgentHandRole { role }
    public let role: AgentHandRole
    public let instructionsKey: String
    public let instructions: String
    public let version: String
    public let allowedToolNames: [String]
    public var isActive: Bool

    public init(
        role: AgentHandRole,
        instructionsKey: String,
        instructions: String,
        version: String,
        allowedToolNames: [String],
        isActive: Bool = false
    ) {
        self.role = role
        self.instructionsKey = instructionsKey
        self.instructions = instructions
        self.version = version
        self.allowedToolNames = allowedToolNames
        self.isActive = isActive
    }
}

/// Default dormant skill definitions for all five finger-bound roles.
public enum AgentHandSkillCatalog {
    public static func defaultSkills() -> [AgentHandRole: AgentHandSkill] {
        let list: [AgentHandSkill] = [
            AgentHandSkill(
                role: .chugyCoordinator,
                instructionsKey: "skill.chugy.coordinator",
                instructions: "Coordinate multi-agent handoffs, summarize status, and propose safe next steps.",
                version: "1.0.0",
                allowedToolNames: ["coordinator.route", "coordinator.summarize", "coordinator.handoff"]
            ),
            AgentHandSkill(
                role: .breaklineMovement,
                instructionsKey: "skill.breakline.movement",
                instructions: "Track movement cues, posture reps, and propose coaching adjustments.",
                version: "1.0.0",
                allowedToolNames: ["breakline.logRep", "breakline.suggestCue", "breakline.startDrill"]
            ),
            AgentHandSkill(
                role: .swiggyCommerce,
                instructionsKey: "skill.swiggy.commerce",
                instructions: "Draft cart updates and order suggestions without placing orders until confirmed.",
                version: "1.0.0",
                allowedToolNames: ["swiggy.searchMenu", "swiggy.draftCart", "swiggy.confirmOrder"]
            ),
            AgentHandSkill(
                role: .checkmateCouncil,
                instructionsKey: "skill.checkmate.council",
                instructions: "Review proposals across council perspectives and surface risks before approval.",
                version: "1.0.0",
                allowedToolNames: ["checkmate.critique", "checkmate.vote", "checkmate.recordDecision"]
            ),
            AgentHandSkill(
                role: .orbitsPlaces,
                instructionsKey: "skill.orbits.places",
                instructions: "Look up nearby places, routes, and propose pinned stops.",
                version: "1.0.0",
                allowedToolNames: ["orbits.searchPlace", "orbits.planRoute", "orbits.pinStop"]
            ),
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.role, $0) })
    }
}

/// A proposed action that must pass validation and explicit user confirmation before applying once.
public struct AgentHandProposal: Codable, Equatable, Identifiable, Sendable {
    public enum State: String, Codable, Equatable, Sendable {
        case pending
        case applied
        case dismissed
    }

    public let id: UUID
    public let role: AgentHandRole
    public let summary: String
    public let actionLabel: String
    public let toolName: String
    public var state: State

    public init(
        id: UUID = UUID(),
        role: AgentHandRole,
        summary: String,
        actionLabel: String,
        toolName: String,
        state: State = .pending
    ) {
        self.id = id
        self.role = role
        self.summary = summary
        self.actionLabel = actionLabel
        self.toolName = toolName
        self.state = state
    }
}

public enum AgentHandWorkflowError: Error, Equatable, Sendable {
    case noActiveRole
    case toolNotAllowedForActiveSkill(toolName: String, role: AgentHandRole)
    case invalidProposalContent
    case proposalAlreadyPending(UUID)
    case noPendingProposal
    case proposalNotPending(AgentHandProposal.State)
}

public enum AgentHandWorkflowStage: Equatable, Codable, Sendable {
    case idle
    case armed
    case observing(AgentHandRole)
    case awaitingConfirmation(UUID)
    case applied(UUID)
    case stopped
}

public struct AgentHandWorkflowSnapshot: Equatable, Sendable {
    public let stage: AgentHandWorkflowStage
    public let activeRole: AgentHandRole?
    public let exposedToolNames: [String]
    public let activeSkillCount: Int
    public let pendingProposal: AgentHandProposal?
    public let proposalHistory: [AgentHandProposal]
    public let latestObservation: String?
}

/// Actor-backed workflow engine enforcing:
/// observe -> propose -> validate -> wait for confirm (pinch/nod/tap) -> apply once.
public actor AgentHandWorkflowEngine {
    public typealias ProposalExecutor = @Sendable (AgentHandProposal) async throws -> Void

    private var skills: [AgentHandRole: AgentHandSkill]
    private let executor: ProposalExecutor

    public private(set) var stage: AgentHandWorkflowStage = .idle
    public private(set) var activeRole: AgentHandRole?
    public private(set) var pendingProposal: AgentHandProposal?
    public private(set) var proposalHistory: [AgentHandProposal] = []
    public private(set) var latestObservation: String?
    private var appliedProposalIDs: Set<UUID> = []

    public init(
        skills: [AgentHandRole: AgentHandSkill] = AgentHandSkillCatalog.defaultSkills(),
        executor: @escaping ProposalExecutor = { _ in }
    ) {
        // Ensure every skill starts dormant regardless of caller input.
        var dormantSkills: [AgentHandRole: AgentHandSkill] = [:]
        for (role, var skill) in skills {
            skill.isActive = false
            dormantSkills[role] = skill
        }
        self.skills = dormantSkills
        self.executor = executor
    }

    /// Returns all skills keyed by role so callers can inspect active vs dormant state.
    public func allSkills() -> [AgentHandRole: AgentHandSkill] {
        skills
    }

    /// Returns only the currently active skill, if any.
    public func activeSkill() -> AgentHandSkill? {
        guard let activeRole, let skill = skills[activeRole], skill.isActive else { return nil }
        return skill
    }

    /// Returns ONLY the active finger's allowed tool names; empty when all skills are dormant.
    public func exposedToolNames() -> [String] {
        activeSkill()?.allowedToolNames ?? []
    }

    public func snapshot() -> AgentHandWorkflowSnapshot {
        let activeCount = skills.values.count { $0.isActive }
        return AgentHandWorkflowSnapshot(
            stage: stage,
            activeRole: activeRole,
            exposedToolNames: exposedToolNames(),
            activeSkillCount: activeCount,
            pendingProposal: pendingProposal,
            proposalHistory: proposalHistory,
            latestObservation: latestObservation
        )
    }

    /// Arms the engine without activating any skill or side effect.
    public func arm() {
        if pendingProposal == nil {
            stage = .armed
        }
    }

    /// Activates only the selected finger's skill, keeping all other skills dormant.
    @discardableResult
    public func selectRole(_ role: AgentHandRole) -> AgentHandSkill? {
        if let existing = pendingProposal, existing.role != role {
            _ = dismissPendingProposal()
        }
        for key in skills.keys {
            skills[key]?.isActive = (key == role)
        }
        activeRole = role
        stage = .observing(role)
        return skills[role]
    }

    /// Records an observation for the active role (activating the role if provided).
    public func observe(_ context: String, role: AgentHandRole? = nil) throws {
        if let role {
            selectRole(role)
        }
        guard let currentRole = activeRole else {
            throw AgentHandWorkflowError.noActiveRole
        }
        latestObservation = context
        if pendingProposal == nil {
            stage = .observing(currentRole)
        }
    }

    /// Validates and stages a pending proposal. Never invokes the executor.
    public func propose(
        summary: String,
        actionLabel: String,
        toolName: String
    ) throws -> AgentHandProposal {
        guard let currentRole = activeRole, let skill = skills[currentRole], skill.isActive else {
            throw AgentHandWorkflowError.noActiveRole
        }
        if let existing = pendingProposal {
            throw AgentHandWorkflowError.proposalAlreadyPending(existing.id)
        }
        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLabel = actionLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSummary.isEmpty, !trimmedLabel.isEmpty else {
            throw AgentHandWorkflowError.invalidProposalContent
        }
        guard skill.allowedToolNames.contains(toolName) else {
            throw AgentHandWorkflowError.toolNotAllowedForActiveSkill(toolName: toolName, role: currentRole)
        }

        let proposal = AgentHandProposal(
            role: currentRole,
            summary: trimmedSummary,
            actionLabel: trimmedLabel,
            toolName: toolName,
            state: .pending
        )
        pendingProposal = proposal
        stage = .awaitingConfirmation(proposal.id)
        return proposal
    }

    /// Applies the pending proposal exactly once after explicit confirmation.
    public func approvePendingProposal() async throws -> AgentHandProposal {
        guard var proposal = pendingProposal else {
            throw AgentHandWorkflowError.noPendingProposal
        }
        guard proposal.state == .pending, !appliedProposalIDs.contains(proposal.id) else {
            throw AgentHandWorkflowError.proposalNotPending(proposal.state)
        }

        // Claim the proposal before suspending so concurrent confirmations cannot apply twice.
        pendingProposal = nil
        appliedProposalIDs.insert(proposal.id)
        proposal.state = .applied

        try await executor(proposal)

        proposalHistory.append(proposal)
        stage = .applied(proposal.id)
        return proposal
    }

    /// Dismisses the pending proposal without executing any action.
    @discardableResult
    public func dismissPendingProposal() -> AgentHandProposal? {
        guard var proposal = pendingProposal else { return nil }
        pendingProposal = nil
        proposal.state = .dismissed
        proposalHistory.append(proposal)
        if let activeRole {
            stage = .observing(activeRole)
        } else {
            stage = .armed
        }
        return proposal
    }

    /// Cancels any pending proposal, deactivates all skills back to dormant, and stops the run.
    @discardableResult
    public func stopRun() -> AgentHandProposal? {
        var cancelled: AgentHandProposal?
        if var proposal = pendingProposal {
            pendingProposal = nil
            proposal.state = .dismissed
            proposalHistory.append(proposal)
            cancelled = proposal
        }
        for key in skills.keys {
            skills[key]?.isActive = false
        }
        activeRole = nil
        latestObservation = nil
        stage = .stopped
        return cancelled
    }

    /// Routes a unified `AgentWorkflowCommand` into the engine.
    @discardableResult
    public func handle(
        _ command: AgentWorkflowCommand,
        observation: String? = nil
    ) async throws -> AgentHandWorkflowSnapshot {
        switch command {
        case .arm:
            arm()
        case let .selectRole(role):
            selectRole(role)
        case let .runTurn(role):
            let target = role ?? activeRole ?? .chugyCoordinator
            selectRole(target)
            if let observation {
                try observe(observation, role: target)
            }
        case .stepPrevious:
            let next = (activeRole ?? .chugyCoordinator).stepped(by: -1)
            selectRole(next)
        case .stepNext:
            let next = (activeRole ?? .chugyCoordinator).stepped(by: 1)
            selectRole(next)
        case .approveProposal:
            if pendingProposal != nil {
                _ = try await approvePendingProposal()
            }
        case .dismissProposal:
            _ = dismissPendingProposal()
        case .stopRun:
            _ = stopRun()
        case let .handOff(target):
            // The task's latest context travels with it; nothing runs until someone proposes and approves.
            let carried = observation ?? latestObservation
            selectRole(target)
            if let carried {
                try observe(carried, role: target)
            }
        }
        return snapshot()
    }
}

#if canImport(FoundationModels)
import FoundationModels

/// Structured proposal schema for Foundation Models generation without side effects.
@available(macOS 26.0, iOS 26.0, visionOS 26.0, watchOS 27.0, *)
@Generable(description: "A single safe action proposal awaiting explicit user confirmation.")
public struct GeneratedAgentProposal: Equatable, Sendable {
    @Guide(description: "Concise one-sentence summary of the proposed action.")
    public var summary: String

    @Guide(description: "Short button or confirmation label for the user.")
    public var actionLabel: String

    @Guide(description: "Exact allowed tool name from the active finger skill.")
    public var toolName: String

    public init(summary: String, actionLabel: String, toolName: String) {
        self.summary = summary
        self.actionLabel = actionLabel
        self.toolName = toolName
    }

    public func toProposal(for role: AgentHandRole) -> AgentHandProposal {
        AgentHandProposal(
            role: role,
            summary: summary,
            actionLabel: actionLabel,
            toolName: toolName,
            state: .pending
        )
    }
}

@available(macOS 27.0, iOS 27.0, visionOS 27.0, watchOS 27.0, *)
public extension SessionPropertyValues {
    @SessionPropertyEntry var activeAgentHandRole: AgentHandRole? = nil
}

/// Dynamic Foundation Models profile that activates only the selected finger's skill instructions.
@available(macOS 27.0, iOS 27.0, visionOS 27.0, watchOS 27.0, *)
public struct AgentHandDynamicProfile: LanguageModelSession.DynamicProfile {
    @SessionProperty(\.activeAgentHandRole) private var activeRole
    private let skills: [AgentHandRole: AgentHandSkill]

    public init(skills: [AgentHandRole: AgentHandSkill] = AgentHandSkillCatalog.defaultSkills()) {
        self.skills = skills
    }

    public var body: some LanguageModelSession.DynamicProfile {
        LanguageModelSession.Profile {
            if let activeRole, let skill = skills[activeRole] {
                Instructions {
                    "Active finger role: \(activeRole.displayName) (\(activeRole.finger))."
                    "Skill key: \(skill.instructionsKey) v\(skill.version)."
                    skill.instructions
                    "Allowed tools: \(skill.allowedToolNames.joined(separator: ", "))."
                    "Always propose first and wait for explicit user confirmation before any side effect."
                }
            } else {
                Instructions {
                    "All finger skills are currently dormant. Wait for the user to arm and select a finger role."
                }
            }
        }
    }
}
#endif
