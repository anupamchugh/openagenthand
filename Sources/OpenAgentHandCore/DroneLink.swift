import Foundation
import Synchronization

/// Something that carries typed commands to craft. The app talks only to this protocol, so a
/// hardware link can replace the simulator later. A Tello link, for example, would send
/// `command` once, map `takeOff` to `takeoff`, `stop` to `stop`, and the movement commands to
/// short `rc a b c d` bursts over UDP to 192.168.10.1:8889. No hardware link exists yet.
public protocol DroneLink: Sendable {
    func takeOff(_ craft: CraftKind?) async throws
    func send(_ command: DroneCommand, to craft: CraftKind) async throws
    /// The latest known state of every craft.
    func fleet() async -> DroneFleet
}

/// The only `DroneLink` today: a `DroneFleet` advanced by the caller's clock.
public final class SimulatedDroneLink: DroneLink {
    private let state: Mutex<DroneFleet>

    public init(fleet: DroneFleet = DroneFleet()) {
        state = Mutex(fleet)
    }

    public func takeOff(_ craft: CraftKind?) async throws {
        state.withLock { $0.takeOff(craft) }
    }

    public func send(_ command: DroneCommand, to craft: CraftKind) async throws {
        state.withLock { $0.apply(command, to: craft) }
    }

    public func fleet() async -> DroneFleet {
        current
    }

    public var current: DroneFleet { state.withLock { $0 } }

    public func holdAll() {
        state.withLock { $0.holdAll() }
    }

    public func advance(by seconds: Double, instantly: Bool = false) {
        state.withLock { $0.advance(by: seconds, instantly: instantly) }
    }
}
