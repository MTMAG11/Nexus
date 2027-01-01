import Foundation

/// The request/response side of the native messaging host.
public enum BridgeHost {
    public static let hostName = "com.nexusdesk.bridge"
    /// The extension as it is loaded from a folder or a beta package: derived from the public key in NexusExtension/manifest.json.
    public static let extensionID = "dnbacdgjknkfkiokddeebkfkaeeblbdd"
    /// The extension from the Chrome Web Store. The store gives it an id of its own with the first upload; until that id is known nobody has it.
    public static let storeExtensionID: String? = nil
    /// Everyone who may call, by exact name. Never a pattern.
    public static var callers: [String] { [extensionID, storeExtensionID].compactMap { $0 }.filter(isExtensionID) }
    static func isExtensionID(_ id: String) -> Bool { id.count == 32 && id.allSatisfy { ("a"..."p").contains($0) } }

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
        // asset: list | get | put
        var action: String?
        var asset: AssetStore.Part?
        var ids: [String]?
        // grades: put | clear
        var grades: JSONValue?
        enum CodingKeys: String, CodingKey {
            case type, payload, batches, account, replica, link, preview, calendar, values, after, action, asset, ids, grades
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
        /// Pictures held (asset list), or one part of one (asset get).
        public var assets: [String]?
        public var part: AssetStore.Part?
        /// On a phone, whose work Nexus has open (`host|user`), so the extension beside it can connect by itself.
        public var hub: String?
        /// Nexus was set up on this phone, so what is read has been explained and chosen. Said to an extension that cannot name an account yet; never whose.
        public var agreed: Bool?
        /// Inside the app itself there is one answer to "may grades be read", and it is the app's.
        public var hubGrades: Bool?
        /// Grades are covered on this device's screen. Only the extension inside Nexus goes by it.
        public var hidesGrades: Bool?
    }
    static let pageSize = 1500
    /// A page is also limited by size, with room left for the rest of the reply under `maxReplyBytes`: a few large values (presets,
    /// long nicknames) must never push a reply over the limit, where Chrome would refuse it and sync would stop for good.
    static let pageBytes = 700_000

    /// The values that go in one reply: as many as fit by count and by encoded size, never none (a single value is at most
    /// `SharedSync.valueBytes`). The rest follow on the next request, after the last slot sent.
    static func page(_ values: [WireValue], bytes limit: Int = pageBytes, count: Int = pageSize) -> [WireValue] {
        var out: [WireValue] = [], used = 0
        for v in values {
            let n = (try? JSONEncoder().encode(v).count) ?? 0
            if !out.isEmpty && (used + n > limit || out.count >= count) { break }
            out.append(v); used += n
        }
        return out
    }
    /// Chrome refuses a native messaging reply over 1 MB; replies are paged to stay below it.
    public static let maxReplyBytes = 1_000_000

