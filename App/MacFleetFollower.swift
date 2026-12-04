import OpenAgentHandCore
import SwiftUI

/// Follows MacItWork's fleet: its file on this Mac, the bridge from an iPhone,
/// or example data. Read-only: nothing here can approve or run anything.
@MainActor @Observable
final class MacFleetFollower {
    enum Source {
        case file(URL)
        case feed(EventFeed)
        case example
    }

    var fleet: MacFleet?
    var status = "Not following MacItWork"
    private(set) var sourceID: UUID?
    private var source: Source?

    var isExample: Bool { if case .example = source { true } else { false } }

    func follow(_ source: Source) {
        self.source = source
        fleet = nil
        status = "Connecting…"
        sourceID = UUID()
    }

    func stop() {
        source = nil
        sourceID = nil
        status = fleet == nil ? "Not following MacItWork" : "Stopped · last fleet received"
    }

    /// Reads the source until it changes. The file is decoded only when MacItWork rewrites it.
    func run(_ id: UUID) async {
        guard let source else { return }
        var lastWrite: Date?
        while sourceID == id, !Task.isCancelled {
            switch source {
            case .example:
                fleet = .example
                status = "Example data · nothing here is real"
                return
            case .file(let url):
                lastWrite = read(url, after: lastWrite)
            case .feed(let feed):
                await read(feed, id: id)
            }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
    }

    /// Decodes the file when it was written after `lastWrite`; returns the write time it read.
    private func read(_ url: URL, after lastWrite: Date?) -> Date? {
        guard let written = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        else {
            status = "No fleet yet. Open MacItWork on this Mac."
            return nil
        }
        guard written != lastWrite else { return lastWrite }
        do {
            let received = try MacFleetFile.decode(Data(contentsOf: url)).fleet
            fleet = received
            status = "Following MacItWork on \(received.coordinatorName)"
            return written
        } catch {
            status = error.localizedDescription
            return lastWrite
        }
    }

    private func read(_ feed: EventFeed, id: UUID) async {
        do {
            let received = try await feed.macFleet()
            guard sourceID == id else { return }
            fleet = received
            status = "Following MacItWork on \(received.coordinatorName) through the bridge"
        } catch {
            guard sourceID == id else { return }
            status = fleet == nil ? error.localizedDescription : "Bridge unavailable · last fleet received"
        }
    }
}
