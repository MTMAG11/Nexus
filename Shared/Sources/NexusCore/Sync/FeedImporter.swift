import Foundation

public enum SyncHistory {
    static let limit = 200
    public static func record(_ run: SyncRun, in data: inout AppData) {
        data.syncRuns.append(run)
        if data.syncRuns.count > limit { data.syncRuns.removeFirst(data.syncRuns.count - limit) }
    }
    public static func lastSuccess(_ source: SyncSource, in data: AppData) -> Date? {
        data.syncRuns.last { $0.source == source && $0.status != .failed }?.date
    }
}

public enum FeedImporter {
    /// The Schoology item the description points to, only if it points to exactly one. Other links
    /// (documents, course pages) stay in the text and are never treated as the assignment's address.
    static func itemLink(in text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let links = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { TextNormalize.schoologyURL($0.url?.absoluteString) }
            .filter { TextNormalize.schoologyID(in: $0) != nil }
        return Set(links.compactMap { TextNormalize.schoologyID(in: $0) }).count == 1 ? links.first : nil
    }

    /// Applies a successfully parsed feed. Never deletes assignments.
    @discardableResult
    public static func apply(_ feed: ParsedFeed, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .ical, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var seen = Set<String>()
        var firstWithKey: [String: FeedItem] = [:]
        var conflicted = Set<UUID>()
        let earlierBefore = Set(data.assignments.filter(\.isArchived).map(\.id))
        var duplicates = 0
        let hadItems = data.assignments.contains { $0.sources[SyncSource.ical.rawValue] != nil }
            || data.events.contains { $0.source == .ical }

        // Built first so the matcher knows when two entries are indistinguishable.
        let prepared: [(FeedItem, ImportedAssignment)] = feed.items.filter { !$0.cancelled }.compactMap { item in
            guard seen.insert(item.key).inserted else {
                if firstWithKey[item.key] != item { duplicates += 1 }
                return nil
            }
            firstWithKey[item.key] = item
            let own = item.url.map { TextNormalize.schoologyURL($0) ?? $0 }
            let link = TextNormalize.schoologyID(in: own) != nil ? own : (itemLink(in: item.details) ?? own)
            var due = DueValue(date: item.start, hasTime: !item.allDay)
            if item.allDay { due.date = SchoolTime.dayAnchor(item.start, calendar: calendar) }
            var imported = ImportedAssignment(source: .ical, title: item.title,
                                              schoologyID: TextNormalize.schoologyID(in: link), icalUID: item.key,
                                              url: link, details: item.details, due: due)
            imported.exact = !item.allDay && item.wall == nil
            if let wall = item.wall, let parsed = SchoolTime.parse(wall, zone: SchoolTime.zone(data.preferences)) {
                imported.due = parsed.due
                imported.wall = parsed.wall
            }
            return (item, imported)
        }
        reconciler.expect(prepared.map(\.1), in: data)

        for (item, imported) in prepared {
            let link = imported.url
            let schoologyID = imported.schoologyID
            let override = data.preferences.feedOverrides[item.key]
            let linked = data.assignments.contains { $0.icalUID == item.key }
            var isAssignment = override ?? (linked || schoologyID != nil)
            if override == nil && !isAssignment {
                // A feed entry matching an assignment the extension already found is that assignment.
                var probe = reconciler
                isAssignment = probe.match(imported, in: data) != nil
            }

            if isAssignment {
                data.events.removeAll { $0.source == .ical && $0.externalKey == item.key }
                switch reconciler.apply(imported, to: &data) {
                case .added: run.added += 1
                case .updated: run.updated += 1
                case .unchanged, .deletedByUser: run.unchanged += 1
                }
                for a in data.assignments where a.icalUID == item.key && !a.conflicts.isEmpty { conflicted.insert(a.id) }
            } else {
                var event = EventItem(title: item.title, start: item.start, end: item.end, allDay: item.allDay)
                event.category = .school
                event.source = .ical
                event.externalKey = item.key
                // A date, or a time the feed gave no zone for, is kept as written; a time with a zone is a moment.
                if item.allDay || item.wall != nil {
                    event.wall = EventClock.wall(of: event, zone: calendar.timeZone)
                    EventClock.derive(&event, zone: EventClock.zone(data))
                }
                event.notes = item.details
                event.location = item.location
                event.url = link
                if let i = data.events.firstIndex(where: { $0.source == .ical && $0.externalKey == item.key }) {
                    let old = data.events[i]
                    event.id = old.id
                    event.createdAt = old.createdAt
                    event.modifiedAt = old.modifiedAt
                    event.deletedAt = old.deletedAt
                    if event == old { run.unchanged += 1 } else { data.events[i] = event; run.updated += 1 }
                } else {
                    event.createdAt = now
                    data.events.append(event)
                    run.added += 1
                }
            }
        }

        // Absence only means something when the whole feed was read.
        let unread = feed.skipped + duplicates
        if unread > 0 {
            // Entries that are present again can be cleared, but nothing new is marked as removed.
            for i in data.events.indices where data.events[i].source == .ical && seen.contains(data.events[i].externalKey ?? "") {
                data.events[i].missingFromFeed = false
            }
        } else if seen.isEmpty && hadItems {
            run.status = .partial
            run.message = "The feed came back empty, so nothing was marked as removed."
        } else {
            // Feeds usually drop old entries, so only upcoming ones count as removed.
            let today = calendar.startOfDay(for: now)
            for i in data.assignments.indices {
                let a = data.assignments[i]
                guard let uid = a.icalUID, a.deletedAt == nil, !a.missingFromFeed, !seen.contains(uid),
                      let due = a.source(.ical)?.due?.date, due >= today else { continue }
                data.assignments[i].missingFromFeed = true
                run.removed += 1
            }
            for i in data.events.indices {
                let e = data.events[i]
                guard e.source == .ical, let key = e.externalKey else { continue }
                let ahead = e.allDay ? (e.wall?.end.day ?? LocalDate(e.end, zone: calendar.timeZone)) >= LocalDate(now, zone: calendar.timeZone) : e.end >= today
                let gone = !seen.contains(key) && ahead
                if gone && !e.missingFromFeed { run.removed += 1 }
                if !seen.contains(key) { if gone { data.events[i].missingFromFeed = true } }
                else if e.missingFromFeed { data.events[i].missingFromFeed = false }
            }
        }

        run.conflicts = conflicted.count
        var notes = run.message.isEmpty ? [] : [run.message]
        let archived = data.assignments.filter { $0.isArchived && !earlierBefore.contains($0.id) }.count
        if archived > 0 {
            notes.append("\(archived) assignments more than two weeks old were listed under Earlier.")
        }
        if unread > 0 {
            run.status = .partial
            notes.append("\(unread) feed entries could not be read, so nothing was marked as removed.")
        }
        if !reconciler.ambiguous.isEmpty {
            notes.append("Possible duplicates were kept separate: \(reconciler.ambiguous.prefix(5).joined(separator: ", "))")
        }
        run.message = notes.joined(separator: " ")
        SyncHistory.record(run, in: &data)
        return run
    }

