import Foundation

/// Detects an intentional double-blink from `ARFaceAnchor` eye-blink blendshapes (`0...1`)
/// so users can approve an agent's evidence card hands-free without false fires on single blinks.
public struct DoubleBlinkDetector: Sendable {
    public var closeThreshold: Double
    public var openThreshold: Double
    public var doubleBlinkWindow: TimeInterval

    private var eyesClosed = false
    private var lastBlinkCompletedAt: TimeInterval?

    public init(
        closeThreshold: Double = 0.75,
        openThreshold: Double = 0.30,
        doubleBlinkWindow: TimeInterval = 0.65
    ) {
        self.closeThreshold = closeThreshold
        self.openThreshold = openThreshold
        self.doubleBlinkWindow = doubleBlinkWindow
    }

    /// Returns `true` on the frame the second blink finishes within `doubleBlinkWindow`.
    public mutating func update(leftBlink: Double, rightBlink: Double, at time: TimeInterval) -> Bool {
        let bothClosed = leftBlink >= closeThreshold && rightBlink >= closeThreshold
        let bothOpen = leftBlink <= openThreshold && rightBlink <= openThreshold

        if !eyesClosed && bothClosed {
            eyesClosed = true
            return false
        }

        if eyesClosed && bothOpen {
            eyesClosed = false
            if let prev = lastBlinkCompletedAt, time - prev <= doubleBlinkWindow {
                lastBlinkCompletedAt = nil
                return true
            }
            lastBlinkCompletedAt = time
        }
        return false
    }

    public mutating func reset() {
        eyesClosed = false
        lastBlinkCompletedAt = nil
    }
}

public enum HeadTurnDirection: String, Equatable, Sendable {
    case left
    case right
}

/// Detects an intentional head turn (yaw in degrees) to cycle or dismiss agent cards,
/// requiring the head to return near center before firing again.
public struct HeadTurnDetector: Sendable {
    public var triggerDegrees: Double
    public var resetDegrees: Double
    private var armed = true

    public init(triggerDegrees: Double = 22.0, resetDegrees: Double = 8.0) {
        self.triggerDegrees = triggerDegrees
        self.resetDegrees = resetDegrees
    }

    public mutating func update(yawDegrees: Double) -> HeadTurnDirection? {
        if !armed {
            if abs(yawDegrees) <= resetDegrees { armed = true }
            return nil
        }
        if yawDegrees <= -triggerDegrees {
            armed = false
            return .left
        }
        if yawDegrees >= triggerDegrees {
            armed = false
            return .right
        }
        return nil
    }
}

public enum SuperheroOnboardingStep: Int, CaseIterable, Equatable, Sendable {
    case armOpenPalm = 0
    case pinchSelectAgent = 1
    case inspectAndApprove = 2
    case crossAppHandoff = 3
    case completed = 4

    public var instruction: String {
        switch self {
        case .armOpenPalm:
            "Hold your palm open to arm the hand."
        case .pinchSelectAgent:
            "Pinch thumb + index to summon your first fingertip agent."
        case .inspectAndApprove:
            "Read the evidence card, then double-blink or tap Approve."
        case .crossAppHandoff:
            "Pinch thumb + ring to hand off a result to another Alcor app."
        case .completed:
            "Suit online — you control every agent at your fingertips."
        }
    }
}

public enum SuperheroOnboardingEvent: Equatable, Sendable {
    case openPalmArmed
    case fingerPinchSelected(finger: String)
    case evidenceApprovedByBlinkOrTap
    case handoffDispatched(targetApp: String)
}

/// Deterministic 3-step interactive onboarding flow teaching new users fingertip & face-gesture agent control.
public struct SuperheroOnboardingGuide: Sendable {
    public private(set) var currentStep: SuperheroOnboardingStep = .armOpenPalm

    public init() {}

    @discardableResult
    public mutating func handle(_ event: SuperheroOnboardingEvent) -> SuperheroOnboardingStep {
        switch (currentStep, event) {
        case (.armOpenPalm, .openPalmArmed):
            currentStep = .pinchSelectAgent
        case (.pinchSelectAgent, .fingerPinchSelected):
            currentStep = .inspectAndApprove
        case (.inspectAndApprove, .evidenceApprovedByBlinkOrTap):
            currentStep = .crossAppHandoff
        case (.crossAppHandoff, .handoffDispatched):
            currentStep = .completed
        default:
            break
        }
        return currentStep
    }
}
