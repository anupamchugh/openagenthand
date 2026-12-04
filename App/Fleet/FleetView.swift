import OpenAgentHandCore
import RealityKit
import SwiftUI

/// Five simulated craft, one per finger, flown by buttons, hand shapes or an approved plan.
/// Nothing here talks to real hardware.
struct FleetView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = FleetStore()
    @State private var cameraOn = false
    @State private var cameraStatus = "Camera off"
    @State private var goal = "Show me a short loop and bring it home"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FleetScene(fleet: store.fleet, selected: store.selected)
                    .frame(height: 300)
                    .background(Color(white: 0.08))
                    .clipShape(.rect(cornerRadius: 18))
                    .accessibilityElement()
                    .accessibilityLabel("Fleet scene")
                    .accessibilityValue(store.fleet.crafts.map(\.summary).joined(separator: ". "))

                Text(store.status)
                    .font(.headline)
                    .accessibilityIdentifier("fleet-status")

                craftPicker
                commandButtons
                cameraSection
                planSection

                VStack(alignment: .leading, spacing: 6) {
                    Text("Each finger shows its craft").font(.subheadline.weight(.semibold))
                    RobotHandView(pose: store.snapshot.pose(through: CraftKind.allCases.count))
                        .frame(height: 170)
                        .background(.black)
                        .clipShape(.rect(cornerRadius: 14))
                    Text("Straight: on the pad · half bent: moving · mostly bent: hovering · fully bent: stopped")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Fleet simulator")
        .task {
            let frame = 1.0 / 30
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(frame))
                store.tick(seconds: frame, instantly: reduceMotion)
            }
        }
        .task(id: cameraOn) {
            if cameraOn { await runCamera() }
        }
        .onDisappear { cameraOn = false }
    }

    private var craftPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.fleet.crafts, id: \.kind) { craft in
                    Button {
                        store.selected = craft.kind
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(craft.kind.agent.finger) · \(craft.kind.title)").font(.subheadline.weight(.semibold))
                            Text(craft.phase.rawValue.capitalized).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(craft.kind.color.opacity(store.selected == craft.kind ? 0.45 : 0.15), in: .rect(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(store.selected == craft.kind ? Color.primary : .clear, lineWidth: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.selected == craft.kind ? .isSelected : [])
                    .accessibilityIdentifier("craft-\(craft.kind.rawValue)")
                }
            }
        }
    }

    private var commandButtons: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Take off all", systemImage: "arrow.up.circle", action: store.takeOffAll)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("fleet-takeoff")
                Button("Stop all", systemImage: "stop.fill", role: .destructive) { store.send(.stop) }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .accessibilityIdentifier("fleet-stop")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach([DroneCommand.hover, .nudgeForward, .climb, .descend, .land, .returnHome], id: \.self) { command in
                    Button(command.title, systemImage: command.symbol) { store.send(command) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    private var cameraSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(cameraOn ? "Stop camera" : "Fly with my hand", systemImage: cameraOn ? "stop.fill" : "camera") {
                cameraOn.toggle()
                if !cameraOn { cameraStatus = "Camera off" }
            }
            .buttonStyle(.bordered)
            Text(cameraOn ? "\(cameraStatus) · \(store.lastGesture?.label ?? "no shape")" : cameraStatus)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Pinch a finger to pick its craft · open palm hovers · point nudges forward · thumbs up climbs · thumbs down descends · fist stops every craft. If no hand is seen for half a second, every craft hovers. Only the button takes off.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("Flight plan").font(.subheadline.weight(.semibold))
            TextField("What should the fleet do?", text: $goal)
                .textFieldStyle(.roundedBorder)
            Button(store.isPlanning ? "Planning…" : "Propose a plan", systemImage: "list.bullet.rectangle") {
                store.propose(goal: goal)
            }
            .buttonStyle(.bordered)
            .disabled(store.isPlanning || store.runningStep != nil)

            if let plan = store.proposal {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.proposalSource).font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(plan.steps.enumerated()), id: \.offset) { offset, step in
                        Text("\(offset + 1). \(step.craft.title) · \(step.command.title)")
                    }
                    ForEach(Array(store.proposalProblems.enumerated()), id: \.offset) { _, problem in
                        Label(problem.explanation, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    HStack {
                        Button("Approve and fly", action: store.approveProposal)
                            .buttonStyle(.borderedProminent)
                            .disabled(!store.proposalProblems.isEmpty)
                        Button("Dismiss", action: store.dismissProposal)
                            .buttonStyle(.bordered)
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            }
        }
    }

    private func runCamera() async {
        let capture = CameraCapture()
        defer {
            capture.stop()
            store.cameraStopped()
        }
        do {
            cameraStatus = "Starting camera…"
            _ = try await capture.start()
            store.cameraStarted()
            cameraStatus = "Camera on"
            for await frame in capture.frames {
                guard !Task.isCancelled else { break }
                store.handle(frame)
            }
        } catch {
            guard !Task.isCancelled else { return }
            cameraOn = false
            cameraStatus = error.localizedDescription
        }
    }
}

