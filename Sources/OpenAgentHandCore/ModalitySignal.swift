import CoreGraphics
import Foundation

/// High-level workflow commands produced by any supported input modality.
public enum AgentWorkflowCommand: Equatable, Codable, Sendable {
    case arm
    case selectRole(AgentHandRole)
    case runTurn(AgentHandRole?)
    case stepPrevious
    case stepNext
    case approveProposal
    case dismissProposal
    case stopRun
    /// Hand the active task to another finger's agent.
    case handOff(to: AgentHandRole)
}

/// Hand-driven gestures (open-hand arming, finger pinches, fist stop, and the flick that throws a task on).
public enum HandModalityGesture: Equatable, Codable, Sendable {
    case openHandHold
    case pinch(AgentHandRole)
    case fistStop
    /// A quick sideways throw that hands the active task to `role`. `FlickDetector` reports it.
    case flick(to: AgentHandRole)
}

/// Face and eye accessibility/multimodal cues.
public enum FaceEyeGesture: Equatable, Codable, Sendable {
    case blinkConfirm
    case browRaiseConfirm
    case gazeDwell(AgentHandRole)
}

/// Head-pose discrete cues derived from pitch/yaw motion.
public enum HeadPoseGesture: Equatable, Codable, Sendable {
    case nod
    case shake
    case turnLeft
    case turnRight
}

/// PoseKit-compatible normalized body-joint summary (0...1 coordinates) for posture/rep triggers.
public struct BodyJointSummary: Equatable, Codable, Sendable {
    public enum Posture: String, Codable, Equatable, Sendable {
        case neutral
        case armsRaised
        case leanForward
        case squatOrRepBottom
    }

    public var posture: Posture
    public var leftShoulderY: Double
    public var rightShoulderY: Double
    public var leftWristY: Double
    public var rightWristY: Double
    public var hipCenterY: Double
    public var completedRepCount: Int

    public init(
        posture: Posture,
        leftShoulderY: Double = 0.7,
        rightShoulderY: Double = 0.7,
        leftWristY: Double = 0.5,
        rightWristY: Double = 0.5,
        hipCenterY: Double = 0.45,
        completedRepCount: Int = 0
    ) {
        self.posture = posture
        self.leftShoulderY = leftShoulderY
        self.rightShoulderY = rightShoulderY
        self.leftWristY = leftWristY
        self.rightWristY = rightWristY
        self.hipCenterY = hipCenterY
        self.completedRepCount = completedRepCount
    }

    /// True when both wrists sit clearly above shoulder level.
    public var hasArmsRaised: Bool {
        posture == .armsRaised || (leftWristY > leftShoulderY + 0.08 && rightWristY > rightShoulderY + 0.08)
    }
}

/// Body-movement cues driven by a PoseKit-compatible joint summary.
public enum BodyMovementGesture: Equatable, Codable, Sendable {
    case armsRaisedArm(BodyJointSummary)
    case repTrigger(role: AgentHandRole, summary: BodyJointSummary)
    case postureApprove(BodyJointSummary)
    case postureStop(BodyJointSummary)
}

/// A typed, timestamped observation from any supported input modality.
public enum ModalitySignal: Equatable, Codable, Sendable {
    case hand(HandModalityGesture, confidence: Double = 1.0)
    case faceEye(FaceEyeGesture, confidence: Double = 1.0)
    case headPose(HeadPoseGesture, confidence: Double = 1.0)
    case body(BodyMovementGesture, confidence: Double = 1.0)
    case neutral

    public var confidence: Double {
        switch self {
        case let .hand(_, confidence),
             let .faceEye(_, confidence),
             let .headPose(_, confidence),
             let .body(_, confidence):
            confidence
        case .neutral:
            1.0
        }
    }

