import Foundation
import Testing
@testable import OpenAgentHandCore

struct AgenticHandModalitiesTests {
    // MARK: - Multi-Modal Routing & Arming/Debounce Safety

    @Test func unarmedSignalsAndBriefTwitchesNeverFire() {
        var router = ModalityCommandRouter()

        // Unarmed pinch, gaze dwell, nod, and body rep must not fire.
        #expect(router.process(.hand(.pinch(.breaklineMovement)), at: 0.00) == nil)
        #expect(router.process(.hand(.pinch(.breaklineMovement)), at: 0.25) == nil)
        #expect(router.process(.faceEye(.gazeDwell(.swiggyCommerce)), at: 0.30) == nil)
        #expect(router.process(.faceEye(.gazeDwell(.swiggyCommerce)), at: 0.70) == nil)
        #expect(router.process(.headPose(.nod), at: 0.75) == nil)
        #expect(router.process(.headPose(.nod), at: 1.00) == nil)
        #expect(!router.isArmed)

        // Brief open-hand twitch (< 0.15s) must not arm.
        #expect(router.process(.hand(.openHandHold), at: 1.10) == nil)
        #expect(router.process(.hand(.openHandHold), at: 1.20) == nil)
        #expect(router.process(.neutral, at: 1.25) == nil)
        #expect(!router.isArmed)

        // Low-confidence open-hand hold must not arm.
        #expect(router.process(.hand(.openHandHold, confidence: 0.40), at: 1.30) == nil)
        #expect(router.process(.hand(.openHandHold, confidence: 0.40), at: 1.55) == nil)
        #expect(!router.isArmed)
    }

    @Test(arguments: AgentHandRole.allCases)
    func openHandArmsAndHeldPinchSelectsRoleOnce(role: AgentHandRole) {
        var router = ModalityCommandRouter()

        // Hold open hand for >= 0.15s to arm.
        #expect(router.process(.hand(.openHandHold), at: 0.00) == nil)
        #expect(router.process(.hand(.openHandHold), at: 0.16) == .arm)
        #expect(router.isArmed)

        // Release to neutral, then hold pinch for >= 0.18s.
        #expect(router.process(.neutral, at: 0.20) == nil)
        #expect(router.process(.hand(.pinch(role)), at: 0.25) == nil)
        #expect(router.process(.hand(.pinch(role)), at: 0.35) == nil)
        #expect(router.process(.hand(.pinch(role)), at: 0.44) == .selectRole(role))

        // Continuing to hold pinch without release must not re-fire.
        #expect(router.process(.hand(.pinch(role)), at: 0.65) == nil)
    }

    @Test func headPoseRoutesNodShakeAndTurnsWithDebounce() {
        var router = ModalityCommandRouter()
        _ = router.process(.hand(.openHandHold), at: 0.00)
        #expect(router.process(.hand(.openHandHold), at: 0.16) == .arm)
        _ = router.process(.neutral, at: 0.20)

        // Nod -> approveProposal (0.20s dwell).
        #expect(router.process(.headPose(.nod), at: 0.30) == nil)
        #expect(router.process(.headPose(.nod), at: 0.42) == nil)
        #expect(router.process(.headPose(.nod), at: 0.51) == .approveProposal)
        _ = router.process(.neutral, at: 0.55)

        // Shake -> dismissProposal.
        #expect(router.process(.headPose(.shake), at: 0.60) == nil)
        #expect(router.process(.headPose(.shake), at: 0.81) == .dismissProposal)
        _ = router.process(.neutral, at: 0.85)

        // Turn left -> stepPrevious, turn right -> stepNext.
        #expect(router.process(.headPose(.turnLeft), at: 0.90) == nil)
        #expect(router.process(.headPose(.turnLeft), at: 1.11) == .stepPrevious)
        _ = router.process(.neutral, at: 1.15)

        #expect(router.process(.headPose(.turnRight), at: 1.20) == nil)
        #expect(router.process(.headPose(.turnRight), at: 1.41) == .stepNext)
    }