    /// Lets the user correct whether a feed entry is an assignment or an event.
    public static func reclassifyAsAssignment(eventID: UUID, in data: inout AppData, now: Date = Date(), calendar: Calendar = .current) {
        guard let i = data.events.firstIndex(where: { $0.id == eventID }), let key = data.events[i].externalKey else { return }
        let e = data.events.remove(at: i)
        data.preferences.feedOverrides[key] = true
        var reconciler = Reconciler(now: now, calendar: calendar)
        var imported = ImportedAssignment(source: .ical, title: e.title, icalUID: key, url: e.url, details: e.notes,
                                          due: DueValue(date: e.allDay ? e.wall.map { DueDate.dateOnly($0.start.day) } ?? SchoolTime.dayAnchor(e.start, calendar: calendar) : e.start,
                                                        hasTime: !e.allDay))
        imported.exact = !e.allDay
        reconciler.apply(imported, to: &data)
    }

    public static func reclassifyAsEvent(assignmentID: UUID, in data: inout AppData) {
        guard let i = data.assignments.firstIndex(where: { $0.id == assignmentID }),
              let key = data.assignments[i].icalUID, let state = data.assignments[i].source(.ical), let due = state.due else { return }
        let a = data.assignments.remove(at: i)
        data.preferences.feedOverrides[key] = false
        // An all-day event is kept as the start of its day on this Mac, like every other event.
        let start = DueDate.start(due.date, hasTime: due.hasTime, calendar: .current)
        var event = EventItem(title: a.title, start: start, end: start.addingTimeInterval(due.hasTime ? 3600 : 0),
                              allDay: !due.hasTime)
        event.category = .school
        event.source = .ical
        event.externalKey = key
        event.notes = a.details
        event.url = a.url
        if !due.hasTime {
            let day = WallTime(DueDate.day(due.date, hasTime: false, calendar: .current))
            event.wall = EventWall(start: day, end: day)
            EventClock.derive(&event, zone: EventClock.zone(data))
        }
        data.events.append(event)
    }
}