    /// The canonical workflow command this signal maps to once debounce and arming checks pass.
    public var mappedCommand: AgentWorkflowCommand? {
        switch self {
        case .neutral:
            return nil
        case let .hand(gesture, _):
            switch gesture {
            case .openHandHold: return .arm
            case let .pinch(role): return .selectRole(role)
            case .fistStop: return .stopRun
            case let .flick(role): return .handOff(to: role)
            }
        case let .faceEye(gesture, _):
            switch gesture {
            case .blinkConfirm, .browRaiseConfirm: return .approveProposal
            case let .gazeDwell(role): return .selectRole(role)
            }
        case let .headPose(gesture, _):
            switch gesture {
            case .nod: return .approveProposal
            case .shake: return .dismissProposal
            case .turnLeft: return .stepPrevious
            case .turnRight: return .stepNext
            }
        case let .body(gesture, _):
            switch gesture {
            case let .armsRaisedArm(summary):
                return summary.hasArmsRaised ? .arm : nil
            case let .repTrigger(role, summary):
                return summary.completedRepCount > 0 ? .runTurn(role) : nil
            case .postureApprove:
                return .approveProposal
            case .postureStop:
                return .stopRun
            }
        }
    }
}

/// Debounce and arming timing thresholds that prevent accidental twitches from firing commands.
public struct ModalityDebounceConfig: Equatable, Codable, Sendable {
    public var minimumConfidence: Double
    public var armHoldDuration: TimeInterval
    public var handPinchDwell: TimeInterval
    public var faceEyeConfirmDwell: TimeInterval
    public var gazeSelectDwell: TimeInterval
    public var headPoseDwell: TimeInterval
    public var bodyTriggerDwell: TimeInterval
    public var cooldownDuration: TimeInterval
    public var armTimeout: TimeInterval
    public var maxFrameGap: TimeInterval

    public init(
        minimumConfidence: Double = 0.70,
        armHoldDuration: TimeInterval = 0.15,
        handPinchDwell: TimeInterval = 0.18,
        faceEyeConfirmDwell: TimeInterval = 0.15,
        gazeSelectDwell: TimeInterval = 0.35,
        headPoseDwell: TimeInterval = 0.20,
        bodyTriggerDwell: TimeInterval = 0.25,
        cooldownDuration: TimeInterval = 0.30,
        armTimeout: TimeInterval = 12.0,
        maxFrameGap: TimeInterval = 0.50
    ) {
        self.minimumConfidence = minimumConfidence
        self.armHoldDuration = armHoldDuration
        self.handPinchDwell = handPinchDwell
        self.faceEyeConfirmDwell = faceEyeConfirmDwell
        self.gazeSelectDwell = gazeSelectDwell
        self.headPoseDwell = headPoseDwell
        self.bodyTriggerDwell = bodyTriggerDwell
        self.cooldownDuration = cooldownDuration
        self.armTimeout = armTimeout
        self.maxFrameGap = maxFrameGap
    }

    public func requiredDwell(for signal: ModalitySignal) -> TimeInterval {
        switch signal {
        case .neutral:
            return .infinity
        case let .hand(gesture, _):
            switch gesture {
            case .openHandHold: return armHoldDuration
            case .pinch, .fistStop, .flick: return handPinchDwell
            }
        case let .faceEye(gesture, _):
            switch gesture {
            case .blinkConfirm, .browRaiseConfirm: return faceEyeConfirmDwell
            case .gazeDwell: return gazeSelectDwell
            }
        case .headPose:
            return headPoseDwell
        case let .body(gesture, _):
            switch gesture {
            case .armsRaisedArm: return armHoldDuration
            case .repTrigger, .postureApprove, .postureStop: return bodyTriggerDwell
            }
        }
    }
}

/// Deterministic, stateful router that converts timestamped multimodal signals into
/// unified `AgentWorkflowCommand` values with arming, dwell, and release debounce.
public struct ModalityCommandRouter: Sendable {
    public let config: ModalityDebounceConfig

