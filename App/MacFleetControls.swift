import OpenAgentHandCore
import SwiftUI

/// The Macs mode's controls: where the fleet comes from, then one button per finger.
struct MacFleetControls: View {
    let follower: MacFleetFollower
    let select: (Agent) -> Void
    @State private var address = ""
    @State private var token = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(follower.status).font(.headline).accessibilityIdentifier("macs-status")
            if follower.sourceID == nil || follower.isExample {
                HStack {
                    #if os(macOS)
                    Button("Follow MacItWork on this Mac", systemImage: "desktopcomputer") {
                        follower.follow(.file(MacFleetFile.defaultURL))
                    }
                    .buttonStyle(.borderedProminent)
                    #endif
                    Button("Show example", systemImage: "eye") { follower.follow(.example) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("macs-example")
                }
                DisclosureGroup("Through the bridge") {
                    TextField("http://127.0.0.1:8672", text: $address)
                    SecureField("Session token", text: $token)
                    Button("Connect") {
                        do {
                            let feed = try EventFeed(address: address.isEmpty ? "http://127.0.0.1:8672" : address,
                                                     token: token)
                            token = ""
                            follower.follow(.feed(feed))
                        } catch {
                            follower.status = error.localizedDescription
                        }
                    }
                }
                .textFieldStyle(.roundedBorder)
            } else {
                Button("Stop following") { follower.stop() }
            }
            if let fleet = follower.fleet {
                ForEach(MacFleet.fingers) { finger in
                    Button("\(finger.finger) · \(fleet.label(for: finger))") { select(finger) }
                        .buttonStyle(.bordered)
                        .tint(fleet.needsYou(on: finger) != nil ? .orange : nil)
                        .accessibilityIdentifier("mac-finger-\(finger.rawValue)")
                }
            }
        }
    }
}

extension MacFleet {
    /// The fingers the Macs mode shows, thumb first.
    static let fingers: [Agent] = [.coordinator] + macFingers

    func label(for finger: Agent) -> String {
        if finger == .coordinator {
            return pending == nil ? "Nothing needs you" : "Needs you"
        }
        guard let mac = mac(on: finger) else { return "No Mac" }
        return "\(mac.name) · \(mac.status?.rawValue ?? "Unknown")"
    }
}
