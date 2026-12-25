import Foundation

/// One assignment as reported by one source.
public struct ImportedAssignment: Equatable, Sendable {
    public var source: SyncSource
    public var schoologyID: String?
    public var icalUID: String?
    public var url: String?
    public var title: String
    public var courseName: String?
    public var details: String?
    public var due: DueValue?
    public var resources: [ResourceLink]
    /// Written school-local time, whether `due` is a real instant, and the text Schoology displayed.
    public var wall: String?
    public var exact = false
    public var dueText: String?
    /// Schoology showed it in its overdue list.
    public var outstanding = false
    /// Nil when the source doesn't say; false when `details` is only a preview.
    public var detailsComplete: Bool?
    public var school: SchoologyInfo?
    /// Fields a whole, successfully read page showed to be empty, so an old value may be removed.
    /// Absent from this set means "not retrieved", never "empty".
    public var absent: Set<AssignmentField> = []

    public init(source: SyncSource, title: String, schoologyID: String? = nil, icalUID: String? = nil, url: String? = nil,
                courseName: String? = nil, details: String? = nil, due: DueValue? = nil, resources: [ResourceLink] = []) {
        self.source = source
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.url = TextNormalize.webURL(url)
        self.schoologyID = schoologyID?.nonEmpty ?? TextNormalize.schoologyID(in: url)
        self.icalUID = icalUID?.nonEmpty
        self.courseName = courseName?.nonEmpty
        self.details = details?.nonEmpty
        self.due = due
        self.resources = resources.filter { TextNormalize.webURL($0.url) != nil }
    }
}

extension String {
    /// Trimmed string, or nil when blank.
    var nonEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

public enum ImportOutcome: Equatable {
    case added(UUID), updated(UUID), unchanged(UUID), deletedByUser(UUID)
    public var assignmentID: UUID {
        switch self { case .added(let i), .updated(let i), .unchanged(let i), .deletedByUser(let i): return i }
    }
}

/// Turns reports from several sources into one canonical record per assignment.
/// Use one instance per import batch.
public struct Reconciler {
    public var calendar: Calendar
    public var now: Date
    /// Records already matched in this batch.
    private var claimed = Set<UUID>()
    /// How many reports in this batch share a title and day; more than one can't be told apart.
    private var expected: [String: Int] = [:]
    /// Titles that looked like more than one existing record, so nothing was merged.
    public private(set) var ambiguous: [String] = []

    public init(now: Date = Date(), calendar: Calendar = .current) {
        self.now = now
        self.calendar = calendar
    }

    // MARK: Matching

    private func identifiersClash(_ a: Assignment, _ item: ImportedAssignment) -> Bool {
        if let x = a.schoologyID, let y = item.schoologyID, x != y { return true }
        if let x = a.icalUID, let y = item.icalUID, x != y { return true }
        return otherKind(a, item) || otherSchool(a, item)
    }

    /// A discussion and an assignment can carry the same number.
    private func otherKind(_ a: Assignment, _ item: ImportedAssignment) -> Bool {
        guard let mine = TextNormalize.schoologySpace(url: a.url, kind: a.school?.kind),
              let theirs = TextNormalize.schoologySpace(url: item.url, kind: item.school?.kind) else { return false }
        return mine != theirs
    }

    /// Ids are only unique within one school's Schoology.
    private func otherSchool(_ a: Assignment, _ item: ImportedAssignment) -> Bool {
        if let x = a.school?.host, let y = item.school?.host, x != y { return true }
        return false
    }

    private func dayKey(_ item: ImportedAssignment, _ data: AppData) -> String {
        let day = item.due.map { SchoolTime.day($0, zone: SchoolTime.zone(data.preferences), calendar: calendar) }
        return "\(item.source.rawValue)|\(TextNormalize.key(item.title))|\(day?.month ?? 0)-\(day?.day ?? 0)"
    }

    /// Call with every report of a batch before applying them.
    public mutating func expect(_ items: [ImportedAssignment], in data: AppData) {
        for item in items { expected[dayKey(item, data), default: 0] += 1 }
    }

    /// The same source repeating, word for word, something it reported without any identifier.
    private func isExactRepeat(_ a: Assignment, _ item: ImportedAssignment, zone: TimeZone?) -> Bool {
        guard item.schoologyID == nil, item.icalUID == nil, let state = a.source(item.source),
              state.title == item.title, state.courseName == item.courseName else { return false }
        switch (state.due, item.due) {
        case (nil, nil): return true
        case let (old?, new?): return SchoolTime.agree(old, new, zone: zone, calendar: calendar)
        default: return false
        }
    }

