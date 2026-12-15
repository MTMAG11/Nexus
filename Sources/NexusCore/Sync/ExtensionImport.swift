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
        public var kind: String?
        /// The Schoology section it was found in.
        public var courseId: String?
        public var host: String?
        public var folder: [String]?
        public var category: String?
        public var period: String?
        public var grade: String?
        /// "missing", "submitted" or "late"; anything else is ignored.
        public var submission: String?
        public var descriptionComplete: Bool?
        /// ISO 8601: when the assignment's own page was read.
        public var checkedAt: String?
    }
    public struct CourseInfo: Codable {
        public var id: String
        public var name: String
        public var section: String?
        public var complete: Bool?
        public var scannedAt: String?
        public var warnings: [String]?
    }
    public static let formatName = "nexusdesk-import"
    public static let formatVersion = 1
    public var format: String
    public var formatVersion: Int
    public var parserVersion: String?
    /// False when the scan is known to be missing pages or fields.
    public var complete: Bool?
    public var warnings: [String]?
    public var courses: [CourseInfo]?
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

    private static func host(_ text: String?) -> String? {
        guard let text = text?.lowercased(), text == "schoology.com" || text.hasSuffix(".schoology.com"), text.count <= 200 else { return nil }
        return text
    }

    private static func date(_ text: String?) -> Date? { text.flatMap { ISO8601DateFormatter().date(from: $0) } }

    private static func school(_ item: ImportPayload.Item) -> SchoologyInfo? {
        var info = SchoologyInfo()
        info.kind = item.kind.flatMap { ["assignment", "assessment", "discussion"].contains($0) ? $0 : nil }
        info.host = host(item.host) ?? host(TextNormalize.schoologyURL(item.url).flatMap { URL(string: $0)?.host })
        info.courseID = validID(item.courseId)
        info.folder = item.folder.map { $0.prefix(10).map { String($0.prefix(200)) } }
        info.category = clip(item.category?.nonEmpty, 120)
        info.period = clip(item.period?.nonEmpty, 120)
        info.grade = clip(item.grade?.nonEmpty, 60)
        info.submission = item.submission.flatMap(SubmissionStatus.init(rawValue:))
        info.checkedAt = date(item.checkedAt)
        // A bare host says nothing about the work itself.
        var bare = SchoologyInfo()
        bare.host = info.host
        return info == bare ? nil : info
    }

    /// Schoology's headings carry a hidden "0 lesson plans" button that older versions read as text.
    static func cleanTitle(_ title: String) -> String {
        title.replacingOccurrences(of: #"\s*\d+\s*lesson plans?\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Finds or makes the course for each section that was scanned, and returns the name to use for it.
    /// Sections are joined only by their id or by the same name and section, so two sections of one
    /// subject stay apart.
    static func resolveCourses(_ payload: ImportPayload, in data: inout AppData, now: Date) -> [String: String] {
        var names: [String: String] = [:]
        for info in (payload.courses ?? []).prefix(100) {
            guard let id = validID(info.id), let name = clip(info.name.nonEmpty, 150) else { continue }
            let section = clip(info.section?.nonEmpty, 100)
            let full = section.map { "\(name) : \($0)" } ?? name
            func matches(_ course: Course, _ text: String) -> Bool {
                ([course.name] + course.aliases).contains { TextNormalize.key($0) == TextNormalize.key(text) }
            }
            var index = data.courses.firstIndex { $0.schoologyIDs?.contains(id) == true }
                ?? data.courses.firstIndex { matches($0, full) }
                ?? data.courses.firstIndex { $0.schoologyIDs == nil && matches($0, name) }
            if index == nil {
                var course = Course(name: data.courses.contains { matches($0, name) } ? full : name, colorHex: Palette.color(for: name))
                course.createdAt = now
                data.courses.append(course)
                index = data.courses.count - 1
            }
            var course = data.courses[index!]
            course.schoologyIDs = Array(Set((course.schoologyIDs ?? []) + [id])).sorted()
            if !matches(course, full) { course.aliases.append(full) }
            if let scanned = date(info.scannedAt) {
                course.lastScannedAt = scanned
                course.scanComplete = info.complete ?? true
                let warnings = (info.warnings ?? []).prefix(5).map { String($0.prefix(200)) }
                course.scanWarnings = warnings.isEmpty ? nil : warnings
            }
            data.courses[index!] = course
            names[id] = course.name
        }
        return names
    }

    static func imported(_ item: ImportPayload.Item, zone: TimeZone?, courses: [String: String] = [:]) -> ImportedAssignment? {
        guard cleanTitle(item.title).nonEmpty != nil else { return nil }
        let due = SchoolTime.parse(item.due, zone: zone)
        var result = ImportedAssignment(
            source: .browserExtension,
            title: String(cleanTitle(item.title).prefix(500)),
            schoologyID: validID(item.schoologyId),
            // The assignment's own address must be on Schoology; attachments may point elsewhere.
            url: TextNormalize.schoologyURL(item.url),
            courseName: validID(item.courseId).flatMap { courses[$0] } ?? clip(item.courseName, 200),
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
        result.school = school(item)
        // Anything that doesn't say it is whole is treated as a preview once course pages are involved.
        result.detailsComplete = item.descriptionComplete == true ? true : (item.courseId == nil ? nil : false)
        return result
    }

    @discardableResult
    public static func apply(_ payload: ImportPayload, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .browserExtension, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var rejected = 0
        var conflicted = Set<UUID>()
        let zone = SchoolTime.zone(data.preferences)
        let courses = resolveCourses(payload, in: &data, now: now)
        let incoming = payload.assignments.map { imported($0, zone: zone, courses: courses) }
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
        let courses = resolveCourses(payload, in: &copy, now: now)
        let incoming = payload.assignments.map { imported($0, zone: zone, courses: courses) }
        reconciler.expect(incoming.compactMap { $0 }, in: copy)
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
