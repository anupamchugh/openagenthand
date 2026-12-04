import Foundation
import OpenAgentHandCore
import SwiftUI

/// Live step progress shown on each finger card in the 5-Finger Agent Team Deck.
enum FingerStepStatus: String, Equatable, Sendable {
    case idle = "Idle"
    case activeSkill = "Active Skill"
    case toolVerified = "Tool Verified"
    case waitingForConfirm = "Waiting for Confirm"
    case handedOff = "Handed Off"
    case done = "Done"

    var symbolName: String {
        switch self {
        case .idle: "moon.zzz"
        case .activeSkill: "sparkles"
        case .toolVerified: "checkmark.shield"
        case .waitingForConfirm: "hand.raised.fill"
        case .handedOff: "arrowshape.turn.up.right.fill"
        case .done: "checkmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .idle: .secondary
        case .activeSkill: .blue
        case .toolVerified: .teal
        case .waitingForConfirm: .orange
        case .handedOff: .purple
        case .done: .green
        }
    }
}

/// A human-readable line in the live team activity log.
struct TeamActivityItem: Identifiable, Equatable, Sendable {
    let id = UUID()
    let role: AgentHandRole
    let headline: String
    let detail: String
    let toolName: String?
    let timestamp: Date
}

extension AgentHandRole {
    /// Friendly display title for the 5-Finger Agent Team Deck.
    var studioName: String {
        switch self {
        case .chugyCoordinator: "Chugy Coordinator"
        case .breaklineMovement: "Breakline Movement"
        case .swiggyCommerce: "Swiggy Commerce"
        case .checkmateCouncil: "Checkmate Council"
        case .orbitsPlaces: "Ticknote / Orbits"
        }
    }

    /// Friendly finger label shown on each card.
    var studioFinger: String {
        switch self {
        case .chugyCoordinator: "Thumb"
        case .breaklineMovement: "Index"
        case .swiggyCommerce: "Middle"
        case .checkmateCouncil: "Ring"
        case .orbitsPlaces: "Pinky"
        }
    }

    var tagline: String {
        switch self {
        case .chugyCoordinator: "Routes tasks & multi-agent handoffs"
        case .breaklineMovement: "Tracks posture, reps & movement cues"
        case .swiggyCommerce: "Drafts safe carts & order suggestions"
        case .checkmateCouncil: "Reviews risks & records council votes"
        case .orbitsPlaces: "Pins stops, routes & quick notes"
        }
    }

    var symbolName: String {
        switch self {
        case .chugyCoordinator: "point.3.connected.trianglepath.dotted"
        case .breaklineMovement: "figure.run"
        case .swiggyCommerce: "bag.fill"
        case .checkmateCouncil: "checkmark.seal.fill"
        case .orbitsPlaces: "mappin.and.ellipse"
        }
    }

    var accentColor: Color {
        switch self {
        case .chugyCoordinator: .indigo
        case .breaklineMovement: .teal
        case .swiggyCommerce: .orange
        case .checkmateCouncil: .purple
        case .orbitsPlaces: .pink
        }
    }

    var handPoseKeyPath: WritableKeyPath<HandPose, Double> {
        switch self {
        case .chugyCoordinator: \.thumb
        case .breaklineMovement: \.index
        case .swiggyCommerce: \.middle
        case .checkmateCouncil: \.ring
        case .orbitsPlaces: \.little
        }
    }

    var defaultProposalSpec: (observation: String, summary: String, actionLabel: String, toolName: String) {
        switch self {
        case .chugyCoordinator:
            return (
                "Team check-in requested across all 5 fingers.",
                "Route today's relay summary to the active workspace thread.",
                "Apply Handoff",
                "coordinator.handoff"
            )
        case .breaklineMovement:
            return (
                "Posture check complete: shoulders aligned, 12 clean reps logged.",
                "Log 12 posture reps and queue a 2-minute mobility reset drill.",
                "Log Reps",
                "breakline.logRep"
            )
        case .swiggyCommerce:
            return (
                "Post-session fuel drafted from favorite healthy bowls (no checkout yet).",
                "Save protein bowl + cold brew draft to Swiggy cart (stays unplaced until confirmed).",
                "Save Draft Cart",
                "swiggy.draftCart"
            )
        case .checkmateCouncil:
            return (
                "Council reviewed timing, budget, and safety checks with 0 blockers.",
                "Record unanimous Checkmate Council approval for today's relay plan.",
                "Record Approval",
                "checkmate.recordDecision"
            )
        case .orbitsPlaces:
            return (
                "Nearby quiet cafe stop and Ticknote reminder matched to route.",
                "Pin Blue Tokai Roasters stop on Orbits route and save a Ticknote follow-up.",
                "Pin Stop & Note",
                "orbits.pinStop"
            )
        }
    }
}

