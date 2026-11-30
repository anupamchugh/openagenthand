import Testing
@testable import OpenAgentHandCore

struct JarvisStageFXTests {
    @Test func agentPhasesEmitMetalSparklesAndConfetti() {
        let hud = JarvisHUDController(reduceMotion: false)

        let toolFX = hud.effect(for: .toolRunning, fingerSlot: 1)
        #expect(toolFX?.kind == .metalSparkleBurst)
        #expect(toolFX?.anchor == .finger(1))
        #expect((toolFX?.particleCount ?? 0) > 0)

        let doneFX = hud.effect(for: .finished, fingerSlot: 1)
        #expect(doneFX?.kind == .confettiWave)
        #expect(doneFX?.color == .emerald)
    }

    @Test func reduceMotionDowngradesConfettiAndSparklesToCalmPulse() {
        let hud = JarvisHUDController(reduceMotion: true)
        let doneFX = hud.effect(for: .finished, fingerSlot: 2)
        #expect(doneFX?.kind == .arcPulseRing)
        #expect(doneFX?.particleCount == 0)
    }

    @Test func jarvisDemoReplayProvidesFourValid3DRobotFrames() {
        let frames = JarvisHUDController.jarvisDemoReplay()
        #expect(frames.count == 4)
        for frame in frames {
            #expect(frame.fingerCurls.count == 5)
            #expect(frame.fingerCurls.allSatisfy { $0 >= 0 && $0 <= 1 })
        }
    }
}
