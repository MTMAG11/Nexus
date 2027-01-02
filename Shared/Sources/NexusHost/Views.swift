import Foundation
import NexusCore

// What each screen shows, in words that are ready to be drawn.
extension Engine {
    // MARK: Words

    func clock(_ d: Date) -> String { var s = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: Calendar(identifier: .gregorian)); s.timeZone = zone; return d.formatted(s) }
    private func text(_ d: LocalDate, _ style: Date.FormatStyle) -> String { var s = style.locale(locale); s.timeZone = .gmt; s.calendar = Calendar(identifier: .gregorian); return d.instant(minute: 720, in: .gmt).formatted(s) }
    func weekday(_ d: LocalDate) -> String { text(d, .dateTime.weekday(.wide)) }
    func shortDay(_ d: LocalDate) -> String { text(d, d.year == today.year ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year()) }
    func longDay(_ d: LocalDate) -> String { text(d, .dateTime.weekday(.wide).month(.wide).day()) }
    func dayName(_ d: LocalDate) -> String { switch today.days(until: d) { case 0: "Today"; case 1: "Tomorrow"; case -1: "Yesterday"; case 2...6: weekday(d); default: shortDay(d) } }
    func span(_ a: LocalDate, _ b: LocalDate) -> String { a == b ? shortDay(a) : "\(shortDay(a)) – \(shortDay(b))" }
    /// When something is due, in the fewest words that are still exact. Handed in by midnight is "Tonight", not "11:59 PM".
    func dueWords(_ e: WorkEntry, saysDay: Bool = true) -> String {
        guard let day = e.day else { return "" }
        let end = e.hasTime && e.due.map { WallTime($0, zone: zone).minute >= 1435 } == true, time = e.hasTime && !end ? clock(e.due!) : ""
        if !saysDay { return time }
        switch today.days(until: day) {
        case 0: return end ? "Tonight" : e.hasTime ? time : "Today"
        case 1: return time.isEmpty ? "Tomorrow" : "Tomorrow " + time
        case -1: return "Yesterday"
        case 2...6: let w = text(day, .dateTime.weekday(.abbreviated)); return time.isEmpty ? w : w + " " + time
        default: return shortDay(day)
        }
    }
    func name(_ c: Course) -> String { c.nickname ?? c.name }

    // MARK: Pieces

    func row(_ e: WorkEntry, saysDay: Bool = true) -> Answer {
        let c = course(e.courseID); var isTask = false; if case .task = e.id { isTask = true }
        return answer(["ref": e.id.word, "title": e.title, "course": c.map(name) ?? (e.courseName.isEmpty ? nil : e.courseName), "color": c.map { ink($0.colorHex) }, "inkText": c.map { ThemeInk.readable($0.colorHex, on: [ground, theme(nil).color("surface")], ratio: 4.5) }, "dueDay": e.day?.description, "due": dueWords(e, saysDay: saysDay), "day": e.day?.description,
                       "done": e.isDone, "late": e.isOverdue, "missing": e.isMissing, "settled": e.isSettled, "test": e.isAssessment, "starred": e.isStarred, "high": e.priority == .high && !e.isDone, "mine": isTask])
    }
    private func section(_ s: WorkSection, title: String? = nil, saysDay: Bool? = nil, most: Int? = nil) -> Answer {
        let says = saysDay ?? (s.kind != .tomorrow)
        return answer(["kind": "\(s.kind)", "title": title ?? s.title, "count": s.items.count, "items": s.items.prefix(most ?? .max).map { row($0, saysDay: says) }])
    }
    func accountView(_ a: HostAccount) -> Answer { answer(["id": a.id.uuidString, "name": a.name, "kind": a.kind.rawValue, "school": a.school?.host, "current": a.id == book.currentID, "folder": a.folderName]) }

    func state() -> Answer {
        answer(["account": book.current.map(accountView), "accounts": book.accounts.map(accountView), "today": today.description, "look": lookView(theme(nil)), "due": work.filter { !$0.isDone && !$0.isSettled && ($0.day == today || $0.isOverdue) }.count, "school": schoolView(), "focus": focusView()["on"], "studio": studioView(),
                "courses": courses.map { ["id": $0.id.uuidString, "name": name($0), "color": ink($0.colorHex), "cover": cover($0)] },
                "next": Int((60 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)).rounded(.up))])
    }

    // MARK: Today

    func todayView() -> Answer {
        let sections = WorkList.groups(work, now: now, calendar: calendar), by = Dictionary(uniqueKeysWithValues: sections.map { ($0.kind, $0) })
        let soon = (by[.week]?.items ?? []) + (by[.later]?.items ?? []), dueToday = (by[.today]?.items.count ?? 0) + (by[.starred]?.items ?? []).filter { $0.day == today }.count
        var lists: [Answer] = []
        let shows = Set(TodoPart.allCases.filter { $0.isShown(worn) })
        if let s = by[.starred], shows.contains(.starred) { lists.append(section(s)) }
        if let s = by[.overdue], shows.contains(.overdue) { lists.append(section(s)) }
        if let s = by[.today], shows.contains(.near) { lists.append(section(s, title: "Today")) }
        if let s = by[.tomorrow], shows.contains(.near) { lists.append(section(s)) }
        let hasNear = [WorkSection.Kind.starred, .overdue, .today, .tomorrow].contains { by[$0] != nil }
        let nothing: String? = work.isEmpty ? "Nothing here yet" : !hasNear ? (soon.isEmpty ? "No open work" : "Nothing due today or tomorrow") : nil
        if !soon.isEmpty, shows.contains(.soon) { lists.append(answer(["kind": "soon", "title": "Coming up", "count": soon.count, "items": soon.prefix(4).map { row($0) }])) }
        let from = now.timeIntervalSince1970 * 1000 - 3 * 86_400_000
        let new = courses.flatMap { c in (grade(c)?.changes ?? []).filter { $0.at > from && $0.at <= now.timeIntervalSince1970 * 1000 }.map { (c, $0) } }.sorted { $0.1.at > $1.1.at }
        let away = DashboardLayout.hidden(worn)
        let shown = HomeBlock.shown(worn), midnight = today.instant(minute: 0, in: zone)
        // The next eight days, without what is over.
        let events: [Answer] = !shown.contains(.events) ? [] : HomeAhead.events(data, external: otherEvents(from: midnight, to: today.adding(days: 8).instant(minute: 0, in: zone)), today: today, now: now, calendar: calendar).prefix(5).map { i in
            let d = LocalDate(i.start, zone: zone); return answer(["title": i.title, "sub": i.subtitle, "color": itemInk(i), "day": max(d, today).description, "when": dayName(max(d, today)) + (i.allDay ? "" : " " + clock(i.start))])
        }
        return answer(["sentence": DayVoice.headline(DayVoice.Facts(work, today: today)), "date": [weekday(today) + ", " + text(today, .dateTime.month(.wide).day()), day.day.label].compactMap { $0 }.joined(separator: " · "),
                       "courses": away.contains(.courses) ? [] : courses.map(courseCard), "parts": partsView(), "blocks": blocksView(), "oneColumn": worn.dashboardOneColumn == true, "events": events, "projects": !shown.contains(.projects) ? [] : HomeAhead.projects(data).prefix(5).map(projectCard), "arranged": worn.homeBlocks != nil, "progressKinds": ProgressLook.allCases.map { ["id": $0.rawValue, "name": $0.title, "on": ProgressLook.of(worn) == $0] }, "title": weekday(today), "facts": [text(today, .dateTime.month(.wide).day()), day.day.label, dueToday > 0 ? "\(dueToday) due today" : nil].compactMap { $0 }.joined(separator: " · "),
                       "line": away.contains(.classes) ? [:] : line(), "progress": progress(), "lists": lists, "nothing": nothing, "empty": work.isEmpty,
                       "grades": new.prefix(4).map { c, g in answer(["course": c.id.uuidString, "name": name(c), "color": ink(c.colorHex), "title": g.n, "from": g.from.isEmpty ? nil : g.from, "to": g.to]) }])
    }
    /// The week's work as rings; nothing when none is due or the student put it away. Another week, asked for by name, is answered even when nothing is due in it.
    func progress(_ week: Int? = nil) -> Answer? {
        guard week != nil || !DashboardLayout.hidden(worn).contains(.progress) else { return nil }
        let p = WorkProgress.week(data, today: today, now: now, calendar: calendar, firstWeekday: weekStart, offset: min(26, max(-26, week ?? 0))); guard week != nil || p.total > 0 else { return nil }
        func day(_ d: LocalDate) -> String { text(d, .dateTime.month(.abbreviated).day()) }
        return answer(["done": p.done, "total": p.total, "percent": p.percent, "words": p.words, "span": "\(day(p.from)) – \(day(p.to))", "kind": ProgressLook.of(worn).rawValue, "rings": p.rings.map { r in answer(["name": r.name, "color": r.course == nil ? nil : ink(r.colorHex), "done": r.done, "total": r.total, "part": r.part, "course": r.course?.uuidString]) }])
    }
    /// The Day Line: classes and the student's own events from morning to evening.
    private func line() -> Answer {
        let due = Dictionary(grouping: work.filter { $0.day == today && !$0.isDone && !$0.isSettled && $0.courseID != nil }) { $0.courseID }.mapValues(\.count)
        let blocks: [(Date, Date, Answer)] = day.day.blocks.filter { $0.block.kind != .passing }.map { b in
            let c = course(b.schoolClass?.courseID), n = c.flatMap { due[$0.id] }
            return (b.start, b.end, answer(["title": c.map(name) ?? b.title, "place": [b.room, n.map { "\($0) due today" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), "color": ink(b.colorHex), "course": c?.id.uuidString, "quiet": !b.isClass, "cover": c.map(cover)]))
        }
        let from = today.instant(minute: 0, in: zone), to = today.adding(days: 1).instant(minute: 0, in: zone), all = Agenda.items(data, external: otherEvents(from: from, to: to), from: from, to: to, calendar: calendar)
        let own: [(Date, Date, Answer)] = all.filter { i in if case .classBlock = i.kind { return false }; return !i.allDay && !i.isDeadline }.map { i in (i.start, i.end, answer(["title": i.title, "place": i.subtitle, "color": itemInk(i), "event": true, "quiet": false])) }
        var nextMarked = false
        let stops: [Answer] = (blocks + own).sorted { ($0.0, $0.2["title"] as? String ?? "") < ($1.0, $1.2["title"] as? String ?? "") }.map { s in
            var o = s.2; let past = s.1 <= now, on = s.0 <= now && !past
            o["time"] = clock(s.0); o["until"] = clock(s.1); o["start"] = s.0.timeIntervalSince1970; o["end"] = s.1.timeIntervalSince1970; o["past"] = past; o["now"] = on
            if on { o["left"] = max(1, Int(ceil(s.1.timeIntervalSince(now) / 60))); o["part"] = min(1, max(0, now.timeIntervalSince(s.0) / max(1, s.1.timeIntervalSince(s.0)))) }
            else if !past, !nextMarked { nextMarked = true; let m = Int(ceil(s.0.timeIntervalSince(now) / 60)); if m <= 90 { o["soon"] = "in \(m) min" } }
            return o
        }
        let next = day.next.flatMap { n in day.nextIsToday ? nil : "Next: \(course(n.schoolClass?.courseID).map(name) ?? n.title), \(n.date == today.adding(days: 1) ? "tomorrow" : today.days(until: n.date) < 7 ? weekday(n.date) : shortDay(n.date)) at \(clock(n.start))" }
        let isOver = !stops.contains { $0["past"] as? Bool == false }
        let note: (String, String?)? = day.day.state == .closed ? ("No school today", day.day.exceptionName ?? next) : !isOver ? nil : !stops.isEmpty ? ("Nothing more today", next) : next.map { ("No classes today", $0) }
        return answer(["stops": stops, "note": note?.0, "noteText": note?.1, "allDay": all.filter { $0.allDay && !$0.isDeadline }.map { ["title": $0.title, "color": ink($0.colorHex)] }])
    }

    // MARK: Tasks and one piece of work

    func tasksView(_ q: Ask) -> Answer {
        let f = q.text("filter").flatMap { w in WorkListFilter.allCases.first { "\($0)" == w } } ?? .all
        let groups = WorkList.groups(work, filter: f, courseID: q.id("course"), query: q.text("text") ?? "", now: now, calendar: calendar)
        return ["sections": groups.map { section($0, most: $0.kind == .done ? 100 : nil) }, "filters": WorkListFilter.allCases.map { ["id": "\($0)", "name": $0.rawValue] }]
    }
    func workView(_ q: Ask) throws -> Answer {
        guard let r = q.refs.first, let e = entry(r) else { throw StoreError("This was removed on another screen or device.") }
        var o = row(e); o["kindOf"] = "task"
        o["plans"] = plansView(r)
        let day = e.day.map { "Due \(longDay($0))" + (e.hasTime ? " at \(clock(e.due!))" : "") } ?? "No due date"
        o["dueLong"] = e.isMissing ? day + " · missing" : e.isOverdue ? day + " · overdue" : e.isDone ? day + " · done" : day
        if let c = course(e.courseID) { o["courseID"] = c.id.uuidString; o["cover"] = cover(c) }
        o["priority"] = e.priority.rawValue; if e.hasTime, let d = e.due { o["minute"] = WallTime(d, zone: zone).minute }
        switch r {
        case .task(let id):
            guard let t = data.tasks.first(where: { $0.id == id }) else { break }
            o["id"] = id.uuidString; o["notes"] = t.notes; o["repeats"] = t.recurrence?.frequency.rawValue; o["category"] = t.category
            o["project"] = data.projects.first { $0.id == t.projectID }?.name; o["projectID"] = t.projectID?.uuidString
        case .assignment(let id):
            guard let a = data.assignments.first(where: { $0.id == id }) else { break }
            o["id"] = id.uuidString; o["kindOf"] = a.isAssessment ? "test" : "assignment"; o["text"] = a.details; o["preview"] = a.hasPreviewOnly; o["notes"] = a.notes
            o["folder"] = a.school?.folder?.joined(separator: " › "); o["score"] = a.school?.score; o["handIn"] = a.school?.handInWords; o["url"] = a.url.flatMap(TextNormalize.webURL)
            o["files"] = ResourceLink.tidy(a.resources).compactMap { l in TextNormalize.webURL(l.url).map { ["title": l.title, "url": $0] } }
            if let seen = a.source(.browserExtension)?.lastVerified { o["checked"] = "Read from Schoology \(seen.timeIntervalSince(now) > -86_400 ? "at \(clock(seen))" : shortDay(LocalDate(seen, zone: zone)))" }
        }
        return ["work": o]
    }

    // MARK: Calendar

    /// Days in a row, each with what is on it and where a view of hours puts it. A week is seven, a month forty-two.
    func daysView(_ q: Ask) throws -> Answer {
        let from = q.day("from") ?? today, n = min(62, max(1, q.int("days") ?? 7)), days = (0..<n).map { from.adding(days: $0) }, z = zone
        let all = Agenda.items(data, external: otherEvents(from: from.instant(minute: 0, in: z), to: from.adding(days: n).instant(minute: 0, in: z)), from: from.instant(minute: 0, in: z), to: from.adding(days: n).instant(minute: 0, in: z), calendar: calendar)
        func range(_ i: AgendaItem) -> ClosedRange<LocalDate> { let a = LocalDate(i.start, zone: z); return a...max(a, LocalDate(i.end > i.start ? i.end.addingTimeInterval(-1) : i.end, zone: z)) }
        var on: [LocalDate: [AgendaItem]] = [:]
        for i in all { let r = range(i); var d = max(days[0], r.lowerBound); while d <= min(days[n - 1], r.upperBound) { on[d, default: []].append(i); d = d.adding(days: 1) } }
        let hours = q.flag("hours") ?? false
        return ["today": today.description, "weekStart": weekStart, "title": text(q.day("month") ?? from.adding(days: n > 20 ? 10 : 0), .dateTime.month(.wide).year()), "nowMinute": WallTime(now, zone: z).minute, "days": days.map { d -> Answer in
            let items = on[d] ?? [], s = TimetableEngine.day(d, in: data.timetables, zone: z), quiet = items.filter { $0.allDay || $0.isDeadline }, timed = items.filter { !$0.allDay && !$0.isDeadline }
            var o = answer(["day": d.description, "number": d.day, "weekday": text(d, .dateTime.weekday(.abbreviated)), "name": longDay(d), "today": d == today, "label": s.label, "closed": s.state == .closed ? s.exceptionName ?? "No school" : nil,
                            "items": (quiet + timed).map { item($0, on: d) }])
            guard hours else { return o }
            let placed = items.filter { !$0.allDay && !($0.isDeadline && WallTime($0.start, zone: z).minute >= 1435) }, by = Dictionary(placed.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            @CoreActor func lay(_ l: [AgendaItem], _ m: Int) -> [Answer] {
                var out: [Answer] = []
                for p in DayTimeline.place(l.map { TimelineEntry(id: $0.id, start: $0.start, end: $0.end) }, on: d, zone: z, minimumMinutes: m) {
                    guard let i = by[p.id] else { continue }
                    var x = item(i, on: d); x["from"] = p.startMinute; x["to"] = p.endMinute; x["lane"] = p.lane; x["lanes"] = p.laneCount; out.append(x)
                }
                return out
            }
            o["hours"] = lay(placed.filter { $0.category == .school }, 0) + lay(placed.filter { $0.category != .school }, 30)
            return o
        }]
    }
    private func item(_ i: AgendaItem, on d: LocalDate) -> Answer {
        var o = answer(["title": i.title, "sub": i.subtitle, "color": itemInk(i), "done": i.completed, "test": i.isAssessment, "allDay": i.allDay, "deadline": i.isDeadline, "class": i.category == .school,
                        "time": i.allDay ? "" : i.isDeadline ? (WallTime(i.start, zone: zone).minute >= 1435 ? "Tonight" : clock(i.start)) : "\(clock(i.start)) – \(clock(i.end))", "course": i.courseID?.uuidString])
        switch i.kind {
        case .assignment(let id): o["ref"] = WorkEntry.Ref.assignment(id).word
        case .task(let id): o["ref"] = WorkEntry.Ref.task(id).word
        case .event(let id):
            guard let e = data.events.first(where: { $0.id == id }) else { break }
            let w = e.wall ?? EventClock.wall(of: e, zone: zone), a = i.occurrence ?? w.start
            o["event"] = answer(["id": id.uuidString, "occurrence": i.occurrence?.description, "movable": EventSeries.isMovable(e), "start": a.description, "end": a.adding(minutes: w.end.total - w.start.total).description, "place": e.location, "notes": e.notes,
                                 "category": e.category.rawValue, "repeats": e.recurrence?.frequency.rawValue, "until": e.wall?.until?.description, "allDay": e.allDay])
        case .workSession(let id):
            guard let s = data.workSessions.first(where: { $0.id == id }) else { break }
            o["plan"] = answer(["id": id.uuidString, "ref": s.assignmentID.map { WorkEntry.Ref.assignment($0).word } ?? s.taskID.map { WorkEntry.Ref.task($0).word }])
        case .appleEvent(let id): o["link"] = googleDays?.events(from: i.start, to: i.end, device: zone).first { $0.id == id }?.link
        case .projectDeadline(let id), .milestone(let id, _): o["project"] = id.uuidString
        default: break
        }
        return o
    }

    // MARK: Courses

    func courseCard(_ c: Course) -> Answer {
        let g = grade(c), next = WorkList.groups(work, courseID: c.id, now: now, calendar: calendar).first { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }?.items.first
        return answer(["id": c.id.uuidString, "name": name(c), "fullName": c.name, "color": c.colorHex, "ink": ink(c.colorHex), "text": ThemeInk.readable(c.colorHex, on: [ground, theme(nil).color("surface")], ratio: 4.5), "pill": ThemeInk.readable(c.colorHex, on: ["#f4f4f6"], ratio: 5), "cover": cover(c), "own": ownCover(c), "pinned": c.pinned == true, "letter": g?.letter, "percent": g?.pct.map { percent($0) },
                       "trend": g?.trend, "next": next.map { row($0) }, "open": work.filter { $0.courseID == c.id && !$0.isDone && !$0.isSettled }.count])
    }
    func percent(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2)).locale(locale)) + "%" }
    func courseView(_ q: Ask) throws -> Answer {
        guard let c = course(q.id("id")) else { throw StoreError("This course is no longer here.") }
        var o = courseCard(c); o["hidden"] = c.hidden == true
        if let b = CourseMeets.next(c.id, data, today: today, now: now, zone: zone) {
            o["meets"] = (b.start <= now ? "Now, until \(clock(b.end))" : "\(dayName(b.date)) at \(clock(b.start))") + (b.room.isEmpty ? "" : " · " + b.room)
        }
        o["soon"] = WorkList.groups(work, courseID: c.id, now: now, calendar: calendar).filter { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }.flatMap(\.items).prefix(4).map { row($0) }
        if let g = grade(c) {
            o["period"] = g.period; o["series"] = g.series
            o["changes"] = g.changes.sorted { $0.at > $1.at }.prefix(60).map { x in answer(["title": x.n, "from": x.from.isEmpty ? nil : x.from, "to": x.to, "on": dayName(LocalDate(Date(timeIntervalSince1970: x.at / 1000), zone: zone))]) }
            if let at = g.readingDate { o["read"] = "Read \(LocalDate(at, zone: zone) == today ? "at \(clock(at))" : shortDay(LocalDate(at, zone: zone)))" }
        }
        // The folders of the course, from what is in them. Schoology's own order travels with the reading.
        let own = data.assignments.filter { $0.courseID == c.id && $0.deletedAt == nil }, entries = Dictionary((work + filed).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var order: [String] = [], inside: [String: [Answer]] = [:], files: [String: [Answer]] = [:]
        for a in own {
            let k = a.school?.folder?.joined(separator: " › ") ?? ""; if inside[k] == nil { order.append(k); inside[k] = [] }
            if let e = entries[.assignment(a.id)] { inside[k]!.append(row(e)) }
            files[k, default: []] += ResourceLink.tidy(a.resources).compactMap { l in TextNormalize.webURL(l.url).map { ["title": l.title, "url": $0, "of": a.title] } }
        }
        o["folders"] = order.map { ["name": $0.isEmpty ? "Not in a folder" : $0, "items": inside[$0] ?? [], "files": files[$0] ?? []] as Answer }
        o["work"] = WorkList.groups(work, courseID: c.id, now: now, calendar: calendar).filter { $0.kind != .done }.map { section($0) }
        if let host = data.syncLink?.account.host, let n = c.sections.first, book.current?.kind != .sample { o["url"] = "https://\(host)/course/\(n)/materials" }
        return ["course": o]
    }
    func saveCourse(_ q: Ask) throws {
        guard let id = q.id("id") else { return }
        try change(q.flag("hidden") == true ? "Hidden" : nil) { d in
            guard let i = d.courses.firstIndex(where: { $0.id == id }) else { return }
            if let n = q.text("name")?.trimmingCharacters(in: .whitespacesAndNewlines) { d.courses[i].nickname = n.isEmpty || n == d.courses[i].name ? nil : String(n.prefix(80)) }
            if let c = q.text("color"), ThemeTokens.isHex(c) { d.courses[i].colorHex = c }
            if let p = q.flag("pinned") { d.courses[i].pinned = p ? true : nil }
            if let h = q.flag("hidden") { d.courses[i].hidden = h ? true : nil }
        }
    }

    func searchView(_ t: String) -> Answer {
        guard t.trimmingCharacters(in: .whitespaces).count > 1 else { return ["results": [Answer]()] }
        let ids = Dictionary((work + filed).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let found: [Answer] = Search.run(t, in: data, limit: 60, calendar: calendar).map { r in
            let ref = r.recordID.flatMap { i in [WorkEntry.Ref.assignment(i), .task(i)].first { ids[$0] != nil } }, c = course(r.recordID)
            return answer(["title": r.title, "sub": r.snippet, "kind": r.kind.rawValue, "ref": ref?.word, "course": c?.id.uuidString, "day": r.date.map { LocalDate($0, zone: zone).description }])
        }
        return ["results": found + foundMaterials(t)]
    }
}