/// Main-actor view model driving `AgentHandWorkflowEngine` for the Agent Team Studio UI.
@Observable
@MainActor
final class AgentTeamStore {
    private let engine: AgentHandWorkflowEngine
    private var relayTask: Task<Void, Never>?

    private(set) var stage: AgentHandWorkflowStage = .idle
    private(set) var activeRole: AgentHandRole?
    private(set) var skills: [AgentHandRole: AgentHandSkill] = AgentHandSkillCatalog.defaultSkills()
    private(set) var exposedToolNames: [String] = []
    private(set) var pendingProposal: AgentHandProposal?
    private(set) var proposalHistory: [AgentHandProposal] = []
    private(set) var latestObservation: String?
    private(set) var stepStatuses: [AgentHandRole: FingerStepStatus] = Dictionary(
        uniqueKeysWithValues: AgentHandRole.allCases.map { ($0, .idle) }
    )
    private(set) var verifiedTools: [AgentHandRole: String] = [:]
    private(set) var activityLog: [TeamActivityItem] = []
    private(set) var isRelayRunning = false
    private(set) var relayStepIndex: Int?
    private(set) var bannerMessage: String?

    init() {
        self.engine = AgentHandWorkflowEngine()
        Task { await syncFromEngine() }
    }

    var isArmed: Bool {
        switch stage {
        case .idle, .stopped: false
        case .armed, .observing, .awaitingConfirmation, .applied: true
        }
    }

    var armingTitle: String {
        switch stage {
        case .idle: "Standby"
        case .armed: "Armed"
        case let .observing(role): "Active · \(role.studioFinger)"
        case .awaitingConfirmation: "Waiting for Confirm"
        case .applied: "Applied"
        case .stopped: "Stopped"
        }
    }

    /// What each finger's motion should play, from its step status. Idle fingers settle straight.
    var fingerCues: [Agent: FingerMotion.Cue] {
        var cues: [Agent: FingerMotion.Cue] = [:]
        for (role, status) in stepStatuses {
            let phase: FingerMotion.Phase? = switch status {
            case .idle: nil
            case .activeSkill, .toolVerified: .working
            case .waitingForConfirm: .waiting
            case .handedOff: .handoff
            case .done: .done
            }
            if let phase { cues[role.legacyAgent] = .phase(phase) }
        }
        if let pendingProposal {
            cues[pendingProposal.role.legacyAgent] = .phase(.waiting)
        }
        return cues
    }

    /// Agents that need a look: in the studio, a staged proposal.
    var tingles: [Tingle] {
        pendingProposal.map { [Tingle(agent: $0.role.legacyAgent, reason: .proposalReady)] } ?? []
    }

    func arm() {
        Task {
            await engine.arm()
            await syncFromEngine()
            bannerMessage = "Hand armed. Pinch any finger or tap a card to wake its skill."
        }
    }

    func selectRole(_ role: AgentHandRole) {
        cancelRelayIfNeeded()
        Task {
            await engine.arm()
            _ = await engine.selectRole(role)
            let spec = role.defaultProposalSpec
            try? await engine.observe(spec.observation, role: role)
            await syncFromEngine()
            for candidate in AgentHandRole.allCases where stepStatuses[candidate] == .activeSkill {
                stepStatuses[candidate] = .idle
            }
            stepStatuses[role] = .activeSkill
            bannerMessage = "\(role.studioName) is active. Only its \(exposedToolNames.count) tools are loaded."
            recordActivity(
                role: role,
                headline: "Woke \(role.studioName)",
                detail: "Loaded \(exposedToolNames.joined(separator: ", ")) · other 4 fingers stay dormant.",
                toolName: nil
            )
        }
    }

