import OpenAgentHandCore
import SwiftUI

/// Friendly plain-language status header showing arming state, camera status, and onboarding guidance.
struct FriendlyStatusHeaderView: View {
    let isArmed: Bool
    let armingTitle: String
    let cameraEnabled: Bool
    let cameraStatus: String
    let onToggleCamera: () -> Void
    let onArm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                statusPill(
                    title: armingTitle,
                    symbol: isArmed ? "hand.raised.fill" : "hand.raised",
                    tint: isArmed ? .green : .secondary
                )
                .accessibilityIdentifier("arming-status-pill")

                Button(action: onToggleCamera) {
                    statusPill(
                        title: cameraEnabled ? cameraStatus : "Camera off",
                        symbol: cameraEnabled ? "video.fill" : "video.slash",
                        tint: cameraEnabled ? .blue : .secondary
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera-status-pill")

                Spacer(minLength: 4)

                if !isArmed {
                    Button("Arm Hand", systemImage: "bolt.fill", action: onArm)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }

            Text("Hold an open palm to arm, pinch a finger to wake its agent, or \(Self.press) **Run Team Relay** or any finger card below.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    #if os(iOS)
    private static let press = "tap"
    #else
    private static let press = "click"
    #endif

    private func statusPill(title: String, symbol: String, tint: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(tint)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

/// Primary Agent Team Studio workspace showcasing the 5-Finger Agent Team, live relay, and proposal confirmation.
struct AgentTeamStudioView: View {
    @Bindable var store: AgentTeamStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = [
        GridItem(.adaptive(minimum: 225), spacing: 12, alignment: .top)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            relayControlCard

            if let proposal = store.pendingProposal {
                proposalCard(proposal)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            teamDeckSection

            if !store.activityLog.isEmpty {
                activitySection
            }
        }
        .animation(.snappy(duration: 0.25), value: store.pendingProposal?.id)
        .animation(.snappy(duration: 0.25), value: store.activeRole)
    }

    private var relayControlCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Stacked so the buttons keep their labels on one line on a phone.
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("5-Finger Agent Team Relay")
                        .font(.headline)
                    Text(store.bannerMessage ?? "Watch Thumb route a multi-agent handoff across all 5 fingers and stage a safe proposal.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("team-banner")
                }

                HStack(spacing: 8) {
                    Button {
                        store.runTeamRelay(reduceMotion: reduceMotion)
                    } label: {
                        Label(
                            store.isRelayRunning ? "Running…" : "Run Team Relay",
                            systemImage: store.isRelayRunning ? "sparkles" : "play.fill"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isRelayRunning)
                    .accessibilityIdentifier("run-team-relay")

                    if store.isRelayRunning || store.activeRole != nil || store.pendingProposal != nil {
                        Button("Stop", systemImage: "stop.fill") {
                            store.stopRun()
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("stop-team-relay")
                    }
                }
            }

            // Live 5-finger relay progress strip: finger names when they fit on one line, icons otherwise.
            ViewThatFits(in: .horizontal) {
                relayStrip(showsNames: true)
                relayStrip(showsNames: false)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func relayStrip(showsNames: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(AgentHandRole.allCases.enumerated()), id: \.element.id) { index, role in
                let status = store.stepStatuses[role] ?? .idle
                let isCurrent = store.activeRole == role
                HStack(spacing: 4) {
                    Image(systemName: status.symbolName)
                        .font(.caption2.weight(.semibold))
                    if showsNames {
                        Text(role.studioFinger)
                            .font(.caption2.weight(isCurrent ? .bold : .medium))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .foregroundStyle(isCurrent ? role.accentColor : status.tint)
                .background(
                    (isCurrent ? role.accentColor : status.tint).opacity(isCurrent ? 0.18 : 0.10),
                    in: Capsule()
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(role.studioFinger), \(status.rawValue)")

                if index < AgentHandRole.allCases.count - 1 {
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func proposalCard(_ proposal: AgentHandProposal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("Proposal Ready", systemImage: "hand.raised.app.fill")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .foregroundStyle(.orange)
                    .background(Color.orange.opacity(0.16), in: Capsule())

                Text("\(proposal.role.studioFinger) · \(proposal.role.studioName)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Label(proposal.toolName, systemImage: "checkmark.shield.fill")
                    .font(.caption.monospaced())
                    .foregroundStyle(.teal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.teal.opacity(0.12), in: Capsule())
            }

            Text(proposal.summary)
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("proposal-summary")

            HStack(spacing: 10) {
                Button {
                    store.approvePendingProposal()
                } label: {
                    Label("Apply · \(proposal.actionLabel)", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .accessibilityIdentifier("proposal-apply")

                Button(role: .cancel) {
                    store.dismissPendingProposal()
                } label: {
                    Label("Dismiss", systemImage: "xmark.circle")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("proposal-dismiss")

                Spacer()
            }

            Divider()

            Label(
                "Open Palm to arm · Pinch finger to select · Nod to Apply · Shake to Dismiss",
                systemImage: "sparkles"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("gesture-hints")
        }
        .padding(16)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.45), lineWidth: 1.5)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("proposal-card")
    }

    private var teamDeckSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("5-Finger Agent Team")
                    .font(.headline)
                Spacer()
                Text(store.activeRole == nil ? "All skills dormant" : "1 skill loaded · 4 dormant")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("skill-isolation-badge")
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(AgentHandRole.allCases) { role in
                    fingerCard(for: role)
                }
            }
        }
    }

    private func fingerCard(for role: AgentHandRole) -> some View {
        let skill = store.skills[role]
        let isLoaded = skill?.isActive == true
        let status = store.stepStatuses[role] ?? .idle
        let verifiedTool = store.verifiedTools[role]
        let tools = skill?.allowedToolNames ?? []

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: role.symbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isLoaded ? .white : role.accentColor)
                    .frame(width: 34, height: 34)
                    .background(
                        isLoaded ? role.accentColor : role.accentColor.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(role.studioFinger.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(role.accentColor)
                    Text(role.studioName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Label(status.rawValue, systemImage: status.symbolName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .foregroundStyle(status.tint)
                    .background(status.tint.opacity(0.14), in: Capsule())
            }

            Text(role.tagline)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(isLoaded ? Color.green : Color.secondary.opacity(0.45))
                        .frame(width: 6, height: 6)
                    Text(isLoaded ? "Loaded Tools" : "Dormant Tools")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isLoaded ? .primary : .secondary)
                }

                FlowToolList(
                    tools: tools,
                    isLoaded: isLoaded,
                    verifiedTool: verifiedTool,
                    accent: role.accentColor
                )
            }

            HStack(spacing: 8) {
                Button(isLoaded ? "Active" : "Select \(role.studioFinger)") {
                    store.selectRole(role)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isRelayRunning)

                Button("Propose") {
                    store.proposeForRole(role)
                }
                .buttonStyle(.borderedProminent)
                .tint(role.accentColor)
                .controlSize(.small)
                .disabled(store.isRelayRunning)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isLoaded ? role.accentColor.opacity(0.08) : Color.primary.opacity(0.03),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isLoaded ? role.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                    lineWidth: isLoaded ? 1.5 : 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            guard !store.isRelayRunning else { return }
            store.selectRole(role)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("finger-card-\(role.rawValue)")
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Live Team Activity")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.activityLog.prefix(5)) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: item.role.symbolName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(item.role.accentColor)
                            .frame(width: 22, height: 22)
                            .background(item.role.accentColor.opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.headline)
                                    .font(.subheadline.weight(.medium))
                                if let toolName = item.toolName {
                                    Text(toolName)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.teal)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.teal.opacity(0.12), in: Capsule())
                                }
                            }
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }
}

/// Compact wrapped chips for loaded vs. dormant tool names on each finger card.
private struct FlowToolList: View {
    let tools: [String]
    let isLoaded: Bool
    let verifiedTool: String?
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(tools, id: \.self) { tool in
                let isVerified = verifiedTool == tool
                HStack(spacing: 4) {
                    Image(systemName: isVerified ? "checkmark.circle.fill" : (isLoaded ? "wrench.and.screwdriver.fill" : "lock.fill"))
                        .font(.caption2)
                    Text(tool)
                        .font(.caption2.monospaced())
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .foregroundStyle(isVerified ? .teal : (isLoaded ? accent : .secondary))
                .background(
                    (isVerified ? Color.teal : (isLoaded ? accent : Color.secondary))
                        .opacity(isLoaded || isVerified ? 0.14 : 0.08),
                    in: Capsule()
                )
            }
        }
    }
}