    @Test func faceEyeAndBodySignalsRouteCorrectly() {
        var router = ModalityCommandRouter()

        // Body arms-raised arms the router.
        let armsUp = BodyJointSummary(posture: .armsRaised, leftShoulderY: 0.70, rightShoulderY: 0.70, leftWristY: 0.88, rightWristY: 0.88)
        #expect(router.process(.body(.armsRaisedArm(armsUp)), at: 0.00) == nil)
        #expect(router.process(.body(.armsRaisedArm(armsUp)), at: 0.16) == .arm)
        _ = router.process(.neutral, at: 0.20)

        // Gaze dwell selects role after 0.35s.
        #expect(router.process(.faceEye(.gazeDwell(.orbitsPlaces)), at: 0.30) == nil)
        #expect(router.process(.faceEye(.gazeDwell(.orbitsPlaces)), at: 0.55) == nil)
        #expect(router.process(.faceEye(.gazeDwell(.orbitsPlaces)), at: 0.66) == .selectRole(.orbitsPlaces))
        _ = router.process(.neutral, at: 0.70)

        // Blink / brow raise confirm after 0.15s.
        #expect(router.process(.faceEye(.browRaiseConfirm), at: 0.80) == nil)
        #expect(router.process(.faceEye(.browRaiseConfirm), at: 0.96) == .approveProposal)
        _ = router.process(.neutral, at: 1.00)

        // Body rep trigger routes to runTurn when rep count > 0.
        let repSummary = BodyJointSummary(posture: .squatOrRepBottom, completedRepCount: 1)
        #expect(router.process(.body(.repTrigger(role: .breaklineMovement, summary: repSummary)), at: 1.10) == nil)
        #expect(router.process(.body(.repTrigger(role: .breaklineMovement, summary: repSummary)), at: 1.36) == .runTurn(.breaklineMovement))
        _ = router.process(.neutral, at: 1.40)

        // Fist stop disarms immediately.
        #expect(router.process(.hand(.fistStop), at: 1.50) == nil)
        #expect(router.process(.hand(.fistStop), at: 1.69) == .stopRun)
        #expect(!router.isArmed)
    }

    @Test func frameGapAndArmTimeoutResetPendingStateSafely() {
        let config = ModalityDebounceConfig(armTimeout: 2.0, maxFrameGap: 0.40)
        var router = ModalityCommandRouter(config: config)

        _ = router.process(.hand(.openHandHold), at: 0.00)
        #expect(router.process(.hand(.openHandHold), at: 0.16) == .arm)
        _ = router.process(.neutral, at: 0.20)

        // Start a nod, then drop frames beyond maxFrameGap -> candidate resets.
        #expect(router.process(.headPose(.nod), at: 0.30) == nil)
        #expect(router.process(.headPose(.nod), at: 0.85) == nil)

        // Advance past armTimeout -> router disarms automatically.
        #expect(router.process(.headPose(.nod), at: 2.50) == nil)
        #expect(router.process(.headPose(.nod), at: 2.75) == nil)
        #expect(!router.isArmed)
    }

    // MARK: - Dormant Skill Activation

