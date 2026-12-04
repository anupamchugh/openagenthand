import CoreGraphics
import Foundation
import Testing
@testable import OpenAgentHandCore

struct DroneCommandMappingTests {
    @Test func eachGestureMapsToItsCommand() {
        #expect(DroneGesture.openPalm.command == .hover)
        #expect(DroneGesture.point.command == .nudgeForward)
        #expect(DroneGesture.thumbsUp.command == .climb)
        #expect(DroneGesture.thumbsDown.command == .descend)
        #expect(DroneGesture.fist.command == .stop)
    }

    @Test func thumbDirectionSplitsThumbsUpFromThumbsDown() {
        #expect(DroneGesture(hand(thumbTip: CGPoint(x: 0.36, y: 0.50))) == .thumbsUp)
        #expect(DroneGesture(hand(thumbTip: CGPoint(x: 0.36, y: 0.20))) == .thumbsDown)
        #expect(DroneGesture(hand(thumbTip: CGPoint(x: 0.20, y: 0.36))) == nil, "a sideways thumb is ambiguous")
        #expect(DroneGesture(hand(thumbTip: CGPoint(x: 0.36, y: 0.50), indexTip: CGPoint(x: 0.44, y: 0.62))) == .point)
        #expect(DroneGesture(shape: .peace, thumbRise: 1) == nil)
    }