    /// Title alone is never enough. Reports are joined only when the date agrees and either the course
    /// is the same, or (course unknown on one side) the exact time of day is the same.
    private func fallbackMatches(_ a: Assignment, _ item: ImportedAssignment, zone: TimeZone?) -> Bool {
        let title = TextNormalize.key(item.title)
        let titles = [a.title] + a.sources.values.compactMap(\.title)
        guard !title.isEmpty, titles.contains(where: { TextNormalize.key($0) == title }) else { return false }
        let existingCourse = TextNormalize.key(a.courseName)
        let newCourse = TextNormalize.key(item.courseName ?? "")
        let bothCourses = !existingCourse.isEmpty && !newCourse.isEmpty
        if bothCourses && existingCourse != newCourse { return false }
        guard let due = item.due else { return false }
        let dues = (a.dueDate.map { [DueValue(date: $0, hasTime: a.hasTime)] } ?? []) + a.sources.values.compactMap(\.due)
        return dues.contains { old in
            SchoolTime.agree(old, due, zone: zone, calendar: calendar) && (bothCourses || (old.hasTime && due.hasTime))
        }
    }

    public mutating func match(_ item: ImportedAssignment, in data: AppData) -> Int? {
        let found = find(item, in: data)
        if let found { claimed.insert(data.assignments[found].id) }
        return found
    }

    private mutating func find(_ item: ImportedAssignment, in data: AppData) -> Int? {
        let list = data.assignments
        if let id = item.schoologyID, let i = list.firstIndex(where: { $0.schoologyID == id && !otherKind($0, item) && !otherSchool($0, item) }) { return i }
        if let uid = item.icalUID, let i = list.firstIndex(where: { $0.icalUID == uid }) { return i }
        if let url = TextNormalize.canonicalURL(item.url),
           let i = list.firstIndex(where: { a in
               !identifiersClash(a, item) &&
               ([a.url] + a.sources.values.map(\.url)).contains { TextNormalize.canonicalURL($0) == url }
           }) { return i }
        let zone = SchoolTime.zone(data.preferences)
        let free = list.indices.filter { !claimed.contains(list[$0].id) && !identifiersClash(list[$0], item) }
        // Identical twins are interchangeable, so a repeat import takes them in turn instead of adding a third.
        if let repeated = free.first(where: { isExactRepeat(list[$0], item, zone: zone) }) { return repeated }
        let candidates = free.filter { fallbackMatches(list[$0], item, zone: zone) }
        if candidates.count == 1 && expected[dayKey(item, data), default: 1] == 1 { return candidates[0] }
        if !candidates.isEmpty { ambiguous.append(item.title) }
        return nil
    }

    // MARK: Applying

    @discardableResult
    public mutating func apply(_ item: ImportedAssignment, to data: inout AppData) -> ImportOutcome {
        if let index = match(item, in: data) {
            var a = data.assignments[index]
            let before = comparable(a)
            if a.sources.isEmpty && a.origin == .manual { lockHandEntered(&a) }
            let previous = a
            merge(item, into: &a, data: &data)
            classify(&a)
            completeIfHandedIn(&a, was: previous.school?.submission, data: data)
            a.lastSyncedAt = now
            let changed = comparable(a) != before
            if significant(a, comparedWith: previous) { a.updatedBySyncAt = now }
            data.assignments[index] = a
            if a.deletedAt != nil { return .deletedByUser(a.id) }
            return changed ? .updated(a.id) : .unchanged(a.id)
        }
        var a = Assignment(title: item.title)
        a.origin = item.source == .ical ? .ical : .browserExtension
        a.createdAt = now
        a.modifiedAt = now
        absorbFeedEvent(for: item, into: &a, data: &data)
        merge(item, into: &a, data: &data)
        classify(&a)
        completeIfHandedIn(&a, was: nil, data: data)
        a.lastSyncedAt = now
        claimed.insert(a.id)
        data.assignments.append(a)
        return .added(a.id)
    }

    private func comparable(_ a: Assignment) -> Assignment {
        var copy = a
        copy.lastSyncedAt = nil
        copy.updatedBySyncAt = nil
        copy.school?.checkedAt = nil
        copy.school?.gradeAt = nil
        copy.modifiedAt = .distantPast
        for key in copy.sources.keys {
            copy.sources[key]?.lastVerified = .distantPast
            copy.sources[key]?.firstSeen = .distantPast
        }
        return copy
    }

