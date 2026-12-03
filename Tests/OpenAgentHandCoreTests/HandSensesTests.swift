import CoreGraphics
import Foundation
import Testing
@testable import OpenAgentHandCore

struct HandSensesTests {
    /// A hand whose palm (wrist to middle knuckle) is 0.1 long, centred at `x`.
    private func hand(at x: CGFloat) -> HandJoints {
        HandJoints(points: [.wrist: CGPoint(x: x, y: 0.3), .middleMCP: CGPoint(x: x, y: 0.4)], chirality: nil, aspect: 1)
    }

    private func armedRouter() -> ModalityCommandRouter {
        var router = ModalityCommandRouter()
        _ = router.process(.hand(.openHandHold), at: 0.00)
        _ = router.process(.hand(.openHandHold), at: 0.16)
        _ = router.process(.neutral, at: 0.20)
        return router
    }

    // MARK: Flick

    @Test func quickThrowFlicksOnceThenCoolsDown() {
        var flick = FlickDetector()
        #expect(flick.update(hand(at: 0.20), at: 0.00) == nil)
        #expect(flick.update(hand(at: 0.28), at: 0.10) == nil)
        #expect(flick.update(hand(at: 0.36), at: 0.20) == .right)
        // The swing back inside the cooldown doesn't throw.
        #expect(flick.update(hand(at: 0.20), at: 0.30) == nil)
        #expect(flick.update(hand(at: 0.05), at: 0.45) == nil)
        // After the cooldown a throw the other way counts.
        #expect(flick.update(hand(at: 0.40), at: 1.20) == nil)
        #expect(flick.update(hand(at: 0.22), at: 1.40) == .left)
    }

    @Test func slowDriftAndLostHandsNeverFlick() {
        var flick = FlickDetector()
        for step in 0...20 {
            #expect(flick.update(hand(at: 0.2 + CGFloat(step) * 0.02), at: Double(step) * 0.1) == nil)
        }
        #expect(flick.update(hand(at: 0.2), at: 3.0) == nil)
        #expect(flick.update(nil, at: 3.1) == nil)
        #expect(flick.update(hand(at: 0.4), at: 3.2) == nil, "a hand that reappears elsewhere is not a throw")
    }

    @Test func flickTargetsTheNeighbouringFingerAndWraps() {
        #expect(FlickDirection.right.target(from: .breaklineMovement) == .swiggyCommerce)
        #expect(FlickDirection.left.target(from: .breaklineMovement) == .chugyCoordinator)
        #expect(FlickDirection.right.target(from: .orbitsPlaces) == .chugyCoordinator)
    }

    @Test func flickHandsOffOnlyWhenArmed() {
        var router = ModalityCommandRouter()
        #expect(router.processDebounced(.hand(.flick(to: .checkmateCouncil)), at: 0.1) == nil)
        router = armedRouter()
        #expect(router.processDebounced(.hand(.flick(to: .checkmateCouncil)), at: 0.5) == .handOff(to: .checkmateCouncil))
        #expect(router.processDebounced(.hand(.flick(to: .checkmateCouncil)), at: 0.6) == nil, "cooldown")
        #expect(router.processDebounced(.hand(.flick(to: .checkmateCouncil), confidence: 0.3), at: 1.5) == nil)
    }

    // MARK: Face and head into the router

    @Test func singleBlinkIsIgnoredAndDoubleBlinkApprovesOnce() {
        var router = armedRouter()
        var sensor = FaceHeadSensor()
        func feed(_ blink: Double, at time: TimeInterval) -> [AgentWorkflowCommand] {
            sensor.signals(for: FaceReading(leftBlink: blink, rightBlink: blink, yawDegrees: 0), at: time)
                .compactMap { router.processDebounced($0, at: time) }
        }
        #expect(feed(0.9, at: 0.30).isEmpty)
        #expect(feed(0.1, at: 0.40).isEmpty)
        #expect(feed(0.1, at: 1.50).isEmpty, "one blink alone")
        #expect(feed(0.9, at: 1.60).isEmpty)
        #expect(feed(0.1, at: 1.70).isEmpty)
        #expect(feed(0.9, at: 1.90).isEmpty)
        #expect(feed(0.1, at: 2.00) == [.approveProposal])
        // Eyes held open after the double blink fire nothing more.
        #expect(feed(0.1, at: 2.10).isEmpty)
    }