    @Test func gestureMustBeHeldAndFistFiresSooner() {
        var router = DroneGestureRouter()
        do { let r = router.update(.openPalm, at: 0.00); #expect(r == nil) }
        do { let r = router.update(.openPalm, at: 0.10); #expect(r == nil) }
        do { let r = router.update(.openPalm, at: 0.21); #expect(r == .hover) }
        do { let r = router.update(.openPalm, at: 1.50); #expect(r == nil, "hover fires once per hold") }
        do { let r = router.update(.fist, at: 1.55); #expect(r == nil) }
        do { let r = router.update(.fist, at: 1.66); #expect(r == .stop) }
    }

    @Test func movementRepeatsCalmlyWhileHeld() {
        var router = DroneGestureRouter()
        _ = router.update(.thumbsUp, at: 0)
        do { let r = router.update(.thumbsUp, at: 0.2); #expect(r == .climb) }
        do { let r = router.update(.thumbsUp, at: 0.6); #expect(r == nil) }
        do { let r = router.update(.thumbsUp, at: 1.0); #expect(r == .climb) }
        do { let r = router.update(nil, at: 1.1); #expect(r == nil) }
        do { let r = router.update(.thumbsUp, at: 1.2); #expect(r == nil, "a released gesture restarts its hold") }
    }

    @Test func aFlickerOrFrameGapResetsTheHold() {
        var router = DroneGestureRouter()
        _ = router.update(.point, at: 0)
        _ = router.update(.openPalm, at: 0.1)
        do { let r = router.update(.point, at: 0.15); #expect(r == nil) }
        do { let r = router.update(.point, at: 0.30); #expect(r == nil) }
        _ = router.update(.point, at: 1.0)
        do { let r = router.update(.point, at: 1.1); #expect(r == nil, "a 0.7 s gap drops the old hold") }
        do { let r = router.update(.point, at: 1.25); #expect(r == .nudgeForward) }
    }

    /// A fist-like hand: four curled fingers and a straight thumb at `thumbTip` (Vision space, y up).
    private func hand(thumbTip: CGPoint, indexTip: CGPoint = CGPoint(x: 0.44, y: 0.38)) -> HandJoints {
        HandJoints(points: [
            .wrist: CGPoint(x: 0.5, y: 0.2),
            .thumbMP: CGPoint(x: 0.38, y: 0.35), .thumbTip: thumbTip,
            .indexMCP: CGPoint(x: 0.44, y: 0.4), .indexTip: indexTip,
            .middleMCP: CGPoint(x: 0.48, y: 0.4), .middleTip: CGPoint(x: 0.48, y: 0.38),
            .ringMCP: CGPoint(x: 0.52, y: 0.4), .ringTip: CGPoint(x: 0.52, y: 0.38),
            .littleMCP: CGPoint(x: 0.56, y: 0.4), .littleTip: CGPoint(x: 0.56, y: 0.38),
        ], chirality: "right", aspect: 1)
    }
}

struct DroneFleetTests {
    @Test func gesturesCannotTakeOffButTheButtonCan() {
        var fleet = DroneFleet()
        fleet.apply(.climb, to: .saucer)
        fleet.apply(.hover, to: .saucer)
        #expect(fleet[.saucer].phase == .grounded)
        fleet.takeOff(.saucer)
        fleet.advance(by: 0, instantly: true)
        #expect(fleet[.saucer].phase == .hovering)
        #expect(fleet[.saucer].position.y == 1.0)
        #expect(fleet[.frisbee].phase == .grounded)
    }

    @Test func craftMoveAtACalmSpeedAndStayInsideLimits() {
        var fleet = airborne()
        fleet.apply(.nudgeForward, to: .frisbee)
        fleet.advance(by: 0.4)
        #expect(fleet[.frisbee].phase == .moving)
        #expect(abs(fleet[.frisbee].position.z - -0.2) < 1e-9)
        fleet.advance(by: 1)
        #expect(fleet[.frisbee].phase == .hovering)
        for _ in 0..<10 {
            fleet.apply(.climb, to: .frisbee)
            fleet.advance(by: 0, instantly: true)
            fleet.apply(.nudgeForward, to: .frisbee)
            fleet.advance(by: 0, instantly: true)
        }
        #expect(fleet[.frisbee].position.y == 2.0, "the ceiling holds")
        #expect(abs(fleet[.frisbee].position.z - -2.5) < 1e-9, "the tether holds")
        for _ in 0..<10 { fleet.apply(.descend, to: .frisbee); fleet.advance(by: 0, instantly: true) }
        #expect(fleet[.frisbee].phase == .hovering, "descend never lands")
    }

    @Test func fistStopsEveryCraftAndOnlyOpenPalmLandOrHomeResume() {
        var fleet = airborne()
        fleet.apply(.climb, to: .saucer)
        fleet.apply(.nudgeForward, to: .lantern)
        fleet.apply(.stop, to: .frisbee)
        #expect(fleet.crafts.allSatisfy { $0.phase == .stopped })
        fleet.apply(.climb, to: .saucer)
        #expect(fleet[.saucer].phase == .stopped)
        fleet.apply(.hover, to: .saucer)
        #expect(fleet[.saucer].phase == .hovering)
    }

    @Test func returnHomeFliesBackThenLands() {
        var fleet = airborne()
        fleet.apply(.nudgeForward, to: .spaceship)
        fleet.advance(by: 0, instantly: true)
        fleet.apply(.returnHome, to: .spaceship)
        for _ in 0..<100 { fleet.advance(by: 0.1) }
        #expect(fleet[.spaceship].phase == .grounded)
        #expect(fleet[.spaceship].position == fleet[.spaceship].home)
    }

    @Test func snapshotPutsEachCraftOnItsFinger() {
        var fleet = airborne()
        fleet.apply(.land, to: .lantern)
        fleet.advance(by: 0, instantly: true)
        fleet.apply(.climb, to: .frisbee)
        let snapshot = fleet.snapshot(runID: UUID())
        #expect(snapshot.isValid)
        #expect(snapshot.latest(for: .researcher, through: 5)?.phase == .working)
        #expect(snapshot.latest(for: .tester, through: 5)?.phase == .done)
        #expect(snapshot.latest(for: .coordinator, through: 5)?.detail == "Saucer · hovering at 1.0 m")
        #expect(snapshot.pose(through: 5).index == 0.5)
    }

    @Test func simulatedLinkCarriesCommands() async throws {
        let link = SimulatedDroneLink()
        try await link.takeOff(nil)
        link.advance(by: 0, instantly: true)
        try await link.send(.climb, to: .quadcopter)
        link.advance(by: 0, instantly: true)
        #expect(await link.fleet()[.quadcopter].position.y == 1.4)
    }

    private func airborne() -> DroneFleet {
        var fleet = DroneFleet()
        fleet.takeOff()
        fleet.advance(by: 0, instantly: true)
        return fleet
    }
}

struct DroneWatchdogTests {
    @Test func noHandForHalfASecondHoldsEveryCraftOnce() {
        var watchdog = DroneWatchdog()
        watchdog.start(at: 0)
        watchdog.handSeen(at: 0.2)
        do { let r = watchdog.check(at: 0.6); #expect(!r) }
        do { let r = watchdog.check(at: 0.71); #expect(r) }
        do { let r = watchdog.check(at: 0.9); #expect(!r, "trips once per loss") }
        watchdog.handSeen(at: 1.0)
        #expect(!watchdog.isTripped)
        do { let r = watchdog.check(at: 1.5); #expect(r) }
    }

    @Test func aCameraThatNeverSeesAHandStillTrips() {
        var watchdog = DroneWatchdog()
        do { let r = watchdog.check(at: 5); #expect(!r, "not started") }
        watchdog.start(at: 5)
        do { let r = watchdog.check(at: 5.5); #expect(r) }
    }

    @Test func trippingHoldsMovingCraftInPlace() {
        var fleet = DroneFleet()
        fleet.takeOff()
        fleet.advance(by: 0, instantly: true)
        fleet.apply(.nudgeForward, to: .saucer)
        fleet.apply(.stop, to: .saucer)
        fleet.apply(.hover, to: .frisbee)
        fleet.apply(.nudgeForward, to: .frisbee)
        fleet.advance(by: 0.2)
        let held = fleet[.frisbee].position
        fleet.holdAll()
        fleet.advance(by: 1)
        #expect(fleet[.frisbee].phase == .hovering)
        #expect(fleet[.frisbee].position == held)
        #expect(fleet[.saucer].phase == .stopped, "a stopped craft stays stopped")
    }
}

struct DroneFlightPlanTests {
    @Test func parsesTypedSteps() throws {
        let plan = try DroneFlightPlan(parsing: "saucer climb; Frisbee nudgeForward\nsaucer returnHome")
        #expect(plan.steps == [.init(.saucer, .climb), .init(.frisbee, .nudgeForward), .init(.saucer, .returnHome)])
        #expect(throws: DroneFlightPlan.Problem.unknownStep("saucer barrelRoll")) {
            try DroneFlightPlan(parsing: "saucer barrelRoll")
        }
    }

    @Test func aSafePlanHasNoProblems() {
        let plan = DroneFlightPlan([.init(.saucer, .climb), .init(.saucer, .nudgeForward), .init(.saucer, .returnHome)])
        #expect(plan.problems(startingFrom: airborne()).isEmpty)
    }

    @Test func rejectsStopsTakeOffsCeilingsAndOpenEndings() {
        var fleet = airborne()
        fleet.apply(.land, to: .lantern)
        fleet.advance(by: 0, instantly: true)
        let plan = DroneFlightPlan([
            .init(.saucer, .climb), .init(.saucer, .climb), .init(.saucer, .climb),
            .init(.frisbee, .stop),
            .init(.lantern, .climb),
            .init(.spaceship, .nudgeForward),
            .init(.saucer, .land),
        ])
        #expect(plan.problems(startingFrom: fleet) == [
            .aboveCeiling(.saucer, step: 3),
            .containsStop(step: 4),
            .craftGrounded(.lantern, step: 5),
            .unsafeEnding(.spaceship),
        ])
        #expect(DroneFlightPlan([]).problems(startingFrom: fleet) == [.empty])
        let long = DroneFlightPlan(Array(repeating: .init(.saucer, .hover), count: 9))
        #expect(long.problems(startingFrom: fleet) == [.tooLong(9)])
    }

    private func airborne() -> DroneFleet {
        var fleet = DroneFleet()
        fleet.takeOff()
        fleet.advance(by: 0, instantly: true)
        return fleet
    }
}