    /// Changes worth pointing out, as opposed to bookkeeping.
    private func significant(_ a: Assignment, comparedWith old: Assignment) -> Bool {
        // The first time the course pages are read, everything would otherwise count as news.
        if old.school == nil { return a.dueDate != old.dueDate || a.title != old.title }
        return a.title != old.title || a.dueDate != old.dueDate || a.school?.score != old.school?.score
            || a.school?.submission != old.school?.submission || (!old.hasPreviewOnly && a.details != old.details)
            || a.resources != old.resources
    }

    /// Only the moment Schoology first shows a hand-in counts, so reopening the work sticks.
    private func completeIfHandedIn(_ a: inout Assignment, was: SubmissionStatus?, data: AppData) {
        guard data.preferences.completeWhenSubmitted == true, a.completedAt == nil, a.keptOpen != true,
              a.school?.submission?.handedIn == true, was?.handedIn != true else { return }
        a.completedAt = now
        a.completionOrigin = .imported
        a.archivedAt = nil
    }

    private func lockHandEntered(_ a: inout Assignment) {
        a.lockedFields.insert(.title)
        if a.dueDate != nil { a.lockedFields.insert(.dueDate) }
        if !a.details.isEmpty { a.lockedFields.insert(.details) }
        if a.url != nil { a.lockedFields.insert(.url) }
        if !a.courseName.isEmpty { a.lockedFields.insert(.courseName) }
    }

    /// The extension can reveal that something mirrored as a plain feed event is an assignment.
    private func absorbFeedEvent(for item: ImportedAssignment, into a: inout Assignment, data: inout AppData) {
        guard item.source == .browserExtension else { return }
        let matches = data.events.indices.filter { i in
            let e = data.events[i]
            guard e.source == .ical, e.deletedAt == nil, e.externalKey != nil else { return false }
            if let id = item.schoologyID, TextNormalize.schoologyID(in: e.url) == id {
                let spaces = (TextNormalize.schoologySpace(url: e.url), TextNormalize.schoologySpace(url: item.url, kind: item.school?.kind))
                return spaces.0 == nil || spaces.1 == nil || spaces.0 == spaces.1
            }
            // Without an identifier, only an identical title at the identical time is safe to join.
            guard let due = item.due, due.hasTime, !e.allDay else { return false }
            return TextNormalize.key(e.title) == TextNormalize.key(item.title) && abs(e.start.timeIntervalSince(due.date)) < 60
        }
        guard matches.count == 1 else { return }
        let event = data.events.remove(at: matches[0])
        a.icalUID = event.externalKey
        var state = SourceState(firstSeen: event.createdAt)
        state.title = event.title
        state.details = event.notes.nonEmpty
        state.url = event.url
        state.due = DueValue(date: event.allDay ? event.wall.map { DueDate.dateOnly($0.start.day) } ?? SchoolTime.dayAnchor(event.start, calendar: calendar) : event.start,
                             hasTime: !event.allDay)
        state.exact = !event.allDay
        a.sources[SyncSource.ical.rawValue] = state
    }

