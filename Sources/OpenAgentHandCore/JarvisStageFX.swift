import Foundation

/// Visual feedback shown when an agent changes state, finishes a step, or receives a gesture.
/// Nothing pulses, blinks or flashes: rings hold still, and particles are opt-in celebrations.
public enum JarvisEffectKind: String, Equatable, Sendable, Codable {
    case metalSparkleBurst
    case confettiWave
    case steadyRing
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

/// Maps agent turns, gestures, and onboarding milestones into HUD effects
/// and provides an offline 3D robot replay demo.
///
/// Every state shows a steady ring by default. Sparkles and confetti appear only when
/// `celebrations` is on and Reduce Motion is off.
public struct JarvisHUDController: Sendable {
    public var reduceMotion: Bool
    public var celebrations: Bool

    public init(reduceMotion: Bool = false, celebrations: Bool = false) {
        self.reduceMotion = reduceMotion
        self.celebrations = celebrations
    }

    private var showsParticles: Bool { celebrations && !reduceMotion }

    public func effect(for phase: JarvisAgentPhase, fingerSlot: Int) -> JarvisEffectEvent? {
        switch phase {
        case .idle:
            nil
        case .thinking:
            ring(.finger(fingerSlot), .cyan, "Thinking")
        case .toolRunning:
            showsParticles
                ? JarvisEffectEvent(kind: .metalSparkleBurst, anchor: .finger(fingerSlot), color: .gold, particleCount: 28, label: "Tool active")
                : ring(.finger(fingerSlot), .gold, "Tool active")
        case .waitingApproval:
            ring(.visor, .amber, "Double-blink or tap to approve")
        case .finished:
            showsParticles
                ? JarvisEffectEvent(kind: .confettiWave, anchor: .fullStage, color: .emerald, particleCount: 48, label: "Turn complete")
                : ring(.fullStage, .emerald, "Turn complete")
        }
    }

    public func effect(for headTurn: HeadTurnDirection) -> JarvisEffectEvent {
        JarvisEffectEvent(
            kind: .headSweepGlow,
            anchor: .visor,
            color: .cyan,
            particleCount: 0,
            label: headTurn == .left ? "Previous agent" : "Next agent"
        )
    }

    private func ring(_ anchor: JarvisAnchor, _ color: JarvisColorToken, _ label: String) -> JarvisEffectEvent {
        JarvisEffectEvent(kind: .steadyRing, anchor: anchor, color: color, particleCount: 0, label: label)
    }

    /// Deterministic offline 3D robot replay showing Open Palm -> Index Pinch -> Head Turn -> Double Blink.
    public static func jarvisDemoReplay() -> [RobotReplayPoseFrame] {
        [
            RobotReplayPoseFrame(timestamp: 0.0, fingerCurls: [0.05, 0.05, 0.05, 0.05, 0.05], headYawDegrees: 0, headPitchDegrees: 0, blinkAmount: 0.0, caption: "Open palm: Suit armed"),
            RobotReplayPoseFrame(timestamp: 1.0, fingerCurls: [0.65, 0.72, 0.10, 0.10, 0.10], headYawDegrees: 0, headPitchDegrees: 4, blinkAmount: 0.0, caption: "Index pinch: Summoning agent"),
            RobotReplayPoseFrame(timestamp: 2.0, fingerCurls: [0.20, 0.20, 0.20, 0.20, 0.20], headYawDegrees: 24, headPitchDegrees: 0, blinkAmount: 0.0, caption: "Head turn right: Cycling evidence card"),
            RobotReplayPoseFrame(timestamp: 3.0, fingerCurls: [0.10, 0.10, 0.10, 0.10, 0.10], headYawDegrees: 0, headPitchDegrees: 0, blinkAmount: 0.90, caption: "Double-blink: Approved"),
        ]
    }
}
