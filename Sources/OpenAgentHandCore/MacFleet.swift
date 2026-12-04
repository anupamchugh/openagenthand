import Foundation

/// MacItWork's fleet as one hand shows it: each finger is one Mac, bent by what
/// that Mac is doing, and a pinch opens its card with anything that needs you.
///
/// MacItWork writes it to `~/.macitwork/fleet.json` (`macitwork.fleet.v1`): a
/// projection of its task log plus each Mac's load, the same one its iPhone app
/// shows. It holds Mac names, states, task titles and the pending approval card;
/// never prompts, paths or keys. The hand only reads it. Approving still takes
/// Touch ID on the Mac or Face ID on the paired iPhone.
public struct MacFleet: Codable, Equatable, Sendable {
    /// What one Mac is doing. The raw value is MacItWork's wire spelling and the label.
    public enum Status: String, Codable, Sendable, CaseIterable {
        case free = "Free"
        case queued = "Queued"
        case building = "Building"
        case agentRunning = "Agent running"
        case needsYou = "Needs you"
        case unreachable = "Unreachable"

        /// How the finger bends.
        public var phase: AgentEvent.Phase {
            switch self {
            case .building, .agentRunning: .working
            case .needsYou, .queued: .waiting
            case .unreachable: .failed
            case .free: .done
            }
        }
    }

    public struct Mac: Codable, Equatable, Sendable {
        public let name: String
        public let detail: String
        /// Load average per core; about 1.0 means every core is busy.
        public let loadPerCore: Double?
        public let status: Status?
        /// The agent on its current task, e.g. "claude", "codex" or "worker".
        public let agent: String?

        public init(name: String, detail: String, loadPerCore: Double? = nil, status: Status? = nil,
                    agent: String? = nil) {
            self.name = name
            self.detail = detail
            self.loadPerCore = loadPerCore
            self.status = status
            self.agent = agent
        }

        /// How the finger bends. Nil means MacItWork sent no state, and the finger stays open.
        public var phase: AgentEvent.Phase? { status?.phase }
    }

    /// The one action waiting for the owner.
    public struct Approval: Codable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let summary: String
        public let macName: String
        /// The last answer to the same question, when MacItWork has one.
        public let savedAnswer: String?

        public init(id: String, title: String, summary: String, macName: String, savedAnswer: String? = nil) {
            self.id = id
            self.title = title
            self.summary = summary
            self.macName = macName
            self.savedAnswer = savedAnswer
        }
    }

    public struct TaskLine: Codable, Equatable, Identifiable, Sendable {
        public enum Phase: String, Codable, Sendable { case waiting, queued, running, needsInput, done, failed, kept }
        public let id: String
        public let title: String
        public let macName: String
        public let phase: Phase
        public let passed: Bool?

        public init(id: String, title: String, macName: String, phase: Phase, passed: Bool? = nil) {
            self.id = id
            self.title = title
            self.macName = macName
            self.phase = phase
            self.passed = passed
        }

        /// "passed", "failed", "saved answer", "running" and so on.
        public var label: String {
            switch phase {
            case .done: passed == false ? "failed" : "passed"
            case .kept: "saved answer"
            case .needsInput, .waiting: "needs you"
            case .queued, .running, .failed: phase.rawValue
            }
        }
    }

    public let coordinatorName: String
    public let macs: [Mac]
    public let pending: Approval?
    public let running: String?
    public let tasks: [TaskLine]?

    public init(coordinatorName: String, macs: [Mac], pending: Approval? = nil, running: String? = nil,
                tasks: [TaskLine]? = nil) {
        self.coordinatorName = coordinatorName
        self.macs = macs
        self.pending = pending
        self.running = running
        self.tasks = tasks
    }

    /// The fingers that hold Macs, in MacItWork's order (this Mac first). The
    /// thumb pinches the others, so it holds the fleet's "Needs you" instead.
    public static let macFingers: [Agent] = [.researcher, .builder, .reviewer, .tester]

    /// The Mac on `finger`, if the fleet has that many.
    public func mac(on finger: Agent) -> Mac? {
        guard let index = Self.macFingers.firstIndex(of: finger), index < macs.count else { return nil }
        return macs[index]
    }

    /// The approval card a pinch on `finger` opens: the thumb opens whichever
    /// card is pending; a Mac's finger opens it only when it is that Mac's.
    public func needsYou(on finger: Agent) -> Approval? {
        guard let pending else { return nil }
        if finger == .coordinator { return pending }
        return mac(on: finger)?.name == pending.macName ? pending : nil
    }

    /// The tasks on the Mac on `finger`, oldest first.
    public func queue(on finger: Agent) -> [TaskLine] {
        guard let name = mac(on: finger)?.name else { return [] }
        return (tasks ?? []).filter { $0.macName == name }
    }

    /// Each finger's bend: Macs by their state, the thumb waiting while anything needs you.
    public var phases: [Agent: AgentEvent.Phase] {
        var phases: [Agent: AgentEvent.Phase] = [.coordinator: pending == nil ? .done : .waiting]
        for finger in Self.macFingers {
            if let phase = mac(on: finger)?.phase { phases[finger] = phase }
        }
        return phases
    }

    /// A tingle on the finger whose Mac waits on you (and the thumb), and on each unreachable Mac.
    public var tingles: [Tingle] {
        var tingles: [Tingle] = []
        if pending != nil { tingles.append(Tingle(agent: .coordinator, reason: .waitingOnUser)) }
        for finger in Self.macFingers {
            if needsYou(on: finger) != nil { tingles.append(Tingle(agent: finger, reason: .waitingOnUser)) }
            if mac(on: finger)?.phase == .failed { tingles.append(Tingle(agent: finger, reason: .failed)) }
        }
        return tingles
    }
}

extension MacFleet {
    /// Example fleet for screenshots and offline use. Nothing in it is real.
    public static let example = MacFleet(
        coordinatorName: "M4 Pro",
        macs: [.init(name: "M4 Pro", detail: "This Mac · sends jobs", loadPerCore: 0.82, status: .building,
                     agent: "worker"),
               .init(name: "Mini M2", detail: "builder", loadPerCore: 0.41, status: .needsYou, agent: "codex"),
               .init(name: "Intel iMac", detail: "builder", loadPerCore: 0.06, status: .free),
               .init(name: "MacBook Air", detail: "builder", status: .unreachable)],
        pending: .init(id: "example", title: "codex on Mini M2 wants to run swift test --filter TaskStoreTests",
                       summary: "Asked by codex · read-only checkout · Mini M2", macName: "Mini M2",
                       savedAnswer: "Passed at 3a3fc6d, 2 hours ago, on Mini M2. The code changed since: now at 14e1bc0."),
        running: "Ticknote tests (Xcode MCP)",
        tasks: [.init(id: "1", title: "Glint deploy build 008f9cc", macName: "M4 Pro", phase: .done, passed: true),
                .init(id: "2", title: "Ticknote tests (Xcode MCP)", macName: "M4 Pro", phase: .running),
                .init(id: "3", title: "MacItWork TaskStore mcw-pog", macName: "Mini M2", phase: .waiting),
                .init(id: "4", title: "Glint backfill 1d gaps", macName: "Mini M2", phase: .queued),
                .init(id: "5", title: "Glint screen: traffic lights 15m", macName: "Intel iMac", phase: .done,
                      passed: true)])
}
