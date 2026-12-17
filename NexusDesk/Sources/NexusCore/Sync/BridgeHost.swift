import Foundation

/// The request/response side of the native messaging host.
public enum BridgeHost {
    public static let hostName = "com.nexusdesk.bridge"
    /// Derived from the public key in NexusExtension/manifest.json.
    public static let extensionID = "dnbacdgjknkfkiokddeebkfkaeeblbdd"

    struct Request: Decodable {
        var type: String
        var payload: ImportPayload?
        var batches: [String]?
        // sync
        var protocolNumber: Int?
        var account: SyncAccount?
        var replica: String?
        var link: Bool?
        var preview: Bool?
        var calendar: Bool?
        var values: [WireValue]?
        /// Where the previous reply stopped: the last key and field received.
        var after: String?
        enum CodingKeys: String, CodingKey {
            case type, payload, batches, account, replica, link, preview, calendar, values, after
            case protocolNumber = "protocol"
        }
    }
    public struct Response: Codable {
        public var ok: Bool
        public var error: String?
        public var statuses: [String]?
        public var queued: Int?
        public var lastImport: String?
        /// The name of a queued import, to ask about later.
        public var batch: String?
        public var receipts: [String: ImportReceipt]?
        /// Open assignments waiting for you to choose between disagreeing sources.
        public var conflicts: Int?
        /// Which of the previewed assignments are among them, so batches can be added up without counting twice.
        public var conflicted: [String]?
        /// What this app can do beyond importing, e.g. {"sync": 1}.
        public var protocols: [String: Int]?
        /// A short name for a refusal the extension acts on.
        public var code: String?
        /// Whether the app has saved the link to this account.
        public var linked: Bool?
        public var values: [WireValue]?
        /// Set when there is more to fetch.
        public var next: String?
        /// Assignments here that stay local because their number or school isn't known.
        public var unmatched: Int?
    }
    static let pageSize = 1500

    public static func handle(_ message: Data, database: URL = AppPaths.database, inbox: URL = AppPaths.inbox,
                              now: Date = Date()) -> Response {
        do {
            guard message.count <= ExtensionImport.maxBytes,
                  (try? JSONGuard.checkDepth(message, limit: 9)) != nil,
                  let request = try? JSONDecoder().decode(Request.self, from: message) else {
                throw StoreError("The request could not be understood.")
            }
            let exists = FileManager.default.fileExists(atPath: database.path)
            let data = exists ? try Store.snapshot(of: database) : AppData()
            let last = SyncHistory.lastSuccess(.browserExtension, in: data).map { ISO8601DateFormatter().string(from: $0) }
            switch request.type {
            case "ping":
                return Response(ok: true, lastImport: last, protocols: ["sync": SharedSync.protocolVersion])
            case "sync":
                return try sync(request, data: data, database: database, inbox: inbox, now: now)
            case "preview", "import":
                guard let payload = request.payload else { throw StoreError("No assignments were sent.") }
                let encoded = try JSONEncoder().encode(payload)
                let checked = try ExtensionImport.decode(encoded)
                if ExtensionImport.otherAccount(checked, data) != nil {
                    return Response(ok: false, error: ExtensionImport.accountRefusal, code: "other-account")
                }
                if request.type == "preview" {
                    let conflicts = data.assignments.filter { $0.deletedAt == nil && !$0.isCompleted && !$0.conflicts.isEmpty }.count
                    let asked = Set(checked.assignments.compactMap(\.schoologyId))
                    let conflicted = data.assignments.filter { $0.deletedAt == nil && !$0.isCompleted && !$0.conflicts.isEmpty }
                        .compactMap(\.schoologyID).filter { asked.contains($0) }
                    return Response(ok: true, statuses: ExtensionImport.preview(checked, against: data, now: now), lastImport: last,
                                    conflicts: conflicts, conflicted: conflicted)
                }
                guard !checked.assignments.isEmpty else { throw StoreError("There is nothing to import.") }
                let batch = try Inbox.queue(encoded, in: inbox, now: now)
                return Response(ok: true, queued: checked.assignments.count, lastImport: last, batch: batch)
            case "status":
                let asked = (request.batches ?? []).prefix(200)
                return Response(ok: true, lastImport: last,
                                receipts: Dictionary(asked.map { ($0, Inbox.receipt(for: $0, in: inbox)) }, uniquingKeysWith: { a, _ in a }))
            default:
                throw StoreError("Unknown request.")
            }
        } catch {
            return Response(ok: false, error: error.localizedDescription)
        }
    }

