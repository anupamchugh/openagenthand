import Testing
@testable import OpenAgentHandCore

struct SuperheroOnboardingTests {
    @Test func doubleBlinkIgnoresSingleBlinkAndFiresOnSecond() {
        var detector = DoubleBlinkDetector(doubleBlinkWindow: 0.65)

        // Single blink -> should not fire
        #expect(detector.update(leftBlink: 0.85, rightBlink: 0.85, at: 1.0) == false)
        #expect(detector.update(leftBlink: 0.10, rightBlink: 0.10, at: 1.1) == false)

        // Too late for double blink -> treated as new first blink
        #expect(detector.update(leftBlink: 0.85, rightBlink: 0.85, at: 2.2) == false)
        #expect(detector.update(leftBlink: 0.10, rightBlink: 0.10, at: 2.3) == false)

        // Quick second blink within 0.65s -> fires true
        #expect(detector.update(leftBlink: 0.88, rightBlink: 0.84, at: 2.6) == false)
        #expect(detector.update(leftBlink: 0.05, rightBlink: 0.08, at: 2.75) == true)
    }

    @Test func headTurnFiresOnceAndRearmsAtCenter() {
        var head = HeadTurnDetector(triggerDegrees: 22, resetDegrees: 8)
        #expect(head.update(yawDegrees: 0) == nil)
        #expect(head.update(yawDegrees: 26) == .right)
        #expect(head.update(yawDegrees: 30) == nil)
        #expect(head.update(yawDegrees: 5) == nil) // re-arms
        #expect(head.update(yawDegrees: -25) == .left)
    }

    @Test func onboardingAdvancesStrictlyThroughAllSuperheroSteps() {
        var guide = SuperheroOnboardingGuide()
        #expect(guide.currentStep == .armOpenPalm)

        // Out-of-order event is ignored until armed
        guide.handle(.fingerPinchSelected(finger: "index"))
        #expect(guide.currentStep == .armOpenPalm)

        guide.handle(.openPalmArmed)
        #expect(guide.currentStep == .pinchSelectAgent)

        guide.handle(.fingerPinchSelected(finger: "index"))
        #expect(guide.currentStep == .inspectAndApprove)

        guide.handle(.evidenceApprovedByBlinkOrTap)
        #expect(guide.currentStep == .crossAppHandoff)

        guide.handle(.handoffDispatched(targetApp: "Wearover"))
        #expect(guide.currentStep == .completed)
    }
}
