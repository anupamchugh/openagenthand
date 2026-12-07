import Foundation
import Testing
@testable import OpenAgentHandCore

struct MacFleetTests {
    /// What MacItWork writes to ~/.macitwork/fleet.json (macitwork.fleet.v1), with a field this reader ignores.
    static let file = #"""
    {
      "fleet" : {
        "coordinatorName" : "M4 Pro",
        "lastResult" : { "finishedAt" : "2026-12-04T15:45:00Z", "message" : "ok", "succeeded" : true, "title" : "Build" },
        "macs" : [
          { "agent" : "worker", "detail" : "This Mac · sends jobs", "loadPerCore" : 0.82, "name" : "M4 Pro", "status" : "Building" },
          { "agent" : "codex", "detail" : "builder", "loadPerCore" : 0.41, "name" : "Mini M2", "status" : "Needs you" },
          { "detail" : "builder", "name" : "Intel iMac", "status" : "Free" },
          { "detail" : "builder", "name" : "MacBook Air", "status" : "Unreachable" },
          { "detail" : "builder", "name" : "Studio", "status" : "Free" }
        ],
        "pending" : { "id" : "A1", "macName" : "Mini M2", "savedAnswer" : "Passed at 3a3fc6d.", "summary" : "Read-only", "title" : "Ask claude about Rifflet" },
        "tasks" : [
          { "id" : "1", "macName" : "Mini M2", "phase" : "waiting", "title" : "Ask claude about Rifflet" },
          { "id" : "2", "macName" : "M4 Pro", "phase" : "done", "passed" : true, "title" : "Build" }
        ]
      },
      "schema" : "macitwork.fleet.v1",
      "writtenAt" : "2026-12-04T16:00:00Z"
    }
    """#

    @Test func eachFingerIsOneMacBentByWhatItIsDoing() throws {
        let fleet = try MacFleetFile.decode(Data(Self.file.utf8)).fleet
        #expect(fleet.mac(on: .researcher)?.name == "M4 Pro")
        #expect(fleet.mac(on: .tester)?.name == "MacBook Air")
        #expect(fleet.mac(on: .coordinator) == nil)
        #expect(fleet.phases == [.coordinator: .waiting, .researcher: .working, .builder: .waiting,
                                 .reviewer: .done, .tester: .failed])
    }

    @Test func aPinchOpensTheNeedsYouCardOnlyOnThatMacsFingerAndTheThumb() throws {
        let fleet = try MacFleetFile.decode(Data(Self.file.utf8)).fleet
        #expect(fleet.needsYou(on: .builder)?.title == "Ask claude about Rifflet")
        #expect(fleet.needsYou(on: .builder)?.savedAnswer == "Passed at 3a3fc6d.")
        #expect(fleet.needsYou(on: .coordinator)?.id == "A1")
        #expect(fleet.needsYou(on: .researcher) == nil)
        #expect(fleet.queue(on: .builder).map(\.id) == ["1"])
        #expect(Set(fleet.tingles) == [Tingle(agent: .coordinator, reason: .waitingOnUser),
                                       Tingle(agent: .builder, reason: .waitingOnUser),
                                       Tingle(agent: .tester, reason: .failed)])
    }

    @Test func anotherSchemaIsRefusedByName() {
        let other = Self.file.replacingOccurrences(of: "macitwork.fleet.v1", with: "macitwork.fleet.v2")
        #expect(throws: MacFleetFile.Failure.schema("macitwork.fleet.v2")) {
            try MacFleetFile.decode(Data(other.utf8))
        }
    }

    @Test func nothingPendingLeavesTheThumbOpenAndAMacWithoutAStateStill() {
        let fleet = MacFleet(coordinatorName: "M4 Pro", macs: [.init(name: "M4 Pro", detail: "")])
        #expect(fleet.phases == [.coordinator: .done])
        #expect(fleet.tingles.isEmpty)
        #expect(fleet.needsYou(on: .coordinator) == nil)
    }
}
