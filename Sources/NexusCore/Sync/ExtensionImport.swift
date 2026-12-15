import Foundation

/// The documented data format shared with the browser extension (see docs/import-format.md).
public struct ImportPayload: Codable {
    public struct Item: Codable {
        public var schoologyId: String?
        public var title: String
        public var courseName: String?
        /// "yyyy-MM-dd", local "yyyy-MM-ddTHH:mm", or absolute "yyyy-MM-ddTHH:mm:ssZ" (or ±hh:mm).
        public var due: String?
        public var description: String?
        public var url: String?
        public var resources: [ResourceLink]?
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

    public static func decode(_ data: Data) throws -> ImportPayload {
        guard data.count <= maxBytes else { throw StoreError("The import file is too large.") }
        struct Header: Decodable { var format: String; var formatVersion: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == ImportPayload.formatName else {
            throw StoreError("This is not a Nexus Desk import file.")
        }
        guard header.formatVersion == ImportPayload.formatVersion else {
            throw StoreError("The import uses format version \(header.formatVersion); update Nexus Desk or the extension.")
        }
        do {
            let payload = try JSONDecoder().decode(ImportPayload.self, from: data)
            guard payload.assignments.count <= 2000 else { throw StoreError("The import has too many items.") }
            return payload
        } catch let error as StoreError { throw error }
        catch { throw StoreError("The import data is incomplete or malformed. Nothing was changed.") }
    }

    public static func parseDue(_ text: String?, calendar: Calendar = .current) -> DueValue? {
        guard let text = text?.nonEmpty else { return nil }
        if text.count > 19, let exact = ISO8601DateFormatter().date(from: text) { return DueValue(date: exact, hasTime: true) }
        guard let regex = try? NSRegularExpression(pattern: #"^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::\d{2})?)?$"#),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func number(_ i: Int) -> Int? { Range(m.range(at: i), in: text).flatMap { Int(text[$0]) } }
        var parts = DateComponents(year: number(1), month: number(2), day: number(3))
        parts.hour = number(4)
        parts.minute = number(5)
        guard let month = parts.month, (1...12).contains(month), let day = parts.day, (1...31).contains(day),
              let date = calendar.date(from: parts), calendar.component(.day, from: date) == day else { return nil }
        return DueValue(date: date, hasTime: parts.hour != nil)
    }

    static func imported(_ item: ImportPayload.Item, calendar: Calendar) -> ImportedAssignment? {
        guard item.title.nonEmpty != nil else { return nil }
        return ImportedAssignment(
            source: .browserExtension,
            title: String(item.title.prefix(500)),
            schoologyID: item.schoologyId,
            url: item.url,
            courseName: item.courseName.map { String($0.prefix(200)) },
            details: item.description.map { String($0.prefix(20_000)) },
            due: parseDue(item.due, calendar: calendar),
            resources: Array((item.resources ?? []).prefix(50)))
    }

    @discardableResult
    public static func apply(_ payload: ImportPayload, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .browserExtension, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var rejected = 0
        var conflicted = Set<UUID>()
        for item in payload.assignments {
            guard let assignment = imported(item, calendar: calendar) else { rejected += 1; continue }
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
        return payload.assignments.map { item in
            guard let assignment = imported(item, calendar: calendar) else { return "invalid" }
            switch reconciler.apply(assignment, to: &copy) {
            case .added: return "new"
            case .updated: return "updated"
            case .unchanged: return "synced"
            case .deletedByUser: return "deleted"
            }
        }
    }
}
