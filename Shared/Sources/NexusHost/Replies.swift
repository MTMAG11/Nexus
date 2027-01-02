import Foundation
import NexusCore

extension Engine {
    func reply(_ what: String, _ q: Ask) async throws -> Answer {
        if what == "school" || what.hasPrefix("school.") || what.hasPrefix("feed.") { return try await replySchool(what, q) }
        if what.hasPrefix("studio.") { return try replyStudio(what, q) }
        if isTool(what) { return try await replyTool(what, q) }
        if isSchedule(what) { return try await replySchedule(what, q) }
        switch what {
        // Looking
        case "state": refreshDays(); refreshExport(); return state()
        case "today": return todayView()
        case "progress": return progress(q.int("week") ?? 0) ?? [:]
        case "tasks": return tasksView(q)
        case "work": return try workView(q)
        case "days": return try daysView(q)
        case "courses": return ["courses": courses.map(courseCard), "hidden": data.courses.filter { $0.hidden == true && !$0.archived }.map { ["id": $0.id.uuidString, "name": name($0)] }]
        case "course": return try courseView(q)
        case "search": return searchView(q.text("text") ?? "")
        case "look": return ["look": lookView(theme(q.text("theme")))]
        case "themes": return themesView(q)
        case "art": return artView(q)
        case "picture": guard let id = q.text("id"), let home, let p = AssetStore.read(id, in: home.appendingPathComponent("Assets")) else { throw StoreError("That picture is not here.") }; return ["data": p]
        case "settings": return settingsView()
        // The browser's own list of profiles (its file "Local State"): names and folders, so that a school link opens where the student is signed in.
        case "profiles": return ["profiles": ChromeProfiles.parse(localState: (try? Data(contentsOf: URL(fileURLWithPath: q.text("path") ?? ""))) ?? Data()).map { p in ["directory": p.directory, "name": p.name].merging([("detail", p.detail), ("account", p.account)].compactMap { k, v in v.map { (k, $0) } }) { a, _ in a } }]
        case "zones": return ["zones": ZoneBook.search(q.text("text") ?? "", now: now).prefix(40).map { ["id": $0.id, "city": $0.city, "detail": $0.detail(now)] }]
        case "glance": return try glanceView()
        case "reminders": return remindersView()
        case "trouble": return trouble(q)

        // Doing
        case "done": try setDone(q.refs, q.flag("done") ?? true)
        case "star": try setStar(q.refs, q.flag("on") ?? true)
        case "move": guard let d = q.day("day") else { throw StoreError("Choose a day.") }; try move(q.refs, to: d)
        case "delete": try delete(q.refs)
        case "undo": try undo()
        case "capture": return try capture(q)
        case "task.save": return try saveTask(q)
        case "work.save": try saveWork(q)
        case "event.save": try saveEvent(q)
        case "event.delete": try deleteEvent(q)
        case "event.move": try moveEvent(q)
        case "course.save": try saveCourse(q)
        case "dayoff.add": try addDayOff(q)
        case "dayoff.remove": try addDayOff(q, removing: true)
        case "wear": try wear(q)
        case "place": try place(q)
        case "tune": try tune(q)
        case "part": try showPart(q)
        case "block": try moveBlock(q)
        case "column": try oneColumn(q)
        case "home.reset": try resetHome()
        case "progress.kind": try drawProgress(q)
        case "star.look": if let k = q.text("key") { try change { var l = $0.preferences.look ?? LookState(); l.star(k); $0.preferences.look = l } }
        case "picture.keep": return try keepPicture(q)
        case "setting": try set(q)

        // Accounts and files
        case "account.sample":
            var a = HostAccount(kind: .sample, name: "Sample student"); a.school = SampleStudent.account; try await add(a)
            try fillSample(q.text("scene").flatMap(SampleStudent.Scene.init) ?? .busy)
        case "account.local": try await add(HostAccount(kind: .local, name: q.text("name") ?? "My school")); let z = SystemZone.current.identifier; try change { SchoolTime.guess(z, in: &$0) }
        case "account.use": if let id = q.id("id") { try await use(id) }
        case "account.remove": if let id = q.id("id") { try await remove(id) }
        case "backup": return try backup(q)
        case "backup.locked": return ["locked": Backup.isEncrypted(try file(q))]
        case "restore": try await restore(q)

        // Other devices, and the extension beside it
        case "sharing": return sharingView()
        case "sharing.begin": try beginSharing(q)
        case "sharing.stop": try await stopSharing()
        case "sharing.now": try await shareNow()
        case "sharing.look": if q.flag("again") == true { watch.stirred() }; return ["news": await lookForNews()]
        case "sharing.join": try await join(q)
        case "sharing.code": return try newCode(q)
        case "sharing.round": return try await joiningRound()
        case "sharing.grades": guard let home else { break }; if let g = q.flag("give") { try DeviceExchange.shareGrades(g, home: home) }; if let t = q.flag("take") { try DeviceExchange.acceptGrades(t, home: home) }; reload()
        case "sharing.alone": try await shutOut()
        case "inbox": return try takeInbox()
        default: if let a = try await serviceAnswer(what, q) { return a }; if let a = try await driveAnswer(what, q) { return a }; if let a = try await calendarAnswer(what, q) { return a }; throw StoreError("Nexus does not know “\(what.prefix(40))”.")
        }
        return [:]
    }

