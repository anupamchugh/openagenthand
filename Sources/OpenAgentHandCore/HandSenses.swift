import CoreGraphics
import Foundation

// MARK: - Flick

public enum FlickDirection: String, Equatable, Sendable {
    /// Toward smaller x in the camera image.
    case left
    /// Toward larger x in the camera image.
    case right

    /// The finger a flick throws the task to: the next finger along, wrapping round.
    public func target(from role: AgentHandRole) -> AgentHandRole {
        role.stepped(by: self == .right ? 1 : -1)
    }
}

/// Spots a quick sideways throw of the whole hand: the palm crosses `minimumPalms` palm lengths
/// within `window` seconds. After a throw it waits `cooldown` seconds, so the return swing
/// doesn't throw back.
public struct FlickDetector: Sendable {
    public var minimumPalms: CGFloat
    public var window: TimeInterval
    public var cooldown: TimeInterval

    private var samples: [(time: TimeInterval, x: CGFloat)] = []
    private var quietUntil: TimeInterval = -.infinity

    public init(minimumPalms: CGFloat = 1.5, window: TimeInterval = 0.3, cooldown: TimeInterval = 0.8) {
        self.minimumPalms = minimumPalms
        self.window = window
        self.cooldown = cooldown
    }

    public mutating func update(_ hand: HandJoints?, at time: TimeInterval) -> FlickDirection? {
        guard let hand, let centre = hand.palmCentre, let palm = hand.palmLength, palm > 0.02 else {
            samples.removeAll()
            return nil
        }
        if let last = samples.last, time <= last.time { samples.removeAll() }
        samples.append((time, centre.x))
        samples.removeAll { time - $0.time > window }
        guard time >= quietUntil, let first = samples.first else { return nil }
        let travel = centre.x - first.x
        guard abs(travel) >= minimumPalms * palm else { return nil }
        samples.removeAll()
        quietUntil = time + cooldown
        return travel > 0 ? .right : .left
    }
}

// MARK: - Face and head

/// One face reading: eye-blink amounts (0 open ... 1 closed) and head yaw in degrees.
public struct FaceReading: Equatable, Sendable {
    public var leftBlink: Double
    public var rightBlink: Double
    public var yawDegrees: Double

    public init(leftBlink: Double, rightBlink: Double, yawDegrees: Double) {
        self.leftBlink = leftBlink
        self.rightBlink = rightBlink
        self.yawDegrees = yawDegrees
    }
}

/// Runs `DoubleBlinkDetector` and `HeadTurnDetector` over face readings and reports what they
/// saw as modality signals for `ModalityCommandRouter.processDebounced(_:at:)`.
public struct FaceHeadSensor: Sendable {
    private var blinks: DoubleBlinkDetector
    private var turns: HeadTurnDetector

    public init(blinks: DoubleBlinkDetector = DoubleBlinkDetector(), turns: HeadTurnDetector = HeadTurnDetector()) {
        self.blinks = blinks
        self.turns = turns
    }

    public mutating func signals(for reading: FaceReading, at time: TimeInterval) -> [ModalitySignal] {
        var signals: [ModalitySignal] = []
        if blinks.update(leftBlink: reading.leftBlink, rightBlink: reading.rightBlink, at: time) {
            signals.append(.faceEye(.blinkConfirm))
        }
        switch turns.update(yawDegrees: reading.yawDegrees) {
        case .left: signals.append(.headPose(.turnLeft))
        case .right: signals.append(.headPose(.turnRight))
        case nil: break
        }
        return signals
    }

    /// Forget a half-seen blink, for when the face leaves the frame.
    public mutating func lostFace() {
        blinks.reset()
    }
}

// MARK: - Tingle

/// An agent that needs the user to look: it failed, it is waiting on them, or its proposal is ready.
/// The app shows a steady ring on the finger and plays one haptic when it first appears.
public struct Tingle: Hashable, Identifiable, Sendable {
    public enum Reason: String, CaseIterable, Sendable {
        case failed, waitingOnUser, proposalReady

        /// Lower is more urgent.
        var urgency: Int {
            switch self {
            case .failed: 0
            case .waitingOnUser: 1
            case .proposalReady: 2
            }
        }
    }

    public let agent: Agent
    public let reason: Reason

    public init(agent: Agent, reason: Reason) {
        self.agent = agent
        self.reason = reason
    }

    public var id: String { "\(agent.rawValue).\(reason.rawValue)" }

    public var message: String {
        switch reason {
        case .failed: "\(agent.finger) failed. Take a look."
        case .waitingOnUser: "\(agent.finger) is waiting on you."
        case .proposalReady: "\(agent.finger) has a proposal ready."
        }
    }

    /// A ring that holds still on the finger. It never pulses or carries particles.
    public var ring: JarvisEffectEvent {
        let color: JarvisColorToken = switch reason {
        case .failed: .amber
        case .waitingOnUser: .cyan
        case .proposalReady: .gold
        }
        let slot = Agent.allCases.firstIndex(of: agent) ?? 0
        return JarvisEffectEvent(kind: .steadyRing, anchor: .finger(slot), color: color, particleCount: 0, label: message)
    }

    /// The most urgent first, then thumb to little finger.
    public static func ordered(_ tingles: some Sequence<Tingle>) -> [Tingle] {
        tingles.sorted {
            ($0.reason.urgency, Agent.allCases.firstIndex(of: $0.agent) ?? 0)
                < ($1.reason.urgency, Agent.allCases.firstIndex(of: $1.agent) ?? 0)
        }
    }

    /// Agents whose latest event in the first `count` events failed or waits on the user.
    public static func tingles(in snapshot: AgentSnapshot, through count: Int) -> [Tingle] {
        ordered(Agent.allCases.compactMap { agent -> Tingle? in
            switch snapshot.latest(for: agent, through: count)?.phase {
            case .failed: Tingle(agent: agent, reason: .failed)
            case .waiting: Tingle(agent: agent, reason: .waitingOnUser)
            default: nil
            }
        })
    }
}

/// Decides when a tingle earns its one haptic: the first time it appears, and again only after
/// it has cleared.
public struct TingleSense: Sendable {
    public private(set) var showing: [Tingle] = []

    public init() {}

    /// Takes the tingles showing now and returns the most urgent one that is new, if any.
    public mutating func update(_ current: [Tingle]) -> Tingle? {
        let fresh = current.filter { !showing.contains($0) }
        showing = Tingle.ordered(Set(current))
        return Tingle.ordered(fresh).first
    }
}
