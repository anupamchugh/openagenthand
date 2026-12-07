import OpenAgentHandCore
import SwiftUI

/// What a pinch on one finger opens: that Mac, its queue, and its Needs-you card.
struct MacFleetCard: View {
    let fleet: MacFleet
    let finger: Agent

    var body: some View {
        if let approval = fleet.needsYou(on: finger) {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(approval.title).font(.headline).accessibilityIdentifier("needs-you-title")
                    Text(approval.summary).font(.callout).foregroundStyle(.secondary)
                }
                if let saved = approval.savedAnswer {
                    Label(saved, systemImage: "clock.arrow.circlepath")
                        .font(.callout)
                        .accessibilityIdentifier("needs-you-saved")
                }
                Text("Approve on \(fleet.coordinatorName) with Touch ID, or in MacItWork on your iPhone with Face ID. Open Agent Hand only shows the card.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Label("Needs you · \(approval.macName)", systemImage: "hand.raised.fill").foregroundStyle(.orange)
            }
        } else if finger == .coordinator {
            Text("Nothing needs you right now.")
        }
        if let mac = fleet.mac(on: finger) {
            Section(mac.name) {
                LabeledContent("Status", value: mac.status?.rawValue ?? "Unknown")
                if let agent = mac.agent { LabeledContent("Agent", value: agent) }
                if let load = mac.loadPerCore { LabeledContent("Load", value: "\(Int((load * 100).rounded()))%") }
                LabeledContent("Role", value: mac.detail)
            }
            let queue = fleet.queue(on: finger)
            Section("Queue") {
                if queue.isEmpty { Text("Nothing has run here yet.").foregroundStyle(.secondary) }
                ForEach(queue) { task in
                    LabeledContent(task.title, value: task.label)
                }
            }
        } else if finger != .coordinator {
            Text("No Mac on this finger.")
        }
    }
}
