import Testing
@testable import OpenAgentHandCore

struct JarvisStageFXTests {
    private let phases: [JarvisAgentPhase] = [.thinking, .toolRunning, .waitingApproval, .finished]

    @Test func defaultEffectsAreSteadyRingsWithoutParticles() {
        let hud = JarvisHUDController()
        for phase in phases {
            let fx = hud.effect(for: phase, fingerSlot: 1)
            #expect(fx?.kind == .steadyRing)
            #expect(fx?.particleCount == 0)
        }
        #expect(hud.effect(for: .right).particleCount == 0)
    }

    @Test func celebrationsAreOptInParticlesOnToolAndFinish() {
        let hud = JarvisHUDController(celebrations: true)

        let toolFX = hud.effect(for: .toolRunning, fingerSlot: 1)
        #expect(toolFX?.kind == .metalSparkleBurst)
        #expect(toolFX?.anchor == .finger(1))
        #expect((toolFX?.particleCount ?? 0) > 0)

        let doneFX = hud.effect(for: .finished, fingerSlot: 1)
        #expect(doneFX?.kind == .confettiWave)
        #expect(doneFX?.color == .emerald)

        #expect(hud.effect(for: .waitingApproval, fingerSlot: 1)?.kind == .steadyRing)
    }

    @Test func reduceMotionOverridesCelebrations() {
        let hud = JarvisHUDController(reduceMotion: true, celebrations: true)
        for phase in phases {
            let fx = hud.effect(for: phase, fingerSlot: 2)
            #expect(fx?.kind == .steadyRing)
            #expect(fx?.particleCount == 0)
        }
    }

    @Test func idleShowsNoEffect() {
        #expect(JarvisHUDController().effect(for: .idle, fingerSlot: 0) == nil)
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
