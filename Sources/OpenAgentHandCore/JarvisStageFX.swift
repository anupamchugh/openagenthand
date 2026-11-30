import Foundation

/// Visual micro-feedback effects rendered by Metal (`TimelineView` + `Canvas` / `.layerEffect` shader)
/// or SpriteKit whenever an agent changes state, finishes a step, or receives a gesture.
public enum JarvisEffectKind: String, Equatable, Sendable, Codable {
    case metalSparkleBurst
    case confettiWave
    case arcPulseRing
    case headSweepGlow
}

public enum JarvisAnchor: Equatable, Sendable, Codable {
    case finger(Int)     // 0 = thumb ... 4 = little
    case chestCore
    case visor
    case fullStage
}

public enum JarvisColorToken: String, Equatable, Sendable, Codable {
    case cyan
    case gold
    case emerald
    case amber
}

public struct JarvisEffectEvent: Equatable, Sendable, Codable {
    public let kind: JarvisEffectKind
    public let anchor: JarvisAnchor
    public let color: JarvisColorToken
    public let particleCount: Int
    public let label: String

    public init(
        kind: JarvisEffectKind,
        anchor: JarvisAnchor,
        color: JarvisColorToken,
        particleCount: Int,
        label: String
    ) {
        self.kind = kind
        self.anchor = anchor
        self.color = color
        self.particleCount = particleCount
        self.label = label
    }
}

public enum JarvisAgentPhase: String, Equatable, Sendable, Codable {
    case idle
    case thinking
    case toolRunning
    case waitingApproval
    case finished
}

/// One frame of a deterministic 3D robot hand + head/face/body replay for RealityKit / SceneKit.
public struct RobotReplayPoseFrame: Equatable, Sendable, Codable {
    public let timestamp: TimeInterval
    /// Five normalized finger curls (`0` = straight, `1` = curled).
    public let fingerCurls: [Double]
    public let headYawDegrees: Double
    public let headPitchDegrees: Double
    public let blinkAmount: Double
    public let caption: String

    public init(
        timestamp: TimeInterval,
        fingerCurls: [Double],
        headYawDegrees: Double,
        headPitchDegrees: Double,
        blinkAmount: Double,
        caption: String
    ) {
        self.timestamp = timestamp
        self.fingerCurls = fingerCurls
        self.headYawDegrees = headYawDegrees
        self.headPitchDegrees = headPitchDegrees
        self.blinkAmount = blinkAmount
        self.caption = caption
    }
}

/// Maps agent turns, gestures, and onboarding milestones into JARVIS Metal/SpriteKit effects
/// and provides an offline 3D robot replay demo.
public struct JarvisHUDController: Sendable {
    public var reduceMotion: Bool

    public init(reduceMotion: Bool = false) {
        self.reduceMotion = reduceMotion
    }

    public func effect(for phase: JarvisAgentPhase, fingerSlot: Int) -> JarvisEffectEvent? {
        switch phase {
        case .idle:
            return nil
        case .thinking:
            return JarvisEffectEvent(
                kind: .arcPulseRing,
                anchor: .finger(fingerSlot),
                color: .cyan,
                particleCount: reduceMotion ? 0 : 12,
                label: "Thinking"
            )
        case .toolRunning:
            return JarvisEffectEvent(
                kind: reduceMotion ? .arcPulseRing : .metalSparkleBurst,
                anchor: .finger(fingerSlot),
                color: .gold,
                particleCount: reduceMotion ? 0 : 28,
                label: "Tool active"
            )
        case .waitingApproval:
            return JarvisEffectEvent(
                kind: .arcPulseRing,
                anchor: .visor,
                color: .amber,
                particleCount: reduceMotion ? 0 : 16,
                label: "Double-blink or tap to approve"
            )
        case .finished:
            return JarvisEffectEvent(
                kind: reduceMotion ? .arcPulseRing : .confettiWave,
                anchor: .fullStage,
                color: .emerald,
                particleCount: reduceMotion ? 0 : 48,
                label: "Turn complete"
            )
        }
    }

    public func effect(for headTurn: HeadTurnDirection) -> JarvisEffectEvent {
        JarvisEffectEvent(
            kind: .headSweepGlow,
            anchor: .visor,
            color: .cyan,
            particleCount: reduceMotion ? 0 : 14,
            label: headTurn == .left ? "Previous agent" : "Next agent"
        )
    }

    /// Deterministic offline 3D robot replay showing Open Palm -> Index Pinch -> Head Turn -> Double Blink.
    public static func jarvisDemoReplay() -> [RobotReplayPoseFrame] {
        [
            RobotReplayPoseFrame(timestamp: 0.0, fingerCurls: [0.05, 0.05, 0.05, 0.05, 0.05], headYawDegrees: 0, headPitchDegrees: 0, blinkAmount: 0.0, caption: "Open palm: Suit armed"),
            RobotReplayPoseFrame(timestamp: 1.0, fingerCurls: [0.65, 0.72, 0.10, 0.10, 0.10], headYawDegrees: 0, headPitchDegrees: 4, blinkAmount: 0.0, caption: "Index pinch: Summoning agent"),
            RobotReplayPoseFrame(timestamp: 2.0, fingerCurls: [0.20, 0.20, 0.20, 0.20, 0.20], headYawDegrees: 24, headPitchDegrees: 0, blinkAmount: 0.0, caption: "Head turn right: Cycling evidence card"),
            RobotReplayPoseFrame(timestamp: 3.0, fingerCurls: [0.10, 0.10, 0.10, 0.10, 0.10], headYawDegrees: 0, headPitchDegrees: 0, blinkAmount: 0.90, caption: "Double-blink: Approved with Metal sparkles"),
        ]
    }
}