    private func merge(_ item: ImportedAssignment, into a: inout Assignment, data: inout AppData) {
        if a.schoologyID == nil { a.schoologyID = item.schoologyID }
        if a.icalUID == nil { a.icalUID = item.icalUID }
        if item.source == .ical { a.missingFromFeed = false }

        let key = item.source.rawValue, dueBefore = a.dueDate
        let previous = a.sources[key]
        var state = previous ?? SourceState(firstSeen: now)
        state.lastVerified = now
        // A missing value never erases something this source reported before.
        state.title = item.title.nonEmpty ?? state.title
        state.courseName = item.courseName ?? state.courseName
        // A preview from a list never replaces the whole description.
        if let details = item.details, item.detailsComplete != false || state.detailsComplete != true {
            state.details = details
            state.detailsComplete = item.detailsComplete ?? state.detailsComplete
        }
        state.url = item.url ?? state.url
        if !item.resources.isEmpty { state.resources = item.resources }
        if var due = item.due {
            var exact = item.exact
            var wall = item.wall
            if let old = state.due {
                // Written local times are compared as written, so a time-zone setting can't look like a new deadline.
                let zone = SchoolTime.zone(data.preferences)
                // With no zone and nothing written to compare, a printed time close to the known instant is the same one.
                let unplaceable = zone == nil && old.hasTime && !due.hasTime && wall?.contains("T") == true
                    && abs(old.date.timeIntervalSince(due.date)) <= 36 * 3600
                let same = (state.wall != nil && wall != nil) ? state.wall == wall
                    : unplaceable || SchoolTime.agree(old, due, zone: zone, calendar: calendar)
                if !same { state.dueChangedAt = now }
                else if old.hasTime && !due.hasTime { due = old; exact = state.exact ?? false; wall = wall ?? state.wall }
                else { wall = wall ?? state.wall }
            }
            state.due = due
            state.exact = exact
            state.wall = wall
        }
        state.dueText = item.dueText ?? state.dueText
        // Schoology's Overdue box shows only the latest, and not every reading sees it: not being in it now is no sign that the work was handed in.
        // Only a deadline that moved to a later day makes it out of date, the same as in the extension (`mergeItem`).
        if item.source == .browserExtension {
            let movedLater = dueBefore.flatMap { old in item.due.map { calendar.startOfDay(for: $0.date) > calendar.startOfDay(for: old) } } == true
            state.outstanding = item.outstanding || previous?.outstanding == true && !movedLater ? true : nil
        }
        a.sources[key] = state
        applyAbsence(item, to: &a, key: key)
        if let school = item.school {
            var merged = a.school ?? SchoologyInfo()
            merged.merge(school)
            a.school = merged
        }

        // Richer extension data wins over the feed for text and links.
        let ordered = [SyncSource.browserExtension, .ical].compactMap { a.sources[$0.rawValue] }
        func resolved(_ path: KeyPath<SourceState, String?>) -> String? { ordered.lazy.compactMap { $0[keyPath: path] }.first }

        applyText(.title, resolved(\.title), \.title, \.title, &a, previous, state, item.source)
        applyText(.courseName, resolved(\.courseName), \.courseName, \.courseName, &a, previous, state, item.source)
        // Until the assignment's page has been read, the feed's longer text beats a list preview of it.
        var details = resolved(\.details)
        if let page = a.sources[SyncSource.browserExtension.rawValue], page.detailsComplete != true,
           let preview = page.details, let feed = a.sources[SyncSource.ical.rawValue]?.details, feed.count > preview.count {
            details = feed
        }
        // A page read in full and found empty outranks the feed's older copy of the text.
        if let page = a.sources[SyncSource.browserExtension.rawValue], page.details == nil, page.absentAt?[AssignmentField.details.rawValue] != nil {
            details = nil
        }
        applyText(.details, details, \.details, \.details, &a, previous, state, item.source)

        if let url = resolved(\.url), !a.lockedFields.contains(.url) { a.url = url }
        if let resources = ordered.map(\.resources).first(where: { !$0.isEmpty }), !a.lockedFields.contains(.resources) {
            a.resources = resources
        }
        resolveDue(&a, previous: previous, state: state, source: item.source, data: data)
        if !a.courseName.isEmpty && !a.lockedFields.contains(.courseName) {
            a.courseID = CourseDirectory.findOrCreate(a.courseName, in: &data, now: now)
        }
    }

    /// A whole page that shows no description, or no attachments, removes what an earlier read had. The feed's
    /// copy goes too when it is the same stale text. Anything you wrote or edited yourself stays.
    private func applyAbsence(_ item: ImportedAssignment, to a: inout Assignment, key: String) {
        guard item.source == .browserExtension, !item.absent.isEmpty, var state = a.sources[key] else { return }
        var proof = state.absentAt ?? [:]
        if item.absent.contains(.details) {
            if !a.lockedFields.contains(.details) {
                if var feed = a.sources[SyncSource.ical.rawValue], feed.details == a.details { feed.details = nil; a.sources[SyncSource.ical.rawValue] = feed }
                a.details = ""
            }
            state.details = nil
            state.detailsComplete = true
            proof[AssignmentField.details.rawValue] = now
        }
        if item.absent.contains(.resources) {
            state.resources = []
            if !a.lockedFields.contains(.resources) { a.resources = [] }
            proof[AssignmentField.resources.rawValue] = now
        }
        state.absentAt = proof
        a.sources[key] = state
    }

    /// How long before it was first recorded a deadline must have passed to count as history.
    public static let historyDays = 14

    /// Decides whether imported work is history or something still to do. It runs for new and existing
    /// records alike. It never marks anything completed: age says nothing about whether it was done.
    private func classify(_ a: inout Assignment) {
        guard a.completedAt == nil else { return }
        if a.isReportedMissing, a.keptOpen != false { a.archivedAt = nil; return }
        guard let due = a.dueDate else { return }
        // A deadline that moves back into view makes historical work current again.
        if due >= calendar.date(byAdding: .day, value: -1, to: now)! { a.archivedAt = nil; return }
        // Schoology calling it overdue beats our guess, but not a person's own decision.
        if (a.source(.browserExtension)?.outstanding == true || a.school?.submission == .missing) && a.keptOpen != false { a.archivedAt = nil; return }
        guard a.archivedAt == nil, a.keptOpen != true, a.priorityDay == nil else { return }
        // Measured from when the record was made, so work you were already tracking stays overdue.
        let cutoff = calendar.date(byAdding: .day, value: -Self.historyDays, to: calendar.startOfDay(for: a.createdAt))!
        if due < cutoff { a.archivedAt = now }
    }

