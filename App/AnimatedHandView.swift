import OpenAgentHandCore
import SwiftUI

/// The robot hand, moved by SwiftUI keyframes from `FingerMotion`, with a steady ring and one
/// haptic for each agent that needs a look.
///
/// The working loop runs only when "Animate fingers" is on and Reduce Motion is off. Under
/// Reduce Motion fingers ease straight to their resting bend.
struct AnimatedHandView: View {
    static let animateFingersKey = "animateFingers"

    var cue: HandMotionCue
    var tingles: [Tingle] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Self.animateFingersKey) private var animateFingers = false
    @State private var loopPass = 0
    @State private var sense = TingleSense()
    @State private var buzzes = 0
    @State private var buzzReason = Tingle.Reason.waitingOnUser

    private var playing: HandMotionCue {
        if reduceMotion { return cue.calmed() }
        var playing = cue
        playing.looping = animateFingers && cue.hasWorkingFinger
        playing.loopPass = playing.looping ? loopPass : 0
        return playing
    }

    private static func color(_ token: JarvisColorToken) -> Color {
        switch token {
        case .cyan: .cyan
        case .gold: .yellow
        case .emerald: .green
        case .amber: .orange
        }
    }

    var body: some View {
        let playing = playing
        Color.clear
            .keyframeAnimator(initialValue: cue.restingPose, trigger: playing) { _, pose in
                RobotHandView(pose: pose)
            } keyframes: { pose in
                playing.keyframes(from: pose)
            }
            .overlay {
                if let tingle = tingles.first {
                    // A still ring around the hand: it never pulses, fades or blinks.
                    Circle()
                        .strokeBorder(Self.color(tingle.ring.color).opacity(0.65), lineWidth: 2)
                        .frame(width: 190, height: 190)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if let tingle = tingles.first {
                    Label(tingle.message, systemImage: "hand.raised.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(10)
                        .accessibilityIdentifier("tingle")
                }
            }
            .task(id: playing.looping) {
                guard playing.looping else { return }
                // Replay the loop once per pass; the passes join up because each starts and ends at the same bend.
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(FingerMotion.workingLoopDuration)) } catch { return }
                    loopPass += 1
                }
            }
            .onChange(of: tingles, initial: true) { _, now in
                if let fresh = sense.update(now) {
                    buzzReason = fresh.reason
                    buzzes += 1
                }
            }
            .sensoryFeedback(trigger: buzzes) { _, _ in
                switch buzzReason {
                case .failed: .error
                case .waitingOnUser: .warning
                case .proposalReady: .success
                }
            }
    }
}
