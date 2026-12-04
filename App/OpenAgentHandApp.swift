import OpenAgentHandCore
import SwiftUI

@main
struct OpenAgentHandApp: App {
    var body: some Scene {
        WindowGroup("Open Agent Hand") {
            NavigationStack {
                AgentHandView()
            }
            #if os(macOS)
            .frame(minWidth: 520, minHeight: 620)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 780, height: 860)
        #endif
    }
}

private struct AgentHandView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case team = "Agent Team", macs = "Macs", hello = "Hello World", feed = "Live feed"
        var id: Self { self }
    }

    enum Intent: String, CaseIterable, Identifiable {
        case inspect = "Inspect", talk = "Talk", actions = "Actions"
        var id: Self { self }
    }

    struct Selection: Identifiable {
        let agent: Agent
        let intent: Intent
        let mode: Mode
        var id: Agent { agent }
    }

    struct Exchange {
        let sent = "Hello, world!"
        var received: String?
        var reply: String?
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = ProcessInfo.processInfo.arguments.contains("-macs-example") ? Mode.macs : Mode.team
    @State private var macs = MacFleetFollower()
    @State private var teamStore = AgentTeamStore()
    @State private var intent = Intent.inspect
    @State private var selection: Selection?
    @State private var cameraEnabled = false
    @State private var cameraStatus = "Camera off"
    @State private var cameraName = ""
    @State private var lastPinch: Agent?
    @State private var hasSeenHand = false
    @State private var showCameraPose = false
    @State private var faceGestures = false
    @AppStorage(AnimatedHandView.animateFingersKey) private var animateFingers = false
    @State private var cameraPose: HandPose?
    @State private var exchange: Exchange?
    @State private var activeAgent: Agent?
    @State private var runID = 0
    @State private var draft = ""
    @State private var talked: String?
    @State private var address = ""
    @State private var token = ""
    @State private var feed: EventFeed?
    @State private var feedID: UUID?
    @State private var feedStatus = "Disconnected"
    @State private var snapshot: AgentSnapshot?
    @State private var replayPosition: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FriendlyStatusHeaderView(
                    isArmed: teamStore.isArmed,
                    armingTitle: teamStore.armingTitle,
                    cameraEnabled: cameraEnabled,
                    cameraStatus: cameraStatus,
                    onToggleCamera: toggleCamera,
                    onArm: { teamStore.arm() }
                )

                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                AnimatedHandView(cue: handCue, tingles: tingles)
                    .frame(height: 235)
                    .frame(maxWidth: .infinity)
                    .background(.black)
                    .clipShape(.rect(cornerRadius: 18))
                    .overlay(alignment: .bottomLeading) {
                        Label(handHeroCaption, systemImage: showCameraPose && cameraPose != nil ? "video.fill" : "hand.raised.fingers.spread.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(10)
                    }

                Toggle("Animate fingers", isOn: $animateFingers)
                    .font(.subheadline)
                    .help("Working fingers sway slowly. They stay still under Reduce Motion.")
                    .accessibilityIdentifier("animate-fingers")

                switch mode {
                case .team:
                    AgentTeamStudioView(store: teamStore)
                case .macs:
                    MacFleetControls(follower: macs, select: select)
                case .hello:
                    helloControls
                case .feed:
                    feedControls
                }

                cameraControls
            }
            .padding()
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Open Agent Hand")
        .toolbar {
            NavigationLink { FleetView() } label: { Label("Fleet simulator", systemImage: "airplane") }
                .accessibilityIdentifier("open-fleet")
        }
        .sheet(item: $selection, content: card)
        .task(id: [cameraEnabled, faceGestures]) {
            if cameraEnabled { await runCamera() }
        }
        .task(id: macs.sourceID) {
            if let id = macs.sourceID { await macs.run(id) }
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-macs-example") { macs.follow(.example) }
        }
        .task(id: feedID) {
            if let id = feedID, let feed { await readFeed(feed, id: id) }
        }
        .task(id: runID) {
            if activeAgent == .researcher { await finishExchange() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { stopCamera() }
        }
        .onDisappear { stopCamera() }
    }

    private var handHeroCaption: String {
        if showCameraPose, cameraPose != nil {
            return "Mirroring live camera hand"
        }
        switch mode {
        case .team:
            if let pending = teamStore.pendingProposal {
                return "\(pending.role.studioFinger) · \(pending.role.studioName) awaiting confirmation"
            }
            if let role = teamStore.activeRole {
                return "\(role.studioFinger) · \(role.studioName) active"
            }
            return teamStore.isArmed ? "Hand armed · open palm ready" : "Shadow Hand · Standby"
        case .macs:
            return macs.status
        case .hello:
            return helloStatus
        case .feed:
            return feedStatus
        }
    }

    /// What each finger should play next. A mirrored camera hand springs to each new reading.
    private var handCue: HandMotionCue {
        if showCameraPose, let cameraPose { return HandMotionCue(settlingTo: cameraPose) }
        switch mode {
        case .team:
            return HandMotionCue(cues: teamStore.fingerCues)
        case .feed:
            guard let snapshot else { return HandMotionCue() }
            let count = replayPosition ?? snapshot.events.count
            var cues: [Agent: FingerMotion.Cue] = [:]
            for agent in Agent.allCases {
                if let phase = snapshot.latest(for: agent, through: count)?.phase {
                    cues[agent] = .phase(FingerMotion.Phase(phase))
                }
            }
            return HandMotionCue(cues: cues)
        case .macs:
            return HandMotionCue(cues: (macs.fleet?.phases ?? [:]).mapValues { .phase(FingerMotion.Phase($0)) })
        case .hello:
            return HandMotionCue(cues: activeAgent.map { [$0: .phase(.working)] } ?? [:])
        }
    }

    private var tingles: [Tingle] {
        switch mode {
        case .team:
            teamStore.tingles
        case .feed:
            snapshot.map { Tingle.tingles(in: $0, through: replayPosition ?? $0.events.count) } ?? []
        case .macs:
            macs.fleet?.tingles ?? []
        case .hello:
            []
        }
    }

    private var helloControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(helloStatus).font(.headline).accessibilityIdentifier("hello-status")
            Button(exchange == nil ? "Run Hello World" : "Run again", systemImage: "play.fill", action: run)
                .buttonStyle(.borderedProminent)
                .disabled(activeAgent != nil)
            Picker("Pinch action", selection: $intent) {
                ForEach(Intent.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            ViewThatFits(in: .horizontal) {
                HStack { helloButtons }
                VStack(alignment: .leading) { helloButtons }
            }
        }
    }

    private var helloButtons: some View {
        ForEach([Agent.researcher, .reviewer]) { agent in
            Button("\(name(agent, in: .hello)) · \(agent.finger)") { select(agent) }
                .buttonStyle(.bordered)
        }
    }

    private var feedControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(feedStatus).font(.headline).accessibilityIdentifier("feed-status")
            if feedID == nil {
                TextField("http://127.0.0.1:8672", text: $address)
                    .accessibilityIdentifier("feed-address")
                SecureField("Session token", text: $token)
                    .accessibilityIdentifier("feed-token")
                Button("Connect", action: connect).buttonStyle(.borderedProminent)
            } else {
                Button("Disconnect") {
                    feedID = nil
                    feed = nil
                    feedStatus = snapshot == nil ? "Disconnected" : "Disconnected · last received run"
                }
            }
            if let snapshot, !snapshot.events.isEmpty {
                let count = snapshot.events.count
                Toggle("Replay", isOn: Binding(
                    get: { replayPosition != nil },
                    set: { replayPosition = $0 ? 1 : nil }
                ))
                if let position = replayPosition {
                    HStack {
                        Text("Event \(position) of \(count)")
                            .monospacedDigit()
                            .accessibilityIdentifier("replay-position")
                        Spacer()
                        Stepper("Replay event", value: Binding(
                            get: { replayPosition ?? 1 },
                            set: { replayPosition = $0 }
                        ), in: 1...count)
                        .labelsHidden()
                    }
                }
                ForEach(Agent.allCases) { agent in
                    let phase = snapshot.latest(for: agent, through: replayPosition ?? count)?.phase
                    Button("\(agent.finger) · \(name(agent, in: .feed)) · \(phase?.rawValue.capitalized ?? "Idle")") {
                        select(agent)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .textFieldStyle(.roundedBorder)
    }

    private var cameraControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Button(cameraEnabled ? "Stop camera" : "Enable camera pinches",
                   systemImage: cameraEnabled ? "stop.fill" : "camera",
                   action: toggleCamera)
            .buttonStyle(.bordered)
            Text(cameraStatus)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("camera-status")
            if cameraEnabled {
                Toggle("Mirror my hand", isOn: $showCameraPose)
                Toggle("Face and head gestures", isOn: $faceGestures)
                    .help("Double-blink to approve. Turn your head to step between fingers.")
                if !cameraName.isEmpty {
                    Text(cameraName).font(.footnote).foregroundStyle(.secondary)
                }
                if let lastPinch {
                    Text("Last pinch · \(lastPinch.finger)")
                        .font(.footnote)
                        .accessibilityIdentifier("last-pinch")
                }
            }
            Text(cameraHint)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var cameraHint: String {
        switch mode {
        case .team:
            "Open Palm to arm · Pinch a finger to select its agent · Closed Fist to stop · Or click any finger card above."
        case .hello:
            "Hold one hand in view with thumb apart. Touch thumb to index or ring. Both agents also have buttons."
        case .feed:
            "Hold one hand in view with thumb apart, then touch a fingertip to inspect that agent. Use the button for the thumb role."
        case .macs:
            "Each finger is one Mac. Touch thumb to a fingertip to open that Mac's card. The thumb's button opens whatever needs you."
        }
    }

    private func toggleCamera() {
        if cameraEnabled {
            stopCamera()
        } else {
            cameraStatus = "Starting camera…"
            cameraEnabled = true
        }
    }

    private var helloStatus: String {
        switch activeAgent {
        case .researcher: "Greeter sent a message"
        case .reviewer: "Receiver received the message"
        default: exchange?.reply == nil ? "Ready to run" : "Exchange complete"
        }
    }

    private func name(_ agent: Agent, in mode: Mode) -> String {
        if mode == .hello { return agent == .researcher ? "Greeter" : "Receiver" }
        if mode == .macs { return agent == .coordinator ? "Needs you" : macs.fleet?.mac(on: agent)?.name ?? agent.finger }
        return agent.rawValue.capitalized
    }

    private func select(_ agent: Agent) {
        guard selection == nil, mode == .feed || mode == .macs || [.researcher, .reviewer].contains(agent) else { return }
        if mode == .macs, macs.fleet == nil { return }
        draft = ""
        talked = nil
        selection = Selection(agent: agent, intent: mode == .hello ? intent : .inspect, mode: mode)
    }

    private func card(_ choice: Selection) -> some View {
        NavigationStack {
            Form {
                if choice.mode == .macs, let fleet = macs.fleet {
                    MacFleetCard(fleet: fleet, finger: choice.agent)
                } else {
                switch choice.intent {
                case .inspect:
                    inspect(choice)
                case .talk:
                    TextField("Type or dictate a message", text: $draft)
                        .accessibilityIdentifier("agent-message")
                    Button("Send message") {
                        let message = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        talked = choice.agent == .researcher ? "Hello! I heard “\(message)”." : receiverReply(to: message)
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let talked { row("Reply", talked, id: "agent-talk-reply") }
                case .actions:
                    Button("Run Hello World again") {
                        selection = nil
                        run()
                    }
                    .disabled(activeAgent != nil)
                    Button("Clear exchange", role: .destructive) {
                        exchange = nil
                        selection = nil
                    }
                    .disabled(exchange == nil || activeAgent != nil)
                }
                }
            }
            .navigationTitle("\(choice.intent.rawValue) · \(name(choice.agent, in: choice.mode))")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { selection = nil }
                        .accessibilityIdentifier("agent-done")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 395, minHeight: 265)
        #endif
    }

    @ViewBuilder private func inspect(_ choice: Selection) -> some View {
        if choice.mode == .feed {
            if let snapshot, let event = snapshot.latest(for: choice.agent, through: replayPosition ?? snapshot.events.count) {
                row("Event", event.detail, id: "agent-feed-detail")
                row("Status", event.phase.rawValue.capitalized, id: "agent-feed-phase")
            } else {
                Text("No event for this agent.")
            }
        } else if let exchange {
            if choice.agent == .researcher {
                row("Sent", exchange.sent, id: "agent-sent")
            } else {
                row("Received", exchange.received ?? "Waiting for message", id: "agent-received")
                row("Replied", exchange.reply ?? "Waiting for reply", id: "agent-replied")
            }
        } else {
            Text("Run Hello World to see an exchange.")
        }
    }

    private func row(_ title: String, _ value: String, id: String) -> some View {
        LabeledContent(title, value: value)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(value))
            .accessibilityIdentifier(id)
    }

    private func run() {
        guard activeAgent == nil else { return }
        exchange = Exchange()
        activeAgent = .researcher
        runID += 1
    }

    private func finishExchange() async {
        guard let greeting = exchange?.sent else { return }
        let duration: Duration = .milliseconds(reduceMotion ? 150 : 550)
        do {
            try await Task.sleep(for: duration)
            exchange?.received = greeting
            activeAgent = .reviewer
            try await Task.sleep(for: duration)
            exchange?.reply = receiverReply(to: greeting)
            activeAgent = nil
        } catch {
            activeAgent = nil
            exchange = nil
        }
    }

    private func receiverReply(to message: String) -> String {
        message == "Hello, world!" ? "Hello back!" : "I received “\(message)”."
    }

    private func stopCamera() {
        cameraEnabled = false
        cameraPose = nil
        cameraName = ""
        lastPinch = nil
        hasSeenHand = false
        cameraStatus = "Camera off"
    }

    private func runCamera() async {
        let capture = CameraCapture(readsFace: faceGestures)
        defer { capture.stop() }
        do {
            let name = try await capture.start()
            try Task.checkCancellation()
            cameraName = name
            cameraStatus = "Camera on · waiting for frames"
            var recognizer = PinchRecognizer()
            var modalityRouter = ModalityCommandRouter()
            var flicks = FlickDetector()
            var faceHead = FaceHeadSensor()
            for await frame in capture.frames {
                guard !Task.isCancelled else { break }
                let pose = frame.hand.flatMap(HandPose.init)
                if showCameraPose { cameraPose = pose }
                let status: String
                if frame.hand != nil {
                    hasSeenHand = true
                    status = mode == .team
                        ? "Hand detected · open palm to arm or pinch a finger"
                        : "Hand detected · hold a pinch"
                } else if hasSeenHand {
                    status = "Hand seen earlier · bring one hand back into view"
                } else {
                    status = "Camera frames live · no hand seen yet"
                }
                if cameraStatus != status { cameraStatus = status }

                if mode == .team {
                    var impulses: [ModalitySignal] = []
                    if let direction = flicks.update(frame.hand, at: frame.time) {
                        impulses.append(.hand(.flick(to: direction.target(from: teamStore.activeRole ?? .chugyCoordinator))))
                    }
                    if let face = frame.face {
                        impulses += faceHead.signals(for: face, at: frame.time)
                    } else {
                        faceHead.lostFace()
                    }
                    for signal in impulses {
                        if let command = modalityRouter.processDebounced(signal, at: frame.time) {
                            teamStore.handleMultimodalCommand(command)
                        }
                    }
                    if let shape = pose.flatMap(HandShape.init) {
                        let signal: ModalitySignal = switch shape {
                        case .openPalm: .hand(.openHandHold)
                        case .fist: .hand(.fistStop)
                        default: .neutral
                        }
                        if let command = modalityRouter.process(signal, at: frame.time) {
                            teamStore.handleMultimodalCommand(command)
                        }
                    } else {
                        _ = modalityRouter.process(.neutral, at: frame.time)
                    }
                }

                if let agent = recognizer.update(frame.hand, at: frame.time) {
                    lastPinch = agent
                    if mode == .team {
                        teamStore.selectRole(AgentHandRole(agent: agent))
                    } else {
                        select(agent)
                    }
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            cameraEnabled = false
            cameraStatus = error.localizedDescription
        }
    }

    private func connect() {
        do {
            feed = try EventFeed(address: address.isEmpty ? "http://127.0.0.1:8672" : address, token: token)
            token = ""
            snapshot = nil
            replayPosition = nil
            feedStatus = "Connecting…"
            feedID = UUID()
        } catch {
            feedStatus = error.localizedDescription
        }
    }

    private func readFeed(_ feed: EventFeed, id: UUID) async {
        while !Task.isCancelled {
            do {
                let received = try await feed.snapshot()
                guard feedID == id, !Task.isCancelled else { return }
                if received.runID != snapshot?.runID {
                    replayPosition = nil
                } else if let position = replayPosition, position > received.events.count {
                    replayPosition = received.events.isEmpty ? nil : received.events.count
                }
                snapshot = received
                feedStatus = "Live feed connected"
            } catch {
                guard feedID == id, !Task.isCancelled else { return }
                feedStatus = snapshot == nil ? error.localizedDescription : "Feed unavailable · last received run"
            }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
    }
}