/// The RealityKit stage: ground, pads, five craft and a steady selection ring.
private struct FleetScene: View {
    var fleet: DroneFleet
    var selected: CraftKind

    @State private var crafts: [CraftKind: Entity] = [:]
    @State private var ring: Entity?

    var body: some View {
        RealityView { content in
            #if os(iOS)
            content.camera = .virtual
            #endif
            let root = Entity()
            root.addChild(CraftModels.ground())
            var made: [CraftKind: Entity] = [:]
            for craft in fleet.crafts {
                let pad = CraftModels.pad(for: craft.kind)
                pad.position = SIMD3<Float>(craft.home)
                root.addChild(pad)
                let entity = CraftModels.entity(for: craft.kind)
                root.addChild(entity)
                made[craft.kind] = entity
            }
            let ring = CraftModels.selectionRing()
            root.addChild(ring)

            let sun = DirectionalLight()
            sun.light.intensity = 2500
            sun.look(at: .zero, from: [1.5, 3, 2], relativeTo: nil)
            root.addChild(sun)
            // RealityKit's default virtual camera looks down −z from near the origin: set the
            // stage back and tip it toward the camera so the fleet reads from slightly above.
            root.orientation = simd_quatf(angle: 0.38, axis: [1, 0, 0])
            root.position = [0, -0.55, -2.1]
            content.add(root)
            crafts = made
            self.ring = ring
            place(made, ring)
        } update: { _ in
            place(crafts, ring)
        }
    }

    private func place(_ entities: [CraftKind: Entity], _ ring: Entity?) {
        for craft in fleet.crafts {
            // Sit grounded craft just above their pad.
            entities[craft.kind]?.position = SIMD3<Float>(craft.position) + [0, 0.06, 0]
        }
        let home = fleet[selected].home
        ring?.position = SIMD3<Float>(home) + [0, 0.002, 0]
    }
}

extension DroneCommand {
    var symbol: String {
        switch self {
        case .hover: "pause.circle"
        case .nudgeForward: "arrow.up.forward"
        case .climb: "arrow.up"
        case .descend: "arrow.down"
        case .land: "arrow.down.to.line"
        case .returnHome: "house"
        case .stop: "stop.fill"
        }
    }
}

extension DroneGesture {
    var label: String {
        switch self {
        case .openPalm: "open palm"
        case .point: "point"
        case .thumbsUp: "thumbs up"
        case .thumbsDown: "thumbs down"
        case .fist: "fist"
        }
    }
}

extension DroneFlightPlan.Problem {
    var explanation: String {
        switch self {
        case .empty: "The plan has no steps."
        case let .tooLong(count): "The plan has \(count) steps; the limit is \(DroneFlightPlan.maximumSteps)."
        case let .unknownStep(text): "Unknown step: \(text)"
        case let .containsStop(step): "Step \(step) uses stop. Only your fist or the Stop button stops."
        case let .craftGrounded(craft, step): "Step \(step): \(craft.title) is on its pad. Plans cannot take off."
        case let .aboveCeiling(craft, step): "Step \(step): \(craft.title) would climb above the ceiling."
        case let .unsafeEnding(craft): "\(craft.title) must end hovering, landed or home."
        }
    }
}