    @Test func onlyActiveFingerSkillToolsAreExposed() async {
        let engine = AgentHandWorkflowEngine()

        // Initially all 5 skills are dormant.
        let initial = await engine.snapshot()
        #expect(initial.activeRole == nil)
        #expect(initial.activeSkillCount == 0)
        #expect(initial.exposedToolNames.isEmpty)

        // Selecting Swiggy Commerce exposes ONLY Swiggy tools.
        _ = await engine.selectRole(.swiggyCommerce)
        let swiggySnapshot = await engine.snapshot()
        #expect(swiggySnapshot.activeRole == .swiggyCommerce)
        #expect(swiggySnapshot.activeSkillCount == 1)
        #expect(swiggySnapshot.exposedToolNames == ["swiggy.searchMenu", "swiggy.draftCart", "swiggy.confirmOrder"])

        // Switching to Checkmate Council deactivates Swiggy and exposes ONLY Checkmate tools.
        _ = await engine.selectRole(.checkmateCouncil)
        let councilSnapshot = await engine.snapshot()
        #expect(councilSnapshot.activeRole == .checkmateCouncil)
        #expect(councilSnapshot.activeSkillCount == 1)
        #expect(councilSnapshot.exposedToolNames == ["checkmate.critique", "checkmate.vote", "checkmate.recordDecision"])

        let allSkills = await engine.allSkills()
        #expect(allSkills[.swiggyCommerce]?.isActive == false)
        #expect(allSkills[.checkmateCouncil]?.isActive == true)

        // Proposing a dormant finger's tool is rejected.
        await #expect(throws: AgentHandWorkflowError.toolNotAllowedForActiveSkill(
            toolName: "swiggy.draftCart",
            role: .checkmateCouncil
        )) {
            _ = try await engine.propose(
                summary: "Add lunch item",
                actionLabel: "Draft Cart",
                toolName: "swiggy.draftCart"
            )
        }
    }

    // MARK: - Proposal Lifecycle (Observe -> Propose -> Validate -> Confirm -> Apply Once)

    @Test func proposeChangesNothingAndApproveAppliesExactlyOnce() async throws {
        let recorder = ExecutionRecorder()
        let engine = AgentHandWorkflowEngine { proposal in
            await recorder.record(proposal)
        }

        await engine.arm()
        _ = await engine.selectRole(.breaklineMovement)
        try await engine.observe("Completed 5 clean squats")

        let staged = try await engine.propose(
            summary: "Log 5 squats and queue mobility cooldown",
            actionLabel: "Log Set",
            toolName: "breakline.logRep"
        )
        #expect(staged.state == .pending)
        #expect(await recorder.count() == 0)
        #expect(await engine.stage == .awaitingConfirmation(staged.id))

        // First approval applies exactly once.
        let applied = try await engine.approvePendingProposal()
        #expect(applied.id == staged.id)
        #expect(applied.state == .applied)
        #expect(await recorder.count() == 1)
        #expect(await engine.pendingProposal == nil)
        #expect(await engine.stage == .applied(staged.id))

        // Second approval must fail and must not re-execute.
        await #expect(throws: AgentHandWorkflowError.noPendingProposal) {
            _ = try await engine.approvePendingProposal()
        }
        // Even routing another approve command through handle() is a safe no-op.
        _ = try await engine.handle(.approveProposal)
        #expect(await recorder.count() == 1)
    }

    @Test func dismissDropsProposalAndStopCancelsAndDeactivatesSkills() async throws {
        let recorder = ExecutionRecorder()
        let engine = AgentHandWorkflowEngine { proposal in
            await recorder.record(proposal)
        }

        // Dismiss path.
        _ = await engine.selectRole(.orbitsPlaces)
        let first = try await engine.propose(
            summary: "Pin Indiranagar coffee stop",
            actionLabel: "Pin Stop",
            toolName: "orbits.pinStop"
        )
        let dismissed = await engine.dismissPendingProposal()
        #expect(dismissed?.id == first.id)
        #expect(dismissed?.state == .dismissed)
        #expect(await engine.pendingProposal == nil)
        #expect(await recorder.count() == 0)

        // Stop path cancels pending proposal and returns all skills to dormant.
        let second = try await engine.propose(
            summary: "Plan evening loop route",
            actionLabel: "Plan Route",
            toolName: "orbits.planRoute"
        )
        let stoppedProposal = await engine.stopRun()
        #expect(stoppedProposal?.id == second.id)
        #expect(stoppedProposal?.state == .dismissed)

        let stoppedSnapshot = await engine.snapshot()
        #expect(stoppedSnapshot.stage == .stopped)
        #expect(stoppedSnapshot.activeRole == nil)
        #expect(stoppedSnapshot.activeSkillCount == 0)
        #expect(stoppedSnapshot.exposedToolNames.isEmpty)
        #expect(stoppedSnapshot.pendingProposal == nil)
        #expect(await recorder.count() == 0)
    }

    @Test func endToEndMultimodalCommandFlowToEngine() async throws {
        let recorder = ExecutionRecorder()
        let engine = AgentHandWorkflowEngine { proposal in
            await recorder.record(proposal)
        }
        var router = ModalityCommandRouter()

        // 1. Open-hand arm.
        _ = router.process(.hand(.openHandHold), at: 0.00)
        let rawArmCmd = router.process(.hand(.openHandHold), at: 0.16)
        let armCmd = try #require(rawArmCmd)
        _ = try await engine.handle(armCmd)
        #expect(await engine.stage == .armed)

        // 2. Pinch select Chugy Coordinator.
        _ = router.process(.neutral, at: 0.20)
        _ = router.process(.hand(.pinch(.chugyCoordinator)), at: 0.25)
        let rawSelectCmd = router.process(.hand(.pinch(.chugyCoordinator)), at: 0.44)
        let selectCmd = try #require(rawSelectCmd)
        _ = try await engine.handle(selectCmd)
        #expect(await engine.activeRole == .chugyCoordinator)

        // 3. Stage proposal.
        let proposal = try await engine.propose(
            summary: "Route task to Breakline Movement",
            actionLabel: "Handoff",
            toolName: "coordinator.handoff"
        )
        #expect(await recorder.count() == 0)

        // 4. Head nod approves proposal once.
        _ = router.process(.neutral, at: 0.50)
        _ = router.process(.headPose(.nod), at: 0.60)
        let rawApproveCmd = router.process(.headPose(.nod), at: 0.81)
        let approveCmd = try #require(rawApproveCmd)
        let finalSnapshot = try await engine.handle(approveCmd)

        #expect(finalSnapshot.stage == .applied(proposal.id))
        #expect(finalSnapshot.pendingProposal == nil)
        #expect(await recorder.count() == 1)
    }

    #if canImport(FoundationModels)
    @Test func foundationModelsProposalSchemaMapsDeterministically() {
        if #available(macOS 26.0, iOS 26.0, visionOS 26.0, watchOS 27.0, *) {
            let generated = GeneratedAgentProposal(
                summary: "Summarize council votes",
                actionLabel: "Record Decision",
                toolName: "checkmate.recordDecision"
            )
            let proposal = generated.toProposal(for: .checkmateCouncil)
            #expect(proposal.role == .checkmateCouncil)
            #expect(proposal.state == .pending)
            #expect(proposal.toolName == "checkmate.recordDecision")
        }
    }
    #endif
}

private actor ExecutionRecorder {
    private var applied: [AgentHandProposal] = []

    func record(_ proposal: AgentHandProposal) {
        applied.append(proposal)
    }

    func count() -> Int {
        applied.count
    }
}
