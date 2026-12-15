import Foundation

/// The request/response side of the native messaging host.
public enum BridgeHost {
    public static let hostName = "com.nexusdesk.bridge"
    /// Derived from the public key in extension/manifest.json.
    public static let extensionID = "dnbacdgjknkfkiokddeebkfkaeeblbdd"

    struct Request: Decodable {
        var type: String
        var payload: ImportPayload?
    }
    public struct Response: Codable {
        public var ok: Bool
        public var error: String?
        public var statuses: [String]?
        public var queued: Int?
        public var lastImport: String?
    }

    public static func handle(_ message: Data, database: URL = AppPaths.database, inbox: URL = AppPaths.inbox,
                              now: Date = Date()) -> Response {
        do {
            guard message.count <= ExtensionImport.maxBytes,
                  let request = try? JSONDecoder().decode(Request.self, from: message) else {
                throw StoreError("The request could not be understood.")
            }
            let exists = FileManager.default.fileExists(atPath: database.path)
            let data = exists ? try Store.snapshot(of: database) : AppData()
            let last = SyncHistory.lastSuccess(.browserExtension, in: data).map { ISO8601DateFormatter().string(from: $0) }
            switch request.type {
            case "ping":
                return Response(ok: true, lastImport: last)
            case "preview", "import":
                guard let payload = request.payload else { throw StoreError("No assignments were sent.") }
                let encoded = try JSONEncoder().encode(payload)
                let checked = try ExtensionImport.decode(encoded)
                if request.type == "preview" {
                    return Response(ok: true, statuses: ExtensionImport.preview(checked, against: data, now: now), lastImport: last)
                }
                guard !checked.assignments.isEmpty else { throw StoreError("There is nothing to import.") }
                try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
                let name = "\(Int(now.timeIntervalSince1970 * 1000))-\(UUID().uuidString).json"
                try encoded.write(to: inbox.appendingPathComponent(name), options: .atomic)
                return Response(ok: true, queued: checked.assignments.count, lastImport: last)
            default:
                throw StoreError("Unknown request.")
            }
        } catch {
            return Response(ok: false, error: error.localizedDescription)
        }
    }

    /// Native messaging framing: a 4-byte native-endian length followed by JSON.
    public static func run(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        while let header = try? input.read(upToCount: 4), header.count == 4 {
            let length = header.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }
            guard length > 0, length <= ExtensionImport.maxBytes else { return }
            var body = Data()
            while body.count < length, let chunk = try? input.read(upToCount: length - body.count), !chunk.isEmpty { body.append(chunk) }
            guard body.count == length, let reply = try? JSONEncoder().encode(handle(body)) else { return }
            var size = UInt32(reply.count)
            output.write(Data(bytes: &size, count: 4) + reply)
        }
    }

    /// Writes the manifest that lets Chrome launch the bridge for our extension only.
    public static func install(executable: URL, directory: URL) throws -> URL {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw StoreError("The bridge program is missing from the app bundle.")
        }
        let manifest: [String: Any] = [
            "name": hostName,
            "description": "Nexus Desk import bridge",
            "path": executable.path,
            "type": "stdio",
            "allowed_origins": ["chrome-extension://\(extensionID)/"],
        ]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(hostName).json")
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
        return url
    }
}
