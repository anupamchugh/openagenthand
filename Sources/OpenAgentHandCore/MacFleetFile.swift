import Foundation

/// The file MacItWork writes, `~/.macitwork/fleet.json`.
public struct MacFleetFile: Codable, Equatable, Sendable {
    public enum Failure: LocalizedError, Equatable {
        case schema(String)
        public var errorDescription: String? {
            switch self {
            case .schema(let found):
                "This fleet file is \(found), and Open Agent Hand reads \(MacFleetFile.schema). Update one of the two apps."
            }
        }
    }

    public static let schema = "macitwork.fleet.v1"

    public let schema: String
    public let writtenAt: Date
    public let fleet: MacFleet

    public init(fleet: MacFleet, writtenAt: Date) {
        self.schema = Self.schema
        self.writtenAt = writtenAt
        self.fleet = fleet
    }

    /// Where MacItWork keeps it on this Mac.
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".macitwork/fleet.json")
    }

    /// Decodes a fleet file and refuses any other schema by name.
    public static func decode(_ data: Data) throws -> MacFleetFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(MacFleetFile.self, from: data)
        guard file.schema == Self.schema else { throw Failure.schema(file.schema) }
        return file
    }
}