    /// Exchanging values. The database is only read; what arrives is queued for the app like an import.
    private static func sync(_ request: Request, data: AppData, database: URL, inbox: URL, now: Date) throws -> Response {
        guard let number = request.protocolNumber, (1...SharedSync.protocolVersion).contains(number) else {
            return Response(ok: false, error: "Update Nexus Desk or Nexus Extension so their sync versions match.", code: "version")
        }
        guard let account = request.account, account.isValid, let replica = request.replica, SharedSync.isReplica(replica) else {
            throw StoreError("The request could not be understood.")
        }
        // Events and schedules are exchanged only when this request asks for them (protocol 2); a version 1 request
        // is never sent them, and anything it sends of that kind is refused rather than half taken.
        let calendar = number >= 2 && request.calendar == true
        let incoming = (request.values ?? []).filter { SharedSync.isValid($0, host: account.host, now: now) && (calendar || CalendarSync.kind(of: $0.key) == nil) }
        guard incoming.count == (request.values ?? []).count else {
            throw StoreError("Some changes could not be read. Check that the date and time on this computer are right.")
        }
        let linked = data.syncLink?.account
        if let linked, linked != account {
            return Response(ok: false, error: "Nexus Desk is linked to a different Schoology account.", code: "other-account")
        }
        var saved = data.sharedValues.filter { $0.account == account.scope && (calendar || CalendarSync.kind(of: $0.key) == nil) }.map(\.wire)
        if request.preview == true {
            if linked == nil {
                let replica = Store.replicaName(beside: database)
                saved = SharedSync.enrolment(data, account: account.scope, replica: replica) + (calendar ? CalendarSync.enrolment(data, replica: replica) : [])
            }
        } else {
            guard linked != nil || request.link == true else {
                return Response(ok: false, error: "Nexus Desk isn't linked to this account. Set up sync again.", code: "not-linked")
            }
            // Only what the app doesn't have yet is queued, so a quiet round writes nothing.
            let known = Dictionary(saved.map { ($0.slot, $0.at) }, uniquingKeysWith: { a, _ in a })
            let news = incoming.filter { value in known[value.slot].map { value.at > $0 } ?? true }
            if linked == nil || !news.isEmpty {
                try SyncQueue.queue(SyncBatch(account: account, replica: replica, link: request.link == true, values: news), in: inbox)
            }
        }
        saved.sort { $0.slot < $1.slot }
        if let after = request.after { saved.removeAll { $0.slot <= after } }
        var response = Response(ok: true, linked: linked != nil, values: Array(saved.prefix(pageSize)))
        if saved.count > pageSize { response.next = saved[pageSize - 1].slot }
        if request.preview == true { response.unmatched = SharedSync.unmatched(data) }
        return response
    }

    /// Serves messages until the input ends. A broken frame ends the session with an explanation.
    public static func serve(source: NativeMessaging.Source, write: (Data) throws -> Void,
                             handler: (Data) -> Response = { handle($0) }) {
        func send(_ response: Response) throws {
            var reply = try JSONEncoder().encode(response)
            if reply.count > NativeMessaging.maxReplyBytes {
                reply = try JSONEncoder().encode(Response(ok: false, error: "The reply was too large. Send fewer assignments."))
            }
            try write(NativeMessaging.frame(reply))
        }
        do {
            while let message = try NativeMessaging.read(from: source, limit: ExtensionImport.maxBytes) {
                try send(handler(message))
            }
        } catch NativeMessaging.FramingError.tooLarge {
            // The rest of the stream can't be trusted after refusing a body.
            try? send(Response(ok: false, error: "The message was too large."))
        } catch is NativeMessaging.FramingError {
            try? send(Response(ok: false, error: "The message was cut off."))
        } catch {
            // Reading or writing failed, so there is nobody left to tell.
        }
    }

    public static func run(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        signal(SIGPIPE, SIG_IGN)
        serve(source: { try input.read(upToCount: $0) ?? Data() }, write: { try output.write(contentsOf: $0) })
    }

    /// Chrome passes the calling extension's origin as the first argument.
    public static func isAllowedCaller(_ arguments: [String]) -> Bool {
        guard let origin = arguments.dropFirst().first(where: { $0.hasPrefix("chrome-extension://") }) else {
            return false          // Chrome always names the caller; a start without one is refused
        }
        return origin == "chrome-extension://\(extensionID)/"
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
