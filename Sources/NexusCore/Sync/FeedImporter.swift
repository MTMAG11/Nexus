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
    private static func firstLink(in text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let links = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { $0.url?.absoluteString }
        return links.first { TextNormalize.schoologyID(in: $0) != nil } ?? links.first { TextNormalize.webURL($0) != nil }
    }

    /// Applies a successfully parsed feed. Never deletes assignments.
    @discardableResult
    public static func apply(_ feed: ParsedFeed, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> SyncRun {
        var run = SyncRun(date: now, source: .ical, status: .success)
        var reconciler = Reconciler(now: now, calendar: calendar)
        var seen = Set<String>()
        var conflicted = Set<UUID>()
        var filedAsDone = 0
        let oldWork = calendar.date(byAdding: .day, value: -14, to: calendar.startOfDay(for: now))!
        let hadItems = data.assignments.contains { $0.sources[SyncSource.ical.rawValue] != nil }
            || data.events.contains { $0.source == .ical }

        for item in feed.items where !item.cancelled {
            guard seen.insert(item.key).inserted else { continue }
            let link = item.url ?? firstLink(in: item.details)
            let schoologyID = TextNormalize.schoologyID(in: link) ?? TextNormalize.schoologyID(in: item.details)
            let imported = ImportedAssignment(source: .ical, title: item.title, schoologyID: schoologyID, icalUID: item.key,
                                              url: link, details: item.details,
                                              due: DueValue(date: item.start, hasTime: !item.allDay))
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
                case .added(let id):
                    run.added += 1
                    // A first sync brings the whole school year; long-past work shouldn't all show as overdue.
                    if item.start < oldWork, let i = data.assignments.firstIndex(where: { $0.id == id }) {
                        data.assignments[i].completedAt = item.start
                        filedAsDone += 1
                    }
                case .updated: run.updated += 1
                case .unchanged, .deletedByUser: run.unchanged += 1
                }
                for a in data.assignments where a.icalUID == item.key && !a.conflicts.isEmpty { conflicted.insert(a.id) }
            } else {
                var event = EventItem(title: item.title, start: item.start, end: item.end, allDay: item.allDay)
                event.category = .school
                event.source = .ical
                event.externalKey = item.key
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

        if seen.isEmpty && hadItems {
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
                let gone = !seen.contains(key) && e.end >= today
                if gone && !e.missingFromFeed { run.removed += 1 }
                if !seen.contains(key) { if gone { data.events[i].missingFromFeed = true } }
                else if e.missingFromFeed { data.events[i].missingFromFeed = false }
            }
        }

        run.conflicts = conflicted.count
        var notes = run.message.isEmpty ? [] : [run.message]
        if filedAsDone > 0 {
            notes.append("\(filedAsDone) assignments more than two weeks old were filed under Completed.")
        }
        if feed.skipped > 0 {
            run.status = .partial
            notes.append("\(feed.skipped) feed entries could not be read.")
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
        reconciler.apply(ImportedAssignment(source: .ical, title: e.title, icalUID: key, url: e.url, details: e.notes,
                                            due: DueValue(date: e.start, hasTime: !e.allDay)), to: &data)
    }

    public static func reclassifyAsEvent(assignmentID: UUID, in data: inout AppData) {
        guard let i = data.assignments.firstIndex(where: { $0.id == assignmentID }),
              let key = data.assignments[i].icalUID, let state = data.assignments[i].source(.ical), let due = state.due else { return }
        let a = data.assignments.remove(at: i)
        data.preferences.feedOverrides[key] = false
        var event = EventItem(title: a.title, start: due.date, end: due.date.addingTimeInterval(due.hasTime ? 3600 : 0),
                              allDay: !due.hasTime)
        event.category = .school
        event.source = .ical
        event.externalKey = key
        event.notes = a.details
        event.url = a.url
        data.events.append(event)
    }
}
