import CoreGraphics
import Foundation

/// Everything a finger's craft can be told to do. Take-off is deliberately missing:
/// only an on-screen button lifts a craft, never a gesture or a plan.
public enum DroneCommand: String, Codable, CaseIterable, Sendable {
    case hover, nudgeForward, climb, descend, land, returnHome, stop

    public var title: String {
        switch self {
        case .hover: "Hover"
        case .nudgeForward: "Nudge forward"
        case .climb: "Climb"
        case .descend: "Descend"
        case .land: "Land"
        case .returnHome: "Return home"
        case .stop: "Stop"
        }
    }

    /// Commands that repeat while the user keeps holding their gesture.
    var repeatsWhileHeld: Bool { [.nudgeForward, .climb, .descend].contains(self) }
}

/// The hand shapes that fly the fleet.
public enum DroneGesture: String, CaseIterable, Sendable {
    case openPalm, point, thumbsUp, thumbsDown, fist

    public var command: DroneCommand {
        switch self {
        case .openPalm: .hover
        case .point: .nudgeForward
        case .thumbsUp: .climb
        case .thumbsDown: .descend
        case .fist: .stop
        }
    }

    /// Reads a shape from one hand. Thumbs up and down share a shape and differ only by which way
    /// the thumb points, so a sideways thumb reads as nothing.
    public init?(_ joints: HandJoints) {
        guard let shape = HandShape(joints) else { return nil }
        var thumbRise: CGFloat?
        if let tip = joints[.thumbTip], let base = joints[.thumbMP], let palm = joints.palmLength, palm > 0 {
            thumbRise = (tip.y - base.y) / palm
        }
        self.init(shape: shape, thumbRise: thumbRise)
    }

    /// `thumbRise` is how far the thumb tip sits above its middle joint, in palm lengths
    /// (Vision's y axis points up).
    public init?(shape: HandShape, thumbRise: CGFloat?) {
        switch shape {
        case .openPalm: self = .openPalm
        case .point: self = .point
        case .fist: self = .fist
        case .thumbsUp:
            guard let thumbRise, abs(thumbRise) >= 0.25 else { return nil }
            self = thumbRise > 0 ? .thumbsUp : .thumbsDown
        case .peace, .loveYou: return nil
        }
    }
}

/// Turns a stream of per-frame gestures into commands. A gesture must be held briefly before it
/// fires; a fist fires faster than the rest. Movement commands repeat at a calm pace while held,
/// the others fire once per hold.
public struct DroneGestureRouter: Sendable {
    public var holdDuration: TimeInterval = 0.20
    public var stopHoldDuration: TimeInterval = 0.10
    public var repeatInterval: TimeInterval = 0.80
    public var maxFrameGap: TimeInterval = 0.50

    private var candidate: DroneGesture?
    private var candidateSince: TimeInterval = 0
    private var lastFired: TimeInterval?
    private var lastFrame: TimeInterval?

    public init() {}

    public mutating func update(_ gesture: DroneGesture?, at time: TimeInterval) -> DroneCommand? {
        if let lastFrame, time < lastFrame || time - lastFrame > maxFrameGap {
            candidate = nil
        }
        lastFrame = time
        guard let gesture else {
            candidate = nil
            return nil
        }
        if candidate != gesture {
            candidate = gesture
            candidateSince = time
            lastFired = nil
        }
        let command = gesture.command
        if let lastFired {
            guard command.repeatsWhileHeld, time - lastFired >= repeatInterval else { return nil }
        } else {
            let required = gesture == .fist ? stopHoldDuration : holdDuration
            guard time - candidateSince >= required else { return nil }
        }
        lastFired = time
        return command
    }
}

/// Trips once when no hand has been seen for `timeout` seconds, and re-arms when a hand returns.
public struct DroneWatchdog: Sendable {
    public let timeout: TimeInterval
    private var lastSeen: TimeInterval?
    public private(set) var isTripped = false

    public init(timeout: TimeInterval = 0.5) {
        self.timeout = timeout
    }

    public mutating func handSeen(at time: TimeInterval) {
        lastSeen = time
        isTripped = false
    }

    /// Starts the clock without a hand, so a camera that never sees one still trips.
    public mutating func start(at time: TimeInterval) {
        lastSeen = time
        isTripped = false
    }

    /// True only on the check that trips it.
    public mutating func check(at time: TimeInterval) -> Bool {
        guard !isTripped, let lastSeen, time - lastSeen >= timeout else { return false }
        isTripped = true
        return true
    }
}