    func proposeForRole(_ role: AgentHandRole) {
        cancelRelayIfNeeded()
        Task {
            await engine.arm()
            _ = await engine.selectRole(role)
            let spec = role.defaultProposalSpec
            try? await engine.observe(spec.observation, role: role)
            verifiedTools[role] = spec.toolName
            stepStatuses[role] = .toolVerified
            _ = try? await engine.propose(
                summary: spec.summary,
                actionLabel: spec.actionLabel,
                toolName: spec.toolName
            )
            await syncFromEngine()
            stepStatuses[role] = .waitingForConfirm
            bannerMessage = "\(role.studioName) staged a proposal. Nod or tap Apply to run it once."
            recordActivity(
                role: role,
                headline: "Proposal ready",
                detail: spec.summary,
                toolName: spec.toolName
            )
        }
    }

    /// Throws the active task to `target`: the source finger flicks, the target wakes with the
    /// task's latest context. Nothing runs until a proposal is approved.
    func handOff(to target: AgentHandRole) {
        let source = activeRole ?? .chugyCoordinator
        guard source != target else { return }
        cancelRelayIfNeeded()
        Task {
            await engine.arm()
            _ = try? await engine.handle(.handOff(to: target))
            await syncFromEngine()
            stepStatuses[source] = .handedOff
            stepStatuses[target] = .activeSkill
            bannerMessage = "\(source.studioFinger) handed the task to \(target.studioFinger) · \(target.studioName)."
            recordActivity(
                role: target,
                headline: "Handoff from \(source.studioName)",
                detail: latestObservation ?? "No context yet.",
                toolName: nil
            )
        }
    }

    /// Runs a friendly multi-agent relay across all 5 fingers, ending in a confirmation Proposal Card.
    func runTeamRelay(reduceMotion: Bool) {
        cancelRelayIfNeeded()
        isRelayRunning = true
        relayStepIndex = 0
        bannerMessage = "Starting 5-Finger Team Relay…"
        for role in AgentHandRole.allCases {
            stepStatuses[role] = .idle
        }
        verifiedTools.removeAll()

        let stepDelay: Duration = .milliseconds(reduceMotion ? 160 : 520)
        let verifyDelay: Duration = .milliseconds(reduceMotion ? 120 : 380)

        let steps: [(role: AgentHandRole, observation: String, tool: String, log: String)] = [
            (
                .chugyCoordinator,
                "Routing afternoon check-in across Movement, Commerce, Council, and Places.",
                "coordinator.route",
                "Dispatched relay brief to the 4 specialist fingers."
            ),
            (
                .breaklineMovement,
                "Verified desk posture check and 12 clean mobility reps.",
                "breakline.logRep",
                "Verified rep log and posture score."
            ),
            (
                .swiggyCommerce,
                "Drafted post-session protein bowl & cold brew cart (unplaced).",
                "swiggy.draftCart",
                "Verified safe cart draft without placing an order."
            ),
            (
                .checkmateCouncil,
                "Council checked budget, schedule, and safety guardrails: all clear.",
                "checkmate.critique",
                "Council signed off with zero risk flags."
            ),
            (
                .orbitsPlaces,
                "Found nearby study cafe stop and prepared Ticknote reminder.",
                "orbits.pinStop",
                "Prepared final stop pin + Ticknote proposal for confirmation."
            ),
        ]

        relayTask = Task {
            await engine.arm()
            await syncFromEngine()

            for (index, step) in steps.enumerated() {
                guard !Task.isCancelled else { return }
                relayStepIndex = index
                _ = await engine.selectRole(step.role)
                try? await engine.observe(step.observation, role: step.role)
                await syncFromEngine()
                stepStatuses[step.role] = .activeSkill
                bannerMessage = "\(step.role.studioFinger) · \(step.role.studioName) is running…"

                do {
                    try await Task.sleep(for: stepDelay)
                } catch {
                    return
                }

                guard !Task.isCancelled else { return }
                verifiedTools[step.role] = step.tool
                stepStatuses[step.role] = .toolVerified
                recordActivity(
                    role: step.role,
                    headline: "\(step.role.studioName) verified \(step.tool)",
                    detail: step.log,
                    toolName: step.tool
                )

                do {
                    try await Task.sleep(for: verifyDelay)
                } catch {
                    return
                }

                guard !Task.isCancelled else { return }
                if index < steps.count - 1 {
                    stepStatuses[step.role] = .done
                } else {
                    let finalSpec = step.role.defaultProposalSpec
                    _ = try? await engine.propose(
                        summary: finalSpec.summary,
                        actionLabel: finalSpec.actionLabel,
                        toolName: finalSpec.toolName
                    )
                    await syncFromEngine()
                    stepStatuses[step.role] = .waitingForConfirm
                    isRelayRunning = false
                    relayStepIndex = nil
                    bannerMessage = "Team Relay ready! Review the proposal below and tap Apply (or Nod)."
                }
            }
        }
    }

