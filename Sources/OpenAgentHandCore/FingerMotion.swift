import SwiftUI

/// How a finger bends when its agent changes phase, as SwiftUI keyframes.
///
/// Every timeline is slow and moves one finger: nothing here flashes or strobes. Only
/// `working` can repeat, and only when the app turns looping on.
public enum FingerMotion {
    public enum Phase: String, CaseIterable, Codable, Sendable {
        case working, waiting, done, failed
        /// The finger flicks a task on to another finger.
        case handoff

        public init(_ phase: AgentEvent.Phase) {
            switch phase {
            case .working: self = .working
            case .waiting: self = .waiting
            case .done: self = .done
            case .failed: self = .failed
            }
        }

        /// The bend the finger holds once the phase has played.
        public var restingCurl: Double {
            switch self {
            case .working: 0.50
            case .waiting: 0.73
            case .done: 0.13
            case .failed: 0.98
            case .handoff: 0
            }
        }
    }

    /// What one finger should do next.
    public enum Cue: Equatable, Sendable {
        /// Ease to a bend with no gesture, such as a mirrored camera pose or an idle finger.
        case settle(Double)
        case phase(Phase)
    }

    /// One step of a timeline: reach `curl` over `duration` seconds.
    public struct Beat: Equatable, Sendable {
        public enum Curve: Sendable { case cubic, spring }
        public let curl: Double
        public let duration: TimeInterval
        public let curve: Curve
    }

    /// One pass of the working loop. It starts and ends at the working bend, so passes join up.
    public static let workingLoop: [Beat] = [
        Beat(curl: 0.60, duration: 1.3, curve: .cubic),
        Beat(curl: 0.42, duration: 1.5, curve: .cubic),
        Beat(curl: 0.50, duration: 1.0, curve: .cubic),
    ]

    public static var workingLoopDuration: TimeInterval { workingLoop.reduce(0) { $0 + $1.duration } }

    /// The beats for `cue`, starting from the finger's current bend.
    ///
    /// A phase the finger already rests in holds still, so another finger's change doesn't
    /// replay it. `looping` replays the working loop even from rest.
    public static func beats(for cue: Cue, from current: Double, looping: Bool = false) -> [Beat] {
        switch cue {
        case let .settle(curl):
            return [Beat(curl: curl, duration: 0.5, curve: .spring)]
        case .phase(.working) where looping:
            return workingLoop
        case let .phase(phase) where abs(current - phase.restingCurl) < 0.02:
            return [Beat(curl: phase.restingCurl, duration: 0.3, curve: .spring)]
        case let .phase(phase):
            return arrival(phase)
        }
    }

    private static func arrival(_ phase: Phase) -> [Beat] {
        switch phase {
        case .working:
            [Beat(curl: 0.58, duration: 0.5, curve: .cubic), Beat(curl: 0.50, duration: 0.6, curve: .spring)]
        case .waiting:
            // Curl a little past the waiting bend, as if tapping the table, then settle.
            [Beat(curl: 0.82, duration: 0.45, curve: .cubic), Beat(curl: 0.73, duration: 0.6, curve: .spring)]
        case .done:
            // Straighten past the done bend, then relax back.
            [Beat(curl: 0.04, duration: 0.5, curve: .cubic), Beat(curl: 0.13, duration: 0.6, curve: .spring)]
        case .failed:
            [Beat(curl: 0.98, duration: 0.8, curve: .cubic)]
        case .handoff:
            // Wind up, then flick open.
            [Beat(curl: 0.90, duration: 0.2, curve: .cubic), Beat(curl: 0, duration: 0.55, curve: .spring)]
        }
    }

    @KeyframeTrackContentBuilder<Double>
    public static func keyframes(for cue: Cue, from current: Double, looping: Bool = false) -> some KeyframeTrackContent<Double> {
        for beat in beats(for: cue, from: current, looping: looping) {
            switch beat.curve {
            case .cubic: CubicKeyframe(beat.curl, duration: beat.duration)
            // `.smooth` has no bounce, so a spring never bends a finger past its target.
            case .spring: SpringKeyframe(beat.curl, duration: beat.duration, spring: .smooth)
            }
        }
    }

    /// The timeline for one finger entering `phase` from the bend `start`.
    public static func timeline(for phase: Phase, from start: Double, looping: Bool = false) -> KeyframeTimeline<Double> {
        KeyframeTimeline(initialValue: start) {
            KeyframeTrack { keyframes(for: .phase(phase), from: start, looping: looping) }
        }
    }
}

/// What every finger of the hand should do next: the trigger for the app's keyframe animator.
public struct HandMotionCue: Equatable, Sendable {
    public var cues: [Agent: FingerMotion.Cue]
    /// Replays the working loop on working fingers.
    public var looping: Bool
    /// Bumped once per loop pass so the animator replays the loop.
    public var loopPass: Int

    public init(cues: [Agent: FingerMotion.Cue] = [:], looping: Bool = false, loopPass: Int = 0) {
        self.cues = cues
        self.looping = looping
        self.loopPass = loopPass
    }

    /// Every finger settles straight to the matching bend of `pose`.
    public init(settlingTo pose: HandPose) {
        self.init(cues: Dictionary(uniqueKeysWithValues: Agent.allCases.map { ($0, .settle(pose[keyPath: $0.poseKeyPath])) }))
    }

    /// A finger with no cue settles straight.
    public func cue(for agent: Agent) -> FingerMotion.Cue { cues[agent] ?? .settle(0) }

    /// True when the working loop has a finger to move.
    public var hasWorkingFinger: Bool { cues.values.contains(.phase(.working)) }

    /// With Reduce Motion each finger eases to its resting bend with no wind-up or overshoot.
    public func calmed() -> HandMotionCue {
        HandMotionCue(
            cues: cues.mapValues { cue in
                if case let .phase(phase) = cue { return .settle(phase.restingCurl) }
                return cue
            },
            looping: false,
            loopPass: 0
        )
    }

    /// The bend each finger rests at once its timeline has played.
    public var restingPose: HandPose {
        var pose = HandPose.open
        for agent in Agent.allCases {
            pose[keyPath: agent.poseKeyPath] = switch cue(for: agent) {
            case let .settle(curl): curl
            case let .phase(phase): phase.restingCurl
            }
        }
        return pose
    }

    @KeyframesBuilder<HandPose>
    public func keyframes(from pose: HandPose) -> some Keyframes<HandPose> {
        KeyframeTrack(\HandPose.thumb) { track(.coordinator, from: pose) }
        KeyframeTrack(\HandPose.index) { track(.researcher, from: pose) }
        KeyframeTrack(\HandPose.middle) { track(.builder, from: pose) }
        KeyframeTrack(\HandPose.ring) { track(.reviewer, from: pose) }
        KeyframeTrack(\HandPose.little) { track(.tester, from: pose) }
    }

    private func track(_ agent: Agent, from pose: HandPose) -> some KeyframeTrackContent<Double> {
        FingerMotion.keyframes(for: cue(for: agent), from: pose[keyPath: agent.poseKeyPath], looping: looping)
    }

    /// The whole hand's timeline from `pose`, for sampling outside a view.
    public func timeline(from pose: HandPose) -> KeyframeTimeline<HandPose> {
        KeyframeTimeline(initialValue: pose) { keyframes(from: pose) }
    }
}
