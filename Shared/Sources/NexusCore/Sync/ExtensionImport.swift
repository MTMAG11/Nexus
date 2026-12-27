import Foundation

/// The documented data format shared with the browser extension (see docs/import-format.md at the repository root).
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
        /// Whether Schoology's grade report marks it Missing. Left out when no report was read.
        public var missing: Bool?
        /// Whether the grade report has it graded, excused or waiting for a grade. Left out when no report was read, and by older extensions.
        public var settled: Bool?
        public var descriptionComplete: Bool?
        /// Fields the whole page was read and found empty: "description", "resources". Honoured only together
        /// with `descriptionComplete`, since a listing or a half-read page says nothing about what is missing.
        public var absent: [String]?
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
        public init(id: String, name: String, section: String? = nil, complete: Bool? = nil, scannedAt: String? = nil, warnings: [String]? = nil) {
            self.id = id; self.name = name; self.section = section; self.complete = complete; self.scannedAt = scannedAt; self.warnings = warnings
        }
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
    /// Whose work this is. Sent over the direct connection by newer extensions, never written to export files.
    public var account: SyncAccount?
    /// The school's time zone as the extension works it out (a name such as America/Chicago). Used only while Desk has none chosen.
    public var schoolTimeZone: String?
    public init(format: String, formatVersion: Int, parserVersion: String? = nil, complete: Bool? = nil, warnings: [String]? = nil, courses: [CourseInfo]? = nil, assignments: [Item],
                account: SyncAccount? = nil, schoolTimeZone: String? = nil) {
        self.format = format; self.formatVersion = formatVersion; self.parserVersion = parserVersion; self.complete = complete; self.warnings = warnings
        self.courses = courses; self.assignments = assignments; self.account = account; self.schoolTimeZone = schoolTimeZone
    }
}

extension ImportPayload.Item { public init(title: String) { self.init(schoologyId: nil, title: title) } }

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
        info.reportedMissing = item.missing; info.reportedSettled = item.settled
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
                // A name alone doesn't tell two sections apart, so it only joins a course that has no ids of its own.
                // A name with a section label is specific enough to recognise the same section under a new id.
                ?? (section == nil ? nil : data.courses.firstIndex { matches($0, full) })
                ?? data.courses.firstIndex { ($0.schoologyIDs ?? []).isEmpty && (matches($0, full) || matches($0, name)) }
            if index == nil {
                // Two sections can share a name; each must still be told apart in lists, so the second takes its
                // section, and failing that its Schoology id.
                var title = data.courses.contains { matches($0, name) } ? full : name
                if data.courses.contains(where: { matches($0, title) }) { title = "\(name) (\(id))" }
                var course = Course(name: title, colorHex: Palette.color(for: title))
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
            resources: ResourceLink.tidy((item.resources ?? []).prefix(50).compactMap { link in
                TextNormalize.webURL(link.url).map { ResourceLink(title: String(link.title.prefix(400)), url: $0) }
            }))
        result.exact = due?.exact ?? false
        result.wall = due?.wall
        // An exact time can also carry the written one, which lets changes be compared without a zone.
        if result.exact, let local = SchoolTime.parse(item.dueLocal, zone: nil) { result.wall = local.wall }
        result.dueText = clip(item.dueText, 200)
        result.outstanding = item.overdue == true
        result.school = school(item)
        // Anything that doesn't say it is whole is treated as a preview once course pages are involved.
        result.detailsComplete = item.descriptionComplete == true ? true : (item.courseId == nil ? nil : false)
        if item.descriptionComplete == true {
            for name in item.absent ?? [] {
                // Contradicting evidence in the same record wins over the claim.
                if name == "description", result.details == nil { result.absent.insert(.details) }
                if name == "resources", result.resources.isEmpty { result.absent.insert(.resources) }
            }
        }
        return result
    }

    /// Removing is the one change an import can make that loses information, so an import that suddenly
    /// removes things from many assignments at once is not believed: it is more likely a page that changed
    /// shape than a teacher clearing dozens of assignments. Those claims are dropped, and what was kept is said.
    public static let massRemovalFloor = 12

    static func withoutSuspectRemovals(_ items: [ImportedAssignment?], data: AppData) -> (items: [ImportedAssignment?], dropped: Int) {
        func wouldErase(_ item: ImportedAssignment) -> Bool {
            guard !item.absent.isEmpty, let id = item.schoologyID,
                  let existing = data.assignments.first(where: {
                      $0.schoologyID == id && TextNormalize.schoologySpace(url: $0.url, kind: $0.school?.kind)
                          == TextNormalize.schoologySpace(url: item.url, kind: item.school?.kind)
                  }) else { return false }
            return (item.absent.contains(.details) && !existing.details.isEmpty) || (item.absent.contains(.resources) && !existing.resources.isEmpty)
        }
        let erasing = items.compactMap { $0 }.filter(wouldErase).count
        let readable = items.compactMap { $0 }.filter { $0.detailsComplete == true }.count
        guard erasing > massRemovalFloor, Double(erasing) > 0.3 * Double(max(readable, 1)) else { return (items, 0) }
        return (items.map { entry in entry.map { var copy = $0; copy.absent = []; return copy } }, erasing)
    }

    @discardableResult
    public static func apply(_ payload: ImportPayload, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .browserExtension, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var rejected = 0
        var conflicted = Set<UUID>()
        if let refusal = otherAccount(payload, data) {
            run.status = .failed
            run.message = refusal
            SyncHistory.record(run, in: &data)
            return run
        }
        if let name = payload.schoolTimeZone { SchoolTime.adopt(.init(id: name), in: &data, now: now, calendar: calendar) }
        let zone = SchoolTime.zone(data.preferences)
        let courses = resolveCourses(payload, in: &data, now: now)
        let screened = withoutSuspectRemovals(payload.assignments.map { imported($0, zone: zone, courses: courses) }, data: data)
        let incoming = screened.items.map { a -> ImportedAssignment? in var a = a; if a?.school?.grade != nil { a?.school?.gradeAt = now }; return a }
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
        if screened.dropped > 0 {
            notes.append("\(screened.dropped) assignments seemed to have their descriptions or attachments removed at once. Nothing was removed; sync again to confirm.")
            run.status = .partial
        }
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

    /// Once Desk is linked to an account, work that says it belongs to another is refused.
    public static func otherAccount(_ payload: ImportPayload, _ data: AppData) -> String? {
        guard let linked = data.syncLink?.account else { return nil }
        if let account = payload.account { return account == linked ? nil : accountRefusal }
        // An older extension names no account; a different school is still plainly not this one.
        return payload.assignments.contains { $0.host.map { $0.lowercased() != linked.host } ?? false } ? accountRefusal : nil
    }
    public static var accountRefusal: String { "\(AppPaths.productName) is linked to a different Schoology account, so nothing was imported." }

    /// What an import would do, per item, without changing anything.
    public static func preview(_ payload: ImportPayload, against data: AppData, now: Date = Date(), calendar: Calendar = .current) -> [String] {
        var copy = data
        var reconciler = Reconciler(now: now, calendar: calendar)
        let zone = SchoolTime.zone(data.preferences)
        let courses = resolveCourses(payload, in: &copy, now: now)
        let incoming = withoutSuspectRemovals(payload.assignments.map { imported($0, zone: zone, courses: courses) }, data: copy).items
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