    func approvePendingProposal() {
        Task {
            guard let pending = pendingProposal else { return }
            do {
                let applied = try await engine.approvePendingProposal()
                await syncFromEngine()
                stepStatuses[applied.role] = .done
                bannerMessage = "Applied once via \(applied.toolName). All handoffs complete!"
                recordActivity(
                    role: applied.role,
                    headline: "Applied \(applied.actionLabel)",
                    detail: applied.summary,
                    toolName: applied.toolName
                )
            } catch {
                bannerMessage = "Could not apply \(pending.actionLabel)."
            }
        }
    }

    func dismissPendingProposal() {
        Task {
            guard let dismissed = await engine.dismissPendingProposal() else { return }
            await syncFromEngine()
            stepStatuses[dismissed.role] = .activeSkill
            bannerMessage = "Dismissed proposal from \(dismissed.role.studioName). No side effects ran."
            recordActivity(
                role: dismissed.role,
                headline: "Dismissed proposal",
                detail: dismissed.summary,
                toolName: dismissed.toolName
            )
        }
    }

    func stopRun() {
        cancelRelayIfNeeded()
        Task {
            _ = await engine.stopRun()
            await syncFromEngine()
            for role in AgentHandRole.allCases {
                stepStatuses[role] = .idle
            }
            verifiedTools.removeAll()
            bannerMessage = "Stopped run. All 5 finger skills returned to dormant."
        }
    }

    /// Routes a live multimodal command from `ModalityCommandRouter` into the studio.
    func handleMultimodalCommand(_ command: AgentWorkflowCommand) {
        switch command {
        case .arm:
            arm()
        case let .selectRole(role):
            selectRole(role)
        case let .runTurn(role):
            if let role {
                proposeForRole(role)
            } else {
                runTeamRelay(reduceMotion: false)
            }
        case .stepPrevious:
            let target = (activeRole ?? .chugyCoordinator).stepped(by: -1)
            selectRole(target)
        case .stepNext:
            let target = (activeRole ?? .chugyCoordinator).stepped(by: 1)
            selectRole(target)
        case .approveProposal:
            approvePendingProposal()
        case .dismissProposal:
            dismissPendingProposal()
        case .stopRun:
            stopRun()
        case let .handOff(target):
            handOff(to: target)
        }
    }

    private func cancelRelayIfNeeded() {
        relayTask?.cancel()
        relayTask = nil
        isRelayRunning = false
        relayStepIndex = nil
    }

    private func syncFromEngine() async {
        let snap = await engine.snapshot()
        let all = await engine.allSkills()
        stage = snap.stage
        activeRole = snap.activeRole
        exposedToolNames = snap.exposedToolNames
        pendingProposal = snap.pendingProposal
        proposalHistory = snap.proposalHistory
        latestObservation = snap.latestObservation
        skills = all
    }

    private func recordActivity(role: AgentHandRole, headline: String, detail: String, toolName: String?) {
        activityLog.insert(
            TeamActivityItem(
                role: role,
                headline: headline,
                detail: detail,
                toolName: toolName,
                timestamp: Date()
            ),
            at: 0
        )
        if activityLog.count > 12 {
            activityLog.removeLast(activityLog.count - 12)
        }
    }
}