    public private(set) var isArmed: Bool = false
    private var armedAt: TimeInterval?
    private var candidateCommand: AgentWorkflowCommand?
    private var candidateSince: TimeInterval = 0
    private var lastFrameTime: TimeInterval?
    private var lastFiredCommand: AgentWorkflowCommand?
    private var lastFiredAt: TimeInterval?
    private var awaitingReleaseFor: AgentWorkflowCommand?

    public init(config: ModalityDebounceConfig = ModalityDebounceConfig()) {
        self.config = config
    }

    /// Resets in-flight dwell candidates and arming state.
    public mutating func reset() {
        isArmed = false
        armedAt = nil
        candidateCommand = nil
        candidateSince = 0
        lastFrameTime = nil
        lastFiredCommand = nil
        lastFiredAt = nil
        awaitingReleaseFor = nil
    }

    /// Processes one timestamped signal and returns a command only when arming,
    /// confidence, dwell, release, and cooldown requirements are satisfied.
    public mutating func process(_ signal: ModalitySignal, at time: TimeInterval) -> AgentWorkflowCommand? {
        if let lastFrameTime, time <= lastFrameTime || time - lastFrameTime > config.maxFrameGap {
            candidateCommand = nil
            awaitingReleaseFor = nil
        }
        lastFrameTime = time

        if isArmed, let armedAt, time - armedAt > config.armTimeout {
            isArmed = false
            self.armedAt = nil
        }

        guard signal.confidence >= config.minimumConfidence, let command = signal.mappedCommand else {
            candidateCommand = nil
            awaitingReleaseFor = nil
            return nil
        }

        // Prevent repeated firing while the user holds the same gesture without releasing.
        if awaitingReleaseFor == command {
            return nil
        }
        awaitingReleaseFor = nil

        // Non-arming commands require an armed session (except explicit stopRun safety override).
        if !isArmed && command != .arm && command != .stopRun {
            candidateCommand = nil
            return nil
        }

        // Enforce cooldown between consecutive identical commands.
        if lastFiredCommand == command, let lastFiredAt, time - lastFiredAt < config.cooldownDuration {
            candidateCommand = nil
            return nil
        }

        if candidateCommand != command {
            candidateCommand = command
            candidateSince = time
            return nil
        }

        let requiredDwell = config.requiredDwell(for: signal)
        guard time - candidateSince >= requiredDwell else {
            return nil
        }

        candidateCommand = nil
        lastFiredCommand = command
        lastFiredAt = time
        awaitingReleaseFor = command

        switch command {
        case .arm:
            isArmed = true
            armedAt = time
        case .stopRun:
            isArmed = false
            armedAt = nil
        default:
            // Refresh arm window on deliberate user interaction.
            if isArmed {
                armedAt = time
            }
        }

        return command
    }

    /// Routes a gesture that its detector has already debounced, such as a double blink, a head
    /// turn that must return to centre, or a flick. It fires on its one frame with no dwell, but
    /// still needs confidence, an armed hand (except arm and stop) and the cooldown.
    /// It leaves the held-gesture dwell of `process(_:at:)` alone, so a face camera's events can
    /// interleave with hand frames.
    public mutating func processDebounced(_ signal: ModalitySignal, at time: TimeInterval) -> AgentWorkflowCommand? {
        if isArmed, let armedAt, time - armedAt > config.armTimeout {
            isArmed = false
            self.armedAt = nil
        }
        guard signal.confidence >= config.minimumConfidence, let command = signal.mappedCommand else { return nil }
        guard isArmed || command == .arm || command == .stopRun else { return nil }
        if lastFiredCommand == command, let lastFiredAt, time - lastFiredAt < config.cooldownDuration {
            return nil
        }
        lastFiredCommand = command
        lastFiredAt = time
        switch command {
        case .arm:
            isArmed = true
            armedAt = time
        case .stopRun:
            isArmed = false
            armedAt = nil
        default:
            armedAt = time
        }
        return command
    }
}