    private func applyText(_ field: AssignmentField, _ value: String?, _ target: WritableKeyPath<Assignment, String>,
                           _ reported: KeyPath<SourceState, String?>, _ a: inout Assignment,
                           _ previous: SourceState?, _ state: SourceState, _ source: SyncSource) {
        guard let value else { return }
        if !a.lockedFields.contains(field) {
            a[keyPath: target] = value
        } else if let new = state[keyPath: reported], new != previous?[keyPath: reported], new != a[keyPath: target],
                  field != .courseName {
            raise(field, ["you": a[keyPath: target], source.label: new], on: &a)
        }
    }

    private func resolveDue(_ a: inout Assignment, previous: SourceState?, state: SourceState, source: SyncSource, data: AppData) {
        let zone = SchoolTime.zone(data.preferences)
        func agree(_ x: DueValue, _ y: DueValue) -> Bool { SchoolTime.agree(x, y, zone: zone, calendar: calendar) }
        var reports = [SyncSource.browserExtension, .ical].compactMap { s in
            a.sources[s.rawValue].flatMap { st in st.due.map { (source: s, due: $0, state: st) } }
        }
        guard !reports.isEmpty else { return }
        // A time still waiting for the school zone yields to a real one, unless they are clearly different days.
        let precise = reports.filter { !SchoolTime.isAwaitingZone($0.state) }
        if !precise.isEmpty {
            reports = reports.filter { report in
                !SchoolTime.isAwaitingZone(report.state)
                    || precise.allSatisfy { abs($0.due.date.timeIntervalSince(report.due.date)) > 36 * 3600 }
            }
        }
        let current = a.dueDate.map { DueValue(date: $0, hasTime: a.hasTime) }

        if a.lockedFields.contains(.dueDate) {
            if let new = state.due, previous?.due.map({ !agree($0, new) }) ?? true,
               current.map({ !agree($0, new) }) ?? true {
                raise(.dueDate, ["you": current.map(describe) ?? "No due date", source.label: describe(new)], on: &a)
            }
            return
        }

        let first = reports[0].due
        if reports.allSatisfy({ agree($0.due, first) }) {
            let best = reports.first { $0.due.hasTime }?.due ?? first
            a.dueDate = best.date
            a.hasTime = best.hasTime
            a.conflicts.removeAll { $0.field == .dueDate }
            a.dismissedConflicts[AssignmentField.dueDate.rawValue] = nil
            return
        }

        // Sources disagree. The most recent real change wins; otherwise keep what we have.
        var values: [String: String] = [:]
        for r in reports { values[r.source.label] = describe(r.due) }
        let changed = reports.filter { $0.state.dueChangedAt != nil }
            .max { $0.state.dueChangedAt! < $1.state.dueChangedAt! }
        var needsReview = true
        if let winner = changed {
            a.dueDate = winner.due.date
            a.hasTime = winner.due.hasTime
            // Unresolved only if someone who disagrees has been checked since the change.
            needsReview = reports.contains {
                !agree($0.due, winner.due) && $0.state.lastVerified >= winner.state.dueChangedAt!
            }
        } else if current == nil {
            a.dueDate = first.date
            a.hasTime = first.hasTime
        }
        if needsReview { raise(.dueDate, values, on: &a) }
        else { a.conflicts.removeAll { $0.field == .dueDate } }
    }

    private func raise(_ field: AssignmentField, _ values: [String: String], on a: inout Assignment) {
        if a.dismissedConflicts[field.rawValue] == values { return }
        if let i = a.conflicts.firstIndex(where: { $0.field == field }) {
            if a.conflicts[i].values != values { a.conflicts[i].values = values }
        } else {
            a.conflicts.append(FieldConflict(field: field, values: values, detectedAt: now))
        }
    }

    private func describe(_ due: DueValue) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateStyle = .medium
        f.timeStyle = due.hasTime ? .short : .none
        if !due.hasTime && SchoolTime.isDayAnchor(due.date) { f.timeZone = TimeZone(identifier: "UTC") }
        return f.string(from: due.date)
    }
}