    private func setDone(_ refs: Set<WorkEntry.Ref>, _ done: Bool) throws {
        let all = refs.compactMap(entry).filter { $0.isDone != done }; guard let one = all.first else { return }
        let word = done ? "Done" : "Not done"
        try change(all.count == 1 ? "\(word): \(one.title)" : "\(word): \(all.count)") { d in
            for e in all { switch e.id {
            case .task(let id): TaskActions.setCompleted(done, task: id, in: &d, now: now, calendar: calendar)
            case .assignment(let id): AssignmentActions.apply(done ? .complete : .reopen, to: [id], in: &d, now: now)
            } }
        }
    }
    private func setStar(_ refs: Set<WorkEntry.Ref>, _ on: Bool) throws {
        let day = on ? today.instant(minute: 720, in: zone) : nil
        try change { d in
            for r in refs { switch r {
            case .task(let id): if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].priorityDay = day }
            case .assignment(let id): if let i = d.assignments.firstIndex(where: { $0.id == id }) { d.assignments[i].priorityDay = day }
            } }
        }
    }
    /// Only tasks move: a teacher's date is the teacher's.
    private func move(_ refs: Set<WorkEntry.Ref>, to day: LocalDate) throws {
        let ids = refs.compactMap { if case .task(let id) = $0 { return id } else { return nil } }; guard !ids.isEmpty else { throw StoreError("A teacher’s date cannot be moved.") }
        try change(ids.count == 1 ? "Moved to \(dayName(day))" : "Moved \(ids.count)") { d in
            for id in ids {
                guard let i = d.tasks.firstIndex(where: { $0.id == id }) else { continue }; let t = d.tasks[i]
                if let due = t.dueDate { TaskActions.move(id, days: DueDate.day(due, hasTime: t.hasTime, calendar: calendar).days(until: day), minutes: 0, in: &d, now: now) }
                else { d.tasks[i].dueDate = DueDate.dateOnly(day); d.tasks[i].hasTime = false }
            }
        }
    }
    private func delete(_ refs: Set<WorkEntry.Ref>) throws {
        let ids = Set(refs.compactMap { r -> UUID? in if case .task(let id) = r { return id } else { return nil } }); guard !ids.isEmpty else { throw StoreError("Schoolwork stays as long as Schoology has it.") }
        try change(ids.count == 1 ? "Deleted" : "Deleted \(ids.count)") { d in for i in d.tasks.indices where ids.contains(d.tasks[i].id) { d.tasks[i].deletedAt = now } }
    }
    /// "essay friday 5pm !" as it was typed. With `look` it only says what would be made of it.
    private func capture(_ q: Ask) throws -> Answer {
        let text = (q.text("text") ?? "").trimmingCharacters(in: .whitespacesAndNewlines); guard !text.isEmpty else { return [:] }
        if q.flag("look") == true { return captureView(text) }
        var made: UUID?; try change("Added") { made = QuickCaptureParser.add(text, to: &$0, now: now, calendar: calendar); if let p = q.id("project"), let i = $0.tasks.firstIndex(where: { $0.id == made }) { $0.tasks[i].projectID = p } }
        return answer(["ref": made.map { WorkEntry.Ref.task($0).word }])
    }
    private func captureView(_ text: String) -> Answer {
        let r = QuickCaptureParser.parse(text, now: now, calendar: calendar), c = QuickCaptureParser.course(of: r, in: data)
        let d = r.due.map { DueDate.day($0, hasTime: r.hasTime, calendar: calendar) }
        return answer(["title": r.title, "due": d.map { dayName($0) + (r.hasTime ? " " + clock(r.due!) : "") }, "course": c.map(name), "color": c.map { ink($0.colorHex) }, "high": r.priority == .high, "repeats": r.repeats?.frequency.rawValue])
    }
    private func saveTask(_ q: Ask) throws -> Answer {
        let old = q.id("id").flatMap { id in data.tasks.first { $0.id == id } }; var t = old ?? TaskItem(title: "")
        if let s = q.text("title") { t.title = s.trimmingCharacters(in: .whitespacesAndNewlines) }; guard !t.title.isEmpty else { throw StoreError("A task needs a name.") }
        if let s = q.text("notes") { t.notes = s }
        if q.has("day") {
            if let day = q.day("day") { if let m = q.int("minute"), (0..<1440).contains(m) { t.dueDate = day.instant(minute: m, in: zone); t.hasTime = true } else if t.dueDate.map({ DueDate.day($0, hasTime: t.hasTime, calendar: calendar) }) != day || t.hasTime { t.dueDate = DueDate.dateOnly(day); t.hasTime = false } }
            else { t.dueDate = nil; t.hasTime = false }
        }
        if let p = q.int("priority").flatMap(Priority.init(rawValue:)) { t.priority = p }
        if q.has("course") { t.courseID = q.id("course") }; if q.has("project") { t.projectID = q.id("project") }
        if let r = q.text("repeats") { let f = RecurrenceRule.Frequency(rawValue: r); if f != t.recurrence?.frequency { t.recurrence = f.map { RecurrenceRule(frequency: $0) } } }
        if old == nil { t.createdAt = now; t.modifiedAt = now }
        let base = old ?? t; try change(old == nil ? "Added" : "Saved") { d in if old == nil { d.tasks.append(t) } else { TaskActions.saveEdit(t, base: base, in: &d) } }
        return ["ref": WorkEntry.Ref.task(t.id).word]
    }
    /// The student's own part of an assignment: notes and how much it matters.
    private func saveWork(_ q: Ask) throws {
        guard let r = q.refs.first, case .assignment(let id) = r, let old = data.assignments.first(where: { $0.id == id }) else { throw StoreError("This is no longer here.") }
        var a = old; if let n = q.text("notes") { a.notes = n }; if let p = q.int("priority").flatMap(Priority.init(rawValue:)) { a.priority = p }
        try change("Saved") { AssignmentActions.saveEdit(a, base: old, in: &$0) }
    }

    // MARK: The student's own events

    private func saveEvent(_ q: Ask) throws {
        let title = (q.text("title") ?? "").trimmingCharacters(in: .whitespacesAndNewlines); guard !title.isEmpty else { throw StoreError("An event needs a name.") }
        guard let a = q.wall("start"), let b = q.wall("end"), a <= b else { throw StoreError("It ends before it begins.") }
        let allDay = q.flag("allDay") ?? false, zone = zone
        func fill(_ x: inout EventItem) {
            x.title = title; x.allDay = allDay; x.location = q.text("place") ?? x.location; x.notes = q.text("notes") ?? x.notes
            x.category = q.text("category").flatMap(EventCategory.init(rawValue:)) ?? x.category
            if x.wall == nil { x.wall = EventWall(start: a, end: b) } else { x.wall?.start = a; x.wall?.end = b }
            if q.has("repeats") { let f = q.text("repeats").flatMap(RecurrenceRule.Frequency.init(rawValue:)); if f != x.recurrence?.frequency { x.recurrence = f.map { RecurrenceRule(frequency: $0) } }; if f == nil { x.wall?.until = nil } else if q.has("until") { x.wall?.until = q.day("until") } }
        }
        if let id = q.id("id") {
            let scope = q.text("scope").flatMap(RepeatScope.init(rawValue:)) ?? .this
            try change("Saved") { d in _ = EventSeries.change(id, occurrence: q.wall("occurrence"), scope: scope, in: &d, now: now, edit: fill) }
        } else {
            var x = EventItem(title: title, start: a.instant(in: zone), end: b.instant(in: zone), allDay: allDay); fill(&x); x.createdAt = now; x.modifiedAt = now
            try change("Added") { $0.events.append(x) }
        }
    }
    private func deleteEvent(_ q: Ask) throws {
        guard let id = q.id("id"), let e = data.events.first(where: { $0.id == id }) else { return }
        try change("Deleted: \(e.title)") { EventSeries.delete(id, occurrence: q.wall("occurrence"), scope: q.text("scope").flatMap(RepeatScope.init(rawValue:)) ?? .this, in: &$0, now: now) }
    }
    private func moveEvent(_ q: Ask) throws {
        guard let id = q.id("id") else { return }
        try change("Moved") { _ = EventSeries.move(id, occurrence: q.wall("occurrence"), days: q.int("days") ?? 0, minutes: q.int("minutes") ?? 0, scope: q.text("scope").flatMap(RepeatScope.init(rawValue:)) ?? .this, in: &$0) }
    }
    private func addDayOff(_ q: Ask, removing: Bool = false) throws {
        if removing { let ids = Set(q.texts("ids").compactMap(UUID.init(uuidString:))); return try change("Removed") { SchoolDays.remove(ids, in: &$0) } }
        guard let a = q.day("from") else { throw StoreError("Choose a day.") }; guard !data.timetables.isEmpty else { throw StoreError("There is no class schedule to change yet. It comes from your computer or iPhone.") }
        let b = max(a, q.day("to") ?? a), zone = zone, n = q.text("name").flatMap { $0.isEmpty ? nil : $0 } ?? "No school"
        try change("Added: \(n)") { SchoolDays.close(n, from: a, to: b, in: &$0, zone: zone) }
    }

    // MARK: Backups

    func file(_ q: Ask) throws -> URL { guard let p = q.text("path"), !p.isEmpty else { throw StoreError("No file was chosen.") }; return URL(fileURLWithPath: p) }
    private func backup(_ q: Ask) throws -> Answer {
        guard let store, let home else { throw StoreError("No account is open.") }
        let to = try file(q); try Backup.export(store, to: to, password: q.text("password").flatMap { $0.isEmpty ? nil : $0 }, beside: try BackupExtras.gather(store.data, home: home), now: now)
        return ["path": to.path]
    }
    /// All of it or none, with a copy of what was here kept first; recorded grades are only ever added to.
    private func restore(_ q: Ask) async throws {
        guard let store, let home, let a = book.current else { throw StoreError("No account is open.") }
        guard a.kind != .sample else { throw StoreError("This is the sample student. Start with your own account first, then restore.") }
        let f = try Backup.read(try file(q), password: q.text("password").flatMap { $0.isEmpty ? nil : $0 }), whose = f.data.syncLink?.account, mine = data.syncLink?.account ?? a.school
        try f.check(for: mine)
        if let whose, mine == nil, book.accounts.contains(where: { $0.id != a.id && $0.kind != .sample && $0.school == whose }) { throw StoreError("This backup belongs to a Schoology account that is already here. Open that account first.") }
        await exchange.stop(); defer { undoes = nil; reload() }
        try FullRestore.run(f, into: store, home: home, account: mine, safety: home.appendingPathComponent("Backups"))
        if whose != nil, a.school == nil { try edit(a.id) { $0.school = whose } }
    }
    private func fillSample(_ scene: SampleStudent.Scene) throws {
        guard let store, let home else { return }
        try SampleStudent.fill(store, scene: scene, now: now)
        if scene != .empty { GradeShare.stage(try JSONEncoder().encode(SampleStudent.grades(now: now)), account: SampleStudent.account, inbox: home.appendingPathComponent("Inbox")); _ = GradeShare.drain(inbox: home.appendingPathComponent("Inbox"), linked: SampleStudent.account, into: home.appendingPathComponent("Grades")) }
        reload()
    }
    /// What the browser extension left for this program, through the bridge (`nexus_bridge`).
    private func takeInbox() throws -> Answer {
        guard let store, let home else { return ["changed": false] }
        let changed = ExtensionShelf.file(from: home.appendingPathComponent("Inbox"), into: store, home: home)
        if changed { reload() }; if let k = data.syncLink?.account, book.current?.school == nil, book.current?.kind != .sample { try edit(book.currentID) { $0.school = k } }
        return ["changed": changed]
    }

    // MARK: Settings

    func settingsView() -> Answer {
        let p = data.preferences
        return answer(["zone": zone.identifier, "zoneName": ZoneBook.find(zone.identifier)?.short(now) ?? zone.identifier, "zoneGuessed": p.schoolTimeZoneGuessed == true || p.schoolTimeZone == nil, "notifications": p.notificationsEnabled,
                       "notifyAssignments": p.notifyAssignments, "notifyTasks": p.notifyTasks, "notifyEvents": p.notifyEvents, "notifyClasses": p.notifyClasses ?? false, "leadHours": p.leadHours, "eventLeadMinutes": p.eventLeadMinutes,
                       "morningHour": p.morningHour, "quietFrom": p.quietFrom, "quietUntil": p.quietUntil, "completeWhenSubmitted": p.completeWhenSubmitted ?? false, "progress": !DashboardLayout.hidden(p).contains(.progress),
                       "daysOff": SchoolDays.ahead(data, from: today, zone: zone).map { s in ["name": s.name, "from": s.start.description, "words": span(s.start, s.end), "ids": s.exceptions.map(\.uuidString)] as Answer },
                       "accounts": book.accounts.map(accountView), "version": Self.version])
    }
    private func set(_ q: Ask) throws {
        guard let k = q.text("key") else { return }; let f = q.flag("value") ?? false, n = q.int("value")
        try change { d in
            switch k {
            case "zone": SchoolTime.setZone(q.text("value"), in: &d, calendar: calendar, now: now)
            case "notifications": d.preferences.notificationsEnabled = f
            case "notifyAssignments": d.preferences.notifyAssignments = f
            case "notifyTasks": d.preferences.notifyTasks = f
            case "notifyEvents": d.preferences.notifyEvents = f
            case "notifyClasses": d.preferences.notifyClasses = f
            case "leadHours": d.preferences.leadHours = min(168, max(1, n ?? 24))
            case "eventLeadMinutes": d.preferences.eventLeadMinutes = min(240, max(0, n ?? 15))
            case "morningHour": d.preferences.morningHour = min(23, max(0, n ?? 8))
            case "quiet": d.preferences.quietFrom = q.int("from"); d.preferences.quietUntil = q.int("until")
            case "completeWhenSubmitted": d.preferences.completeWhenSubmitted = f
            case "progress": DashboardLayout.setHidden(&d.preferences, .progress, !f)
            default: throw StoreError("There is no such setting.")
            }
        }
    }
    /// What to say and when. The program hands them to the system and asks again after every change.
    private func remindersView() -> Answer {
        let all = NotificationPlanner.plan(data, now: now, calendar: calendar, limit: 60, without: [], here: .current)
        return ["reminders": all.map { answer(["id": $0.id, "at": $0.date.timeIntervalSince1970, "title": $0.title, "body": $0.body, "kind": $0.kind.rawValue, "silent": $0.silent, "ref": ref($0.link)]) }]
    }
    private func ref(_ l: DeepLink?) -> String? { switch l { case .assignment(let i): WorkEntry.Ref.assignment(i).word; case .task(let i): WorkEntry.Ref.task(i).word; default: nil } }
    /// The same small copy that the iPhone's widgets read.
    private func glanceView() throws -> Answer { let g = Glance.make(data, now: now, calendar: calendar); return ["glance": try JSONSerialization.jsonObject(with: JSONEncoder().encode(g))] }
    static let version = "1"
}
