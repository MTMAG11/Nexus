import Foundation

/// The documented data format shared with the browser extension (see docs/import-format.md).
public struct ImportPayload: Codable {
    public struct Item: Codable {
        public var schoologyId: String?
        public var title: String
        public var courseName: String?
        /// "yyyy-MM-dd", school-local "yyyy-MM-ddTHH:mm", or absolute "yyyy-MM-ddTHH:mm:ssZ" (or ±hh:mm).
        public var due: String?
        /// For an absolute `due`: the same deadline as written in school-local time.
        public var dueLocal: String?
        /// The deadline exactly as Schoology displayed it.
        public var dueText: String?
        public var description: String?
        public var url: String?
        public var resources: [ResourceLink]?
        /// True when Schoology listed it under Overdue.
        public var overdue: Bool?
    }
    public static let formatName = "nexusdesk-import"
    public static let formatVersion = 1
    public var format: String
    public var formatVersion: Int
    public var parserVersion: String?
    /// False when the scan is known to be missing pages or fields.
    public var complete: Bool?
    public var warnings: [String]?
    public var assignments: [Item]
}

public enum ExtensionImport {
    public static let maxBytes = 5_000_000
    public static let maxItems = 2000

    public static func decode(_ data: Data) throws -> ImportPayload {
        guard data.count <= maxBytes else { throw StoreError("The import file is too large.") }
        try JSONGuard.checkDepth(data, limit: 8)
        struct Header: Decodable { var format: String; var formatVersion: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == ImportPayload.formatName else {
            throw StoreError("This is not a Nexus Desk import file.")
        }
        guard header.formatVersion == ImportPayload.formatVersion else {
            throw StoreError("The import uses format version \(header.formatVersion); update Nexus Desk or the extension.")
        }
        do {
            let payload = try JSONDecoder().decode(ImportPayload.self, from: data)
            guard payload.assignments.count <= maxItems else { throw StoreError("The import has too many items.") }
            return payload
        } catch let error as StoreError { throw error }
        catch { throw StoreError("The import data is incomplete or malformed. Nothing was changed.") }
    }

    public static func parseDue(_ text: String?, zone: TimeZone?) -> DueValue? {
        SchoolTime.parse(text, zone: zone)?.due
    }

    private static func clip(_ text: String?, _ length: Int) -> String? { text.map { String($0.prefix(length)) } }

    /// Schoology ids are plain numbers; anything else is ignored rather than trusted.
    static func validID(_ id: String?) -> String? {
        guard let id, (4...20).contains(id.count), id.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return id
    }

    static func imported(_ item: ImportPayload.Item, zone: TimeZone?) -> ImportedAssignment? {
        guard item.title.nonEmpty != nil else { return nil }
        let due = SchoolTime.parse(item.due, zone: zone)
        var result = ImportedAssignment(
            source: .browserExtension,
            title: String(item.title.prefix(500)),
            schoologyID: validID(item.schoologyId),
            // The assignment's own address must be on Schoology; attachments may point elsewhere.
            url: TextNormalize.schoologyURL(item.url),
            courseName: clip(item.courseName, 200),
            details: clip(item.description, 20_000),
            due: due?.due,
            resources: (item.resources ?? []).prefix(50).compactMap { link in
                TextNormalize.webURL(link.url).map { ResourceLink(title: String(link.title.prefix(200)), url: $0) }
            })
        result.exact = due?.exact ?? false
        result.wall = due?.wall
        // An exact time can also carry the written one, which lets changes be compared without a zone.
        if result.exact, let local = SchoolTime.parse(item.dueLocal, zone: nil) { result.wall = local.wall }
        result.dueText = clip(item.dueText, 200)
        result.outstanding = item.overdue == true
        return result
    }

    @discardableResult
    public static func apply(_ payload: ImportPayload, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .browserExtension, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var rejected = 0
        var conflicted = Set<UUID>()
        let zone = SchoolTime.zone(data.preferences)
        let incoming = payload.assignments.map { imported($0, zone: zone) }
        reconciler.expect(incoming.compactMap { $0 }, in: data)
        for entry in incoming {
            guard let assignment = entry else { rejected += 1; continue }
            let outcome = reconciler.apply(assignment, to: &data)
            switch outcome {
            case .added: run.added += 1
            case .updated: run.updated += 1
            case .unchanged, .deletedByUser: run.unchanged += 1
            }
            if data.assignments.first(where: { $0.id == outcome.assignmentID })?.conflicts.isEmpty == false {
                conflicted.insert(outcome.assignmentID)
            }
        }
        run.conflicts = conflicted.count
        var notes: [String] = []
        if rejected > 0 { notes.append("\(rejected) entries had no title and were skipped.") }
        if payload.complete == false { notes.append("The scan was incomplete.") }
        if zone == nil && incoming.contains(where: { $0?.wall?.contains("T") == true && $0?.exact == false }) {
            notes.append("Set your school’s time zone in Settings to get the times of some deadlines.")
        }
        notes += (payload.warnings ?? []).prefix(5).map { String($0.prefix(200)) }
        if !reconciler.ambiguous.isEmpty {
            notes.append("Possible duplicates were kept separate: \(reconciler.ambiguous.prefix(5).joined(separator: ", "))")
        }
        if payload.assignments.isEmpty {
            run.status = .failed
            notes.insert("The import contained no assignments.", at: 0)
        } else if rejected > 0 || payload.complete == false {
            run.status = .partial
        }
        run.message = notes.joined(separator: " ")
        SyncHistory.record(run, in: &data)
        return run
    }

    /// What an import would do, per item, without changing anything.
    public static func preview(_ payload: ImportPayload, against data: AppData, now: Date = Date(), calendar: Calendar = .current) -> [String] {
        var copy = data
        var reconciler = Reconciler(now: now, calendar: calendar)
        let zone = SchoolTime.zone(data.preferences)
        let incoming = payload.assignments.map { imported($0, zone: zone) }
        reconciler.expect(incoming.compactMap { $0 }, in: data)
        return incoming.map { entry in
            guard let assignment = entry else { return "invalid" }
            switch reconciler.apply(assignment, to: &copy) {
            case .added: return "new"
            case .updated: return "updated"
            case .unchanged: return "synced"
            case .deletedByUser: return "deleted"
            }
        }
    }
}
