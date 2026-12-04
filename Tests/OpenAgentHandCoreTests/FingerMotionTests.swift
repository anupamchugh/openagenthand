import Foundation
import SwiftUI
import Testing
@testable import OpenAgentHandCore

struct FingerMotionTests {
    private func samples(_ timeline: KeyframeTimeline<Double>, count: Int = 60) -> [Double] {
        (0...count).map { timeline.value(progress: Double($0) / Double(count)) }
    }

    @Test(arguments: FingerMotion.Phase.allCases)
    func everyPhaseEndsAtItsRestingBendAndStaysInRange(phase: FingerMotion.Phase) {
        let timeline = FingerMotion.timeline(for: phase, from: 0.3)
        #expect(abs(timeline.value(time: 0) - 0.3) < 0.001)
        #expect(abs(timeline.value(time: timeline.duration) - phase.restingCurl) < 0.01)
        #expect(samples(timeline).allSatisfy { (-0.001...1.001).contains($0) })
    }

    @Test func phasesPlaySlowlyEnoughToStayCalm() {
        for phase in FingerMotion.Phase.allCases {
            let duration = FingerMotion.timeline(for: phase, from: 0.3).duration
            #expect((0.6...1.5).contains(duration), "\(phase) lasts \(duration)s")
        }
        #expect(FingerMotion.workingLoopDuration >= 3)
    }

    @Test func gesturesOvershootTheirRestingBend() {
        // Waiting taps further in, done straightens past rest, handoff winds up before the flick.
        let waiting = FingerMotion.timeline(for: .waiting, from: 0.0)
        #expect(samples(waiting).max()! > 0.78)
        let done = FingerMotion.timeline(for: .done, from: 0.5)
        #expect(samples(done).min()! < 0.08)
        let handoff = FingerMotion.timeline(for: .handoff, from: 0.5)
        #expect(handoff.value(time: 0.2) > 0.85)
        #expect(abs(handoff.value(time: handoff.duration)) < 0.01)
    }

    @Test func workingLoopJoinsUpAndStaysNearTheWorkingBend() {
        let loop = FingerMotion.timeline(for: .working, from: 0.5, looping: true)
        #expect(abs(loop.duration - FingerMotion.workingLoopDuration) < 0.001)
        #expect(abs(loop.value(time: 0) - loop.value(time: loop.duration)) < 0.001)
        let values = samples(loop, count: 120)
        #expect(values.min()! > 0.40 && values.max()! < 0.62)
        // One slow swing per pass: the direction changes at most three times.
        let steps = zip(values, values.dropFirst()).map { $1 - $0 }.filter { abs($0) > 0.0005 }
        let turns = zip(steps, steps.dropFirst()).count { ($0 > 0) != ($1 > 0) }
        #expect(turns <= 3)
    }

    @Test func aFingerAlreadyAtRestHoldsStill() {
        let timeline = FingerMotion.timeline(for: .waiting, from: 0.73)
        #expect(samples(timeline).allSatisfy { abs($0 - 0.73) < 0.001 })
    }

    @Test func handCueMovesOnlyTheCuedFinger() {
        let cue = HandMotionCue(cues: [.reviewer: .phase(.failed), .coordinator: .settle(0.2)])
        let timeline = cue.timeline(from: .open)
        let end = timeline.value(time: timeline.duration)
        #expect(abs(end.ring - 0.98) < 0.01)
        #expect(abs(end.thumb - 0.2) < 0.01)
        #expect(end.index == 0 && end.middle == 0 && end.little == 0)
        #expect(cue.restingPose == HandPose(thumb: 0.2, index: 0, middle: 0, ring: 0.98, little: 0))
    }

    @Test func calmedCueDropsGesturesAndTheLoop() {
        let cue = HandMotionCue(cues: [.builder: .phase(.working), .tester: .phase(.handoff)], looping: true, loopPass: 4)
        #expect(cue.hasWorkingFinger)
        let calm = cue.calmed()
        #expect(!calm.looping && !calm.hasWorkingFinger)
        #expect(calm.cue(for: .builder) == .settle(0.50))
        #expect(calm.cue(for: .tester) == .settle(0))
        let timeline = calm.timeline(from: .open)
        let middle = (0...40).map { timeline.value(progress: Double($0) / 40).middle }
        #expect(zip(middle, middle.dropFirst()).allSatisfy { $1 >= $0 - 0.0001 }, "a calm finger never winds up")
    }

    @Test func feedPhasesShareTheirRestingBends() {
        for phase in [AgentEvent.Phase.working, .waiting, .done, .failed] {
            let snapshot = AgentSnapshot(events: [AgentEvent(id: 1, agent: .builder, phase: phase, detail: "")])
            #expect(snapshot.pose(through: 1).middle == FingerMotion.Phase(phase).restingCurl)
        }
    }
}
