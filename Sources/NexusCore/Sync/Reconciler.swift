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
    /// Records already matched by the fallback rule in this batch.
    private var claimed = Set<UUID>()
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
        return false
    }

    private func sameDay(_ a: Date?, _ b: Date?) -> Bool {
        guard let a, let b else { return false }
        return calendar.isDate(a, inSameDayAs: b)
    }

    /// Title, course and date must all be compatible.
    private func fallbackMatches(_ a: Assignment, _ item: ImportedAssignment) -> Bool {
        let title = TextNormalize.key(item.title)
        let titles = [a.title] + a.sources.values.compactMap(\.title)
        guard !title.isEmpty, titles.contains(where: { TextNormalize.key($0) == title }) else { return false }
        let existingCourse = TextNormalize.key(a.courseName)
        let newCourse = TextNormalize.key(item.courseName ?? "")
        let bothCourses = !existingCourse.isEmpty && !newCourse.isEmpty
        if bothCourses && existingCourse != newCourse { return false }
        let dates = [a.dueDate] + a.sources.values.map { $0.due?.date }
        if let due = item.due?.date, dates.contains(where: { $0 != nil }) {
            return dates.contains { sameDay($0, due) }
        }
        return bothCourses
    }

    public mutating func match(_ item: ImportedAssignment, in data: AppData) -> Int? {
        let list = data.assignments
        if let id = item.schoologyID, let i = list.firstIndex(where: { $0.schoologyID == id }) { return i }
        if let uid = item.icalUID, let i = list.firstIndex(where: { $0.icalUID == uid }) { return i }
        if let url = TextNormalize.canonicalURL(item.url),
           let i = list.firstIndex(where: { a in
               !identifiersClash(a, item) &&
               ([a.url] + a.sources.values.map(\.url)).contains { TextNormalize.canonicalURL($0) == url }
           }) { return i }
        let candidates = list.indices.filter {
            !claimed.contains(list[$0].id) && !identifiersClash(list[$0], item) && fallbackMatches(list[$0], item)
        }
        if candidates.count == 1 {
            claimed.insert(list[candidates[0]].id)
            return candidates[0]
        }
        if candidates.count > 1 { ambiguous.append(item.title) }
        return nil
    }

    // MARK: Applying

    @discardableResult
    public mutating func apply(_ item: ImportedAssignment, to data: inout AppData) -> ImportOutcome {
        if let index = match(item, in: data) {
            var a = data.assignments[index]
            let before = comparable(a)
            if a.sources.isEmpty && a.origin == .manual { lockHandEntered(&a) }
            merge(item, into: &a, data: &data)
            a.lastSyncedAt = now
            let changed = comparable(a) != before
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
        a.lastSyncedAt = now
        claimed.insert(a.id)
        data.assignments.append(a)
        return .added(a.id)
    }

    private func comparable(_ a: Assignment) -> Assignment {
        var copy = a
        copy.lastSyncedAt = nil
        for key in copy.sources.keys {
            copy.sources[key]?.lastVerified = .distantPast
            copy.sources[key]?.firstSeen = .distantPast
        }
        return copy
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
            if let id = item.schoologyID, TextNormalize.schoologyID(in: e.url) == id { return true }
            return TextNormalize.key(e.title) == TextNormalize.key(item.title) && sameDay(e.start, item.due?.date)
        }
        guard matches.count == 1 else { return }
        let event = data.events.remove(at: matches[0])
        a.icalUID = event.externalKey
        var state = SourceState(firstSeen: event.createdAt)
        state.title = event.title
        state.details = event.notes.nonEmpty
        state.url = event.url
        state.due = DueValue(date: event.start, hasTime: !event.allDay)
        a.sources[SyncSource.ical.rawValue] = state
    }

    private func merge(_ item: ImportedAssignment, into a: inout Assignment, data: inout AppData) {
        if a.schoologyID == nil { a.schoologyID = item.schoologyID }
        if a.icalUID == nil { a.icalUID = item.icalUID }
        if item.source == .ical { a.missingFromFeed = false }

        let key = item.source.rawValue
        let previous = a.sources[key]
        var state = previous ?? SourceState(firstSeen: now)
        state.lastVerified = now
        // A missing value never erases something this source reported before.
        state.title = item.title.nonEmpty ?? state.title
        state.courseName = item.courseName ?? state.courseName
        state.details = item.details ?? state.details
        state.url = item.url ?? state.url
        if !item.resources.isEmpty { state.resources = item.resources }
        if var due = item.due {
            if let old = state.due {
                if !old.agrees(with: due, calendar: calendar) { state.dueChangedAt = now }
                else if old.hasTime && !due.hasTime { due = old }
            }
            state.due = due
        }
        a.sources[key] = state

        // Richer extension data wins over the feed for text and links.
        let ordered = [SyncSource.browserExtension, .ical].compactMap { a.sources[$0.rawValue] }
        func resolved(_ path: KeyPath<SourceState, String?>) -> String? { ordered.lazy.compactMap { $0[keyPath: path] }.first }

        applyText(.title, resolved(\.title), \.title, \.title, &a, previous, state, item.source)
        applyText(.courseName, resolved(\.courseName), \.courseName, \.courseName, &a, previous, state, item.source)
        applyText(.details, resolved(\.details), \.details, \.details, &a, previous, state, item.source)

        if let url = resolved(\.url), !a.lockedFields.contains(.url) { a.url = url }
        if let resources = ordered.map(\.resources).first(where: { !$0.isEmpty }), !a.lockedFields.contains(.resources) {
            a.resources = resources
        }
        resolveDue(&a, previous: previous, state: state, source: item.source)

        if !a.courseName.isEmpty && !a.lockedFields.contains(.courseName) {
            a.courseID = CourseDirectory.findOrCreate(a.courseName, in: &data, now: now)
        }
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

    private func resolveDue(_ a: inout Assignment, previous: SourceState?, state: SourceState, source: SyncSource) {
        let reports = [SyncSource.browserExtension, .ical].compactMap { s in
            a.sources[s.rawValue].flatMap { st in st.due.map { (source: s, due: $0, state: st) } }
        }
        guard !reports.isEmpty else { return }
        let current = a.dueDate.map { DueValue(date: $0, hasTime: a.hasTime) }

        if a.lockedFields.contains(.dueDate) {
            if let new = state.due, previous?.due.map({ !$0.agrees(with: new, calendar: calendar) }) ?? true,
               current.map({ !$0.agrees(with: new, calendar: calendar) }) ?? true {
                raise(.dueDate, ["you": current.map(describe) ?? "No due date", source.label: describe(new)], on: &a)
            }
            return
        }

        let first = reports[0].due
        if reports.allSatisfy({ $0.due.agrees(with: first, calendar: calendar) }) {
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
                !$0.due.agrees(with: winner.due, calendar: calendar) && $0.state.lastVerified >= winner.state.dueChangedAt!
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
        return f.string(from: due.date)
    }
}