    @Test func headTurnStepsOnceUntilTheHeadReturnsToCentre() {
        var router = armedRouter()
        var sensor = FaceHeadSensor()
        func feed(_ yaw: Double, at time: TimeInterval) -> [AgentWorkflowCommand] {
            sensor.signals(for: FaceReading(leftBlink: 0, rightBlink: 0, yawDegrees: yaw), at: time)
                .compactMap { router.processDebounced($0, at: time) }
        }
        #expect(feed(10, at: 0.30).isEmpty)
        #expect(feed(26, at: 0.40) == [.stepNext])
        #expect(feed(30, at: 0.60).isEmpty, "still turned")
        #expect(feed(3, at: 0.90).isEmpty)
        #expect(feed(25, at: 1.00) == [.stepNext])
        #expect(feed(0, at: 1.20).isEmpty)
        #expect(feed(-24, at: 1.30) == [.stepPrevious])
    }

    @Test func headTurnWhileUnarmedDoesNothing() {
        var router = ModalityCommandRouter()
        var sensor = FaceHeadSensor()
        let signals = sensor.signals(for: FaceReading(leftBlink: 0, rightBlink: 0, yawDegrees: 30), at: 0.1)
        #expect(signals == [.headPose(.turnRight)])
        #expect(signals.compactMap { router.processDebounced($0, at: 0.1) }.isEmpty)
    }

    @Test func faceEventsDoNotBreakAHeldPinch() {
        var router = armedRouter()
        #expect(router.process(.hand(.pinch(.swiggyCommerce)), at: 0.30) == nil)
        #expect(router.processDebounced(.headPose(.turnRight), at: 0.30) == .stepNext)
        #expect(router.process(.hand(.pinch(.swiggyCommerce)), at: 0.40) == nil)
        #expect(router.process(.hand(.pinch(.swiggyCommerce)), at: 0.49) == .selectRole(.swiggyCommerce))
    }

    // MARK: Tingle

    @Test func feedTingleForFailedAndWaitingAgents() {
        let snapshot = AgentSnapshot(events: [
            AgentEvent(id: 1, agent: .researcher, phase: .working, detail: ""),
            AgentEvent(id: 2, agent: .reviewer, phase: .waiting, detail: ""),
            AgentEvent(id: 3, agent: .builder, phase: .failed, detail: ""),
            AgentEvent(id: 4, agent: .reviewer, phase: .done, detail: ""),
        ])
        #expect(Tingle.tingles(in: snapshot, through: 3) == [
            Tingle(agent: .builder, reason: .failed), Tingle(agent: .reviewer, reason: .waitingOnUser),
        ])
        #expect(Tingle.tingles(in: snapshot, through: 4) == [Tingle(agent: .builder, reason: .failed)])
    }

    @Test func tingleRingHoldsStill() {
        for reason in Tingle.Reason.allCases {
            let ring = Tingle(agent: .reviewer, reason: reason).ring
            #expect(ring.kind == .steadyRing)
            #expect(ring.particleCount == 0)
            #expect(ring.anchor == .finger(3))
        }
    }

    @Test func eachTingleBuzzesOnceUntilItClears() {
        var sense = TingleSense()
        let waiting = Tingle(agent: .tester, reason: .waitingOnUser)
        let failed = Tingle(agent: .researcher, reason: .failed)
        let proposal = Tingle(agent: .coordinator, reason: .proposalReady)

        #expect(sense.update([waiting]) == waiting)
        #expect(sense.update([waiting]) == nil)
        // Two new at once: one haptic, for the more urgent.
        #expect(sense.update([waiting, proposal, failed]) == failed)
        #expect(sense.showing == [failed, waiting, proposal])
        #expect(sense.update([failed, waiting, proposal]) == nil)
        #expect(sense.update([]) == nil)
        #expect(sense.update([waiting]) == waiting, "back after clearing")
    }

    // MARK: Handoff in the engine

    @Test func handOffMovesTheTaskWithoutRunningAnything() async throws {
        let engine = AgentHandWorkflowEngine()
        await engine.arm()
        try await engine.observe("Drafted a stretch plan", role: .breaklineMovement)
        let snapshot = try await engine.handle(.handOff(to: .checkmateCouncil))
        #expect(snapshot.activeRole == .checkmateCouncil)
        #expect(snapshot.latestObservation == "Drafted a stretch plan")
        #expect(snapshot.pendingProposal == nil)
        #expect(snapshot.activeSkillCount == 1)
    }
}