    public static func handle(_ message: Data, database: URL = AppPaths.database, inbox: URL = AppPaths.inbox,
                              now: Date = Date()) -> Response {
        handle(message, beside: database, inbox: inbox, now: now) { FileManager.default.fileExists(atPath: database.path) ? try Store.snapshot(of: database) : AppData() }
    }
    /// The same for an app that has everything in memory already. Reading it from the disk again held the phone's screen for a tenth of a second each time.
    public static func handle(_ message: Data, holding data: AppData, beside database: URL, inbox: URL, now: Date = Date()) -> Response {
        handle(message, beside: database, inbox: inbox, now: now) { data }
    }
    /// The same from what somebody else has read: on a phone Safari's part of Nexus may not open the app's database (see `ExtensionShelf`).
    static func handle(_ message: Data, beside database: URL, inbox: URL, now: Date, reading: () throws -> AppData) -> Response {
        do {
            guard message.count <= ExtensionImport.maxBytes,
                  (try? JSONGuard.checkDepth(message, limit: 9)) != nil,
                  let request = try? JSONDecoder().decode(Request.self, from: message) else {
                throw StoreError("The request could not be understood.")
            }
            let data = try reading()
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
            case "asset":
                return asset(request, linked: data.syncLink?.account, inbox: inbox)
            case "grades":
                return grades(request, linked: data.syncLink?.account, inbox: inbox)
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

    /// A request that names an account must name the one Desk is linked to. Anything else is refused and nothing is changed: it
    /// is a stale tab, another account or an old exchange, never a reason to touch what is held.
    private static func refusal(_ request: Request, linked: SyncAccount?) -> Response? {
        guard let linked else { return Response(ok: false, error: "Link \(AppPaths.productName) to the extension first.", code: "not-linked") }
        guard let who = request.account, who.isValid, who == linked else {
            return Response(ok: false, error: "\(AppPaths.productName) is linked to a different Schoology account.", code: "other-account")
        }
        return nil
    }

    /// Grades the student chose to show here: one way in, only from the linked account, checked, and filed by the app.
    /// A withdrawal (clear) is allowed for the account the grades belong to even after Desk has been unlinked.
    private static func grades(_ request: Request, linked: SyncAccount?, inbox: URL) -> Response {
        switch request.action {
        case "put":
            if let no = refusal(request, linked: linked) { return no }
            guard let g = request.grades, let data = try? JSONEncoder().encode(g), let who = request.account, GradeShare.stage(data, account: who, inbox: inbox) else {
                return Response(ok: false, error: "The grades could not be accepted.", code: "refused")
            }
            return Response(ok: true)
        case "clear":
            guard let who = request.account, who.isValid else { return Response(ok: false, error: "The request could not be understood.", code: "refused") }
            if let linked, linked != who { return Response(ok: false, error: "\(AppPaths.productName) is linked to a different Schoology account.", code: "other-account") }
            GradeShare.stageClear(account: who, inbox: inbox)
            return Response(ok: true)
        default:
            return Response(ok: false, error: "Unknown request.")
        }
    }

    /// Pictures: which are held, one part of one, or a part being sent. Needs protocol 3 and is never part of an older exchange.
    private static func asset(_ request: Request, linked: SyncAccount?, inbox: URL) -> Response {
        guard (request.protocolNumber ?? 0) >= 3 else { return Response(ok: false, error: "Update \(AppPaths.productName) or Nexus Extension so their sync versions match.", code: "version") }
        if let no = refusal(request, linked: linked) { return no }
        switch request.action {
        case "list":
            return Response(ok: true, assets: AssetStore.held(inbox: inbox, for: linked?.scope))
        case "get":
            guard let p = request.asset, let part = AssetStore.part(p.id, p.part, staged: inbox, for: linked?.scope) else { return Response(ok: false, error: "No such picture.", code: "missing") }
            return Response(ok: true, part: part)
        case "put":
            guard let p = request.asset else { return Response(ok: false, error: "The request could not be understood.") }
            if AssetStore.usedBytes() >= AssetStore.budgetBytes { return Response(ok: false, error: "\(AppPaths.productName) has no room for more pictures.", code: "full") }
            return AssetStore.receive(p, inbox: inbox, owner: linked?.scope) ? Response(ok: true) : Response(ok: false, error: "That picture could not be accepted.", code: "refused")
        default:
            return Response(ok: false, error: "Unknown request.")
        }
    }

    /// Exchanging values. The database is only read; what arrives is queued for the app like an import.
    private static func sync(_ request: Request, data: AppData, database: URL, inbox: URL, now: Date) throws -> Response {
        guard let number = request.protocolNumber, (1...SharedSync.protocolVersion).contains(number) else {
            return Response(ok: false, error: "Update \(AppPaths.productName) or Nexus Extension so their sync versions match.", code: "version")
        }
        guard let account = request.account, account.isValid, let replica = request.replica, SharedSync.isReplica(replica) else {
            throw StoreError("The request could not be understood.")
        }
        // Events and schedules are exchanged only when this request asks for them (protocol 2); a version 1 request
        // is never sent them, and anything it sends of that kind is refused rather than half taken.
        let calendar = number >= 2 && request.calendar == true
        let look = number >= 3, tasks = number >= 4
        func isOurs(_ key: String) -> Bool { SharedSync.isBetweenDevices(key) && !(tasks && TaskSync.isTask(key)) && !(number >= 5 && KeepSync.isOurs(key)) }
        let incoming = (request.values ?? []).filter { SharedSync.isValid($0, host: account.host, now: now) && !isOurs($0.key) && (calendar || CalendarSync.kind(of: $0.key) == nil) && (look || LookSync.kind(of: $0.key) == nil) }
        guard incoming.count == (request.values ?? []).count else {
            throw StoreError("Some changes could not be read. Check that the date and time on this computer are right.")
        }
        let linked = data.syncLink?.account
        if let linked, linked != account {
            return Response(ok: false, error: "\(AppPaths.productName) is linked to a different Schoology account.", code: "other-account")
        }
        var saved = data.sharedValues.filter { $0.account == account.scope && !isOurs($0.key) && (calendar || CalendarSync.kind(of: $0.key) == nil) && (look || LookSync.kind(of: $0.key) == nil) }.map(\.wire)
        if request.preview == true {
            if linked == nil {
                let replica = Store.replicaName(beside: database)
                saved = SharedSync.enrolment(data, account: account.scope, replica: replica) + (calendar ? CalendarSync.enrolment(data, replica: replica) : []) + (look ? LookSync.enrolment(data, replica: replica) : []) + (tasks ? TaskSync.enrolment(data, replica: replica) : []) + (number >= 5 ? KeepSync.enrolment(data, replica: replica) : [])
            }
        } else {
            guard linked != nil || request.link == true else {
                return Response(ok: false, error: "\(AppPaths.productName) isn't linked to this account. Connect again from the extension.", code: "not-linked")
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
        let first = page(saved)
        var response = Response(ok: true, linked: linked != nil, values: first)
        if first.count < saved.count, let last = first.last { response.next = last.slot }
        if request.preview == true { response.unmatched = SharedSync.unmatched(data) }
        return response
    }
}

extension BridgeHost.Response {
    /// A refusal or failure, for the transport layer to send when it cannot hand the request to `handle`.
    public init(ok: Bool, error: String? = nil) { self.init(ok: ok, error: error, statuses: nil) }
}
