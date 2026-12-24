import Foundation

/// Repairs applied to stored data, both when the database is upgraded and when an older backup is restored.
enum DataRepair {
    /// Version 1 marked long-past feed assignments as completed, using the due date as the completion time.
    /// A person completing something records the moment of the click, so the two are never identical.
    /// Also re-anchors synced all-day deadlines so they no longer move when the Mac changes time zone.
    static func toSchema2(_ assignment: inout Assignment, calendar: Calendar = .current, now: Date = Date()) {
        if assignment.origin == .ical, let completed = assignment.completedAt,
           let feed = assignment.sources[SyncSource.ical.rawValue],
           completed == assignment.dueDate || completed == feed.due?.date {
            assignment.completedAt = nil
            assignment.archivedAt = now
        }
        guard !assignment.sources.isEmpty else { return }
        for key in assignment.sources.keys {
            if let due = assignment.sources[key]?.due, !due.hasTime, !SchoolTime.isDayAnchor(due.date) {
                assignment.sources[key]?.due?.date = SchoolTime.dayAnchor(due.date, calendar: calendar)
            }
        }
        if let due = assignment.dueDate, !assignment.hasTime, !assignment.lockedFields.contains(.dueDate),
           !SchoolTime.isDayAnchor(due) {
            assignment.dueDate = SchoolTime.dayAnchor(due, calendar: calendar)
        }
    }

    /// Version 1.4.4 keeps events as they were written. Where a linked account already holds an event's text, that was recorded where the
    /// event was made, so it is used. Otherwise the moments are read on `device`, which is what the calendar has been showing; if that is
    /// not the school's clock nobody can know which was meant, so the assumption is recorded and the person is asked once. Nothing is
    /// lost either way: the moments can be worked out again from the text and the zone. Running it again changes nothing.
    static func toSchema7(_ data: inout AppData, device: TimeZone = Calendar.current.timeZone) {
        var shared: [String: [String: JSONValue]] = [:]
        if let account = data.syncLink?.account.scope {
            for v in data.sharedValues where v.account == account && CalendarSync.kind(of: v.key) == .event { shared[v.key, default: [:]][v.field] = v.value }
        }
        let school = SchoolTime.zone(data.preferences) ?? device
        for i in data.events.indices where data.events[i].wall == nil && EventClock.isWritten(data.events[i]) {
            let e = data.events[i]
            if e.recurrence != nil, e.recurrence?.weekStart == nil { data.events[i].recurrence?.weekStart = Calendar.current.firstWeekday == 2 ? 2 : 1 }
            var zone = device, certain = e.allDay || !CalendarSync.isShared(e) || school.secondsFromGMT(for: e.start) == device.secondsFromGMT(for: e.start)
            if CalendarSync.isShared(e), case .string(let text)? = shared[CalendarSync.eventKey(e.id)]?["start"], let written = WallTime(text),
               let known = self.zone(reading: e, as: written, from: [device, school]) { zone = known; certain = true }
            var w = EventClock.wall(of: e, zone: zone)
            if !certain { w.assumed = device.identifier; w.assumedUntil = e.recurrence?.until }
            data.events[i].wall = w
            EventClock.derive(&data.events[i], zone: school)
        }
    }

    /// The clock on which an event's start reads as the text recorded for it: one of `candidates`, or a plain offset some place uses.
    private static func zone(reading e: EventItem, as written: WallTime, from candidates: [TimeZone]) -> TimeZone? {
        func reads(_ z: TimeZone) -> Bool { let t = WallTime(e.start, zone: z); return e.allDay ? t.day == written.day : t == written }
        if let found = candidates.first(where: reads) { return found }
        guard !e.allDay else { return nil }
        let minutes = written.total - Int((e.start.timeIntervalSince1970 / 60).rounded(.down))
        guard minutes % 15 == 0, (-12 * 60...14 * 60).contains(minutes) else { return nil }
        return TimeZone(secondsFromGMT: minutes * 60)
    }
}
