import Foundation
import NexusCore

// Grades and what they could become, the focus timer, projects and notes, and time set aside for work.
extension Engine {
    static let toolWords = ["scripts", "sheet", "gpa", "focus", "project", "step", "note", "plan"]
    func isTool(_ what: String) -> Bool { let f = what.prefix { $0 != "." }; return Self.toolWords.contains(String(f)) || what == "projects" }

    func replyTool(_ what: String, _ q: Ask) async throws -> Answer {
        switch what {
        // The extension's own sums, whose text the program carries.
        case "scripts": let t = q.o["files"] as? [String: String] ?? [:]; guard GradeMath.files.allSatisfy({ t[$0] != nil }) else { throw StoreError("The grade sums are missing.") }; math = GradeMath(GradeMath.files.map { t[$0]! }); presets = t["timetable"].map(SchoolPresets.init); return [:]
        case "sheet": return try sheetView(q)
        case "gpa": return try gpaView(q)
        case "gpa.set":
            guard let c = course(q.id("id")) else { throw StoreError("This course is no longer here.") }
            try change { d in
                var all = d.preferences.gpa ?? [:], x = all[c.id.uuidString] ?? GPACourse()
                if let l = q.text("level") { x.level = ["honors", "ap"].contains(l) ? l : nil }
                if let n = q.number("credits") { let v = min(10, max(0.25, (n * 4).rounded() / 4)); x.credits = v == 1 ? nil : v }
                if let on = q.flag("counts") { x.leftOut = on ? nil : true }
                all[c.id.uuidString] = x == GPACourse() ? nil : x; d.preferences.gpa = all.isEmpty ? nil : all
            }
        case "focus": settleFocus(); return ["focus": focusView()]
        case "focus.start":
            let t: FocusTimer.Target? = switch q.refs.first { case .assignment(let i): .assignment(i); case .task(let i): .task(i); case nil: nil }
            finishFocus(); keepFocus(.on(t, in: data, minutes: q.int("minutes") ?? 25, now: now)); return ["focus": focusView()]
        case "focus.pause", "focus.resume", "focus.add":
            settleFocus(); guard var t = focus else { return ["focus": focusView()] }
            if what == "focus.pause" { t.pause(now) } else if what == "focus.resume" { t.resume(now) } else { t.add(minutes: min(60, max(1, q.int("minutes") ?? 5))) }
            keepFocus(t); return ["focus": focusView()]
        case "focus.rest": if let t = focus { finishFocus(); keepFocus(t.rest(now)) }; return ["focus": focusView()]
        case "focus.again": if let t = focus { finishFocus(); keepFocus(t.again(now)) }; return ["focus": focusView()]
        case "focus.stop": finishFocus(); keepFocus(nil); return ["focus": focusView()]
        case "projects": return projectsView()
        case "project": return try projectView(q)
        case "project.save": return try saveProject(q)
        case "project.delete":
            guard let id = q.id("id"), let p = data.projects.first(where: { $0.id == id }) else { break }
            // What was in it stays, on its own.
            try change("Deleted: \(p.name)") { d in
                d.projects.removeAll { $0.id == id }
                for i in d.tasks.indices where d.tasks[i].projectID == id { d.tasks[i].projectID = nil }
                for i in d.notes.indices where d.notes[i].projectID == id { d.notes[i].projectID = nil }
                for i in d.workSessions.indices where d.workSessions[i].projectID == id { d.workSessions[i].projectID = nil }
            }
        case "step.add":
            let r = QuickCaptureParser.parse(q.text("text") ?? "", now: now, calendar: calendar); guard !r.title.isEmpty else { throw StoreError("A step needs a name.") }
            try steps(q, "Added") { $0.append(Milestone(title: r.title, dueDate: r.due.map { DueDate.dateOnly(DueDate.day($0, hasTime: r.hasTime, calendar: self.calendar)) })) }
        case "step.done": try steps(q, nil) { s in if let i = s.firstIndex(where: { $0.id == q.id("step") }) { s[i].completedAt = q.flag("done") == false ? nil : self.now } }
        case "step.delete": try steps(q, "Deleted") { s in s.removeAll { $0.id == q.id("step") } }
        case "note": guard let n = data.notes.first(where: { $0.id == q.id("id") }) else { return ["gone": true] }; return ["note": noteView(n)]
        case "note.save":
            let old = data.notes.first { $0.id == q.id("id") }; if q.id("id") != nil, old == nil { throw StoreError("This note was deleted on another screen or device.") }
            var n = old ?? Note(title: ""); if let t = q.text("title") { n.title = String(t.prefix(200)) }; if let b = q.text("body") { n.body = b }; if q.has("project") { n.projectID = q.id("project") }
            if old == nil { guard !(n.title + n.body).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [:] }; n.createdAt = now }
            guard n != old else { return ["id": n.id.uuidString] }
            n.modifiedAt = now; try change { Note.saveEdit(n, base: old ?? n, isNew: old == nil, in: &$0) }; return ["id": n.id.uuidString]
        case "note.delete": try change("Deleted") { d in d.notes.removeAll { $0.id == q.id("id") } }
        case "plan.save":
            guard let d = q.day("day"), let m = q.int("minute"), (0..<1440).contains(m) else { throw StoreError("Choose a day and a time.") }
            let start = d.instant(minute: m, in: zone), end = start.addingTimeInterval(Double(min(480, max(5, q.int("minutes") ?? 30))) * 60)
            if let id = q.id("id") {
                guard let old = data.workSessions.first(where: { $0.id == id }) else { throw StoreError("This is no longer here.") }
                var s = old; s.start = start; s.end = end; try change("Moved") { WorkSession.saveEdit(s, base: old, in: &$0) }
            } else {
                var s = WorkSession(start: start, end: end); s.createdAt = now
                switch q.refs.first { case .assignment(let i): s.assignmentID = i; case .task(let i): s.taskID = i; case nil: s.title = q.text("title") ?? "" }
                try change("Time set aside") { $0.workSessions.append(s) }
            }
        case "plan.done": try change("Done") { d in if let i = d.workSessions.firstIndex(where: { $0.id == q.id("id") }) { d.workSessions[i].completedAt = self.now } }
        case "plan.delete": try change("Deleted") { d in if let i = d.workSessions.firstIndex(where: { $0.id == q.id("id") }) { d.workSessions[i].deletedAt = self.now } }
        case "plan.offer":
            // Free time before it is due, an hour at most at once.
            guard let r = q.refs.first else { return ["offers": [Answer]()] }
            let id: UUID = switch r { case .assignment(let i): i; case .task(let i): i }
            var d = data; let minutes = max(15, q.int("minutes") ?? 60)
            if let i = d.assignments.firstIndex(where: { $0.id == id }) { d.assignments[i].estimatedMinutes = minutes } else if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].estimatedMinutes = minutes }
            let p = Planner.suggest(d, now: now, only: [id], calendar: calendar)
            return ["offers": p.suggestions.prefix(4).map { s in let day = LocalDate(s.start, zone: zone); return ["day": day.description, "minute": WallTime(s.start, zone: zone).minute, "minutes": s.minutes, "words": "\(dayName(day)), \(clock(s.start)) – \(clock(s.end))"] as Answer }]
        default: throw StoreError("Nexus does not know “\(what.prefix(40))”.")
        }
        return [:]
    }

    // MARK: A course's grades, as its report has them

    private func number(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2)).locale(locale)) }
    private func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    private func full(_ v: Any?) -> String? { (v as? String).flatMap { $0.isEmpty ? nil : $0 } }
    private func points(_ s: Double, _ m: Double?) -> String { m.map { "\(number(s)) / \(number($0))" } ?? number(s) }
    private func mark(_ g: Any?) -> String? { guard let g = g as? Answer else { return nil }; let t = [full(g["letter"]), num(g["percent"]).map(percent)].compactMap { $0 }.joined(separator: "  "); return t.isEmpty ? nil : t }

    /// `entries`: scores that are tried, by the item's number. Trying changes nothing that is kept.
    private func sheetView(_ q: Ask) throws -> Answer {
        guard let c = course(q.id("id")) else { throw StoreError("This course is no longer here.") }
        let g = grade(c), kept = c.sections.lazy.compactMap { n in self.shelf?.read("grades-" + n) }.first, report = (book.current?.readsGrades ?? true) ? kept?.page["course"] as? Answer : nil
        let entries = q.o["entries"] as? Answer ?? [:], known = Dictionary(data.assignments.filter { $0.deletedAt == nil && $0.schoologyID?.isEmpty == false }.map { ($0.schoologyID!, $0) }, uniquingKeysWith: { a, _ in a })
        let by = Dictionary((work + filed).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), host = data.syncLink?.account.host
        func item(_ i: Answer) -> Answer {
            let a = full(i["assignmentId"]), key = a ?? "g" + (i["id"] as? String ?? ""), e = a.flatMap { known[$0] }.flatMap { by[.assignment($0.id)] }, max = num(i["max"]), s = num(i["score"]), typed = entries[key] as? Answer
            let missing = i["missing"] as? Bool == true
            let shown: String = s.map { points($0, max) } ?? full(i["exception"]) ?? (missing ? "Missing" : nil) ?? (i["exempt"] as? Bool == true ? "Excused" : nil) ?? full([full(i["letter"]), full(i["percentShown"])].compactMap { $0 }.joined(separator: "  "))
                ?? (i["pending"] as? Bool == true ? "Being graded" : nil) ?? max.map { "– / " + number($0) } ?? (i["handedIn"] as? Bool == true ? "Handed in" : "–")
            let day = e.flatMap { $0.day == nil ? nil : dueWords($0) } ?? full(i["due"])
            return answer(["key": key, "title": i["title"] as? String ?? "Untitled", "under": full([day, i["rubric"] as? Bool == true ? "Rubric" : nil].compactMap { $0 }.joined(separator: " · ")), "shown": shown, "graded": i["graded"] as? Bool == true, "missing": missing,
                           "comment": full(i["comment"]), "ref": e?.id.word, "url": e == nil ? a.flatMap { a in host.map { "https://\($0)/assignment/\(a)" } } : nil, "score": s, "max": max,
                           "tried": typed.flatMap { t in num(t["score"]).map { points($0, num(t["max"]) ?? max) } }])
        }
        func group(_ name: String, _ x: Answer, _ kind: String) -> Answer { answer(["kind": kind, "name": name, "weight": num(x["weight"]).map(percent), "mark": mark(x["grade"]), "items": (x["items"] as? [Answer] ?? []).map(item)]) }
        let periods = (report?["periods"] as? [Answer] ?? []), several = periods.count > 1
        var groups: [Answer] = []
        for p in periods {
            let cats = p["categories"] as? [Answer] ?? [], own = p["items"] as? [Answer] ?? []; if cats.isEmpty, own.isEmpty, mark(p["grade"]) == nil { continue }
            if several { groups.append(answer(["kind": "period", "name": p["name"], "weight": num(p["weight"]).map(percent), "mark": mark(p["grade"]), "items": [Answer]()])) }
            groups += cats.map { group($0["name"] as? String ?? "", $0, "category") }; if !own.isEmpty { groups.append(answer(["kind": "category", "name": cats.isEmpty ? "Graded work" : "Other", "items": own.map(item)])) }
        }
        let own = report?["grade"] as? Answer, letter = g?.letter ?? full(own?["letter"]), pct = g?.pct ?? num(own?["percent"])
        var o = answer(["letter": letter.flatMap { $0.isEmpty ? nil : $0 }, "percent": pct.map(percent), "groups": groups, "canTry": math != nil && groups.contains { !(($0["items"] as? [Answer])?.isEmpty ?? true) }, "read": kept.map { readWords($0.at) },
                        "series": g?.series ?? [], "off": book.current?.readsGrades == false, "color": ink(c.colorHex)])
        if let g { o["changes"] = g.changes.sorted { $0.at > $1.at }.prefix(200).map { x in answer(["title": x.n, "from": x.from.isEmpty ? nil : x.from, "to": x.to, "on": dayName(LocalDate(Date(timeIntervalSince1970: x.at / 1000), zone: zone))]) }; o["period"] = full(g.period); o["ownEntry"] = g.src != "schoology" }
        // The grade as it was on each day it was read: the readings themselves, never an average.
        if let s = g?.series, s.count > 1 { o["history"] = s.suffix(400).reversed().map { p in answer(["on": shortDay(LocalDate(Date(timeIntervalSince1970: p[0] / 1000), zone: zone)), "percent": percent(p[1])]) } }
        if !entries.isEmpty, let report, let r = math?.whatIf(course: report, entries: entries) {
            o["would"] = answer(["percent": r.percent.map(percent), "letter": r.letter, "from": r.before.map(percent)])
            // Dropped scores and a teacher's own factors are not in the report.
            if let b = r.before, let pct, abs(b - pct) > 0.5 { o["guide"] = "Schoology says \(percent(pct)) now, by a rule it does not show. Take this as a guide." }
        }
        return o
    }
    /// `tried`: letters by course. The level, the credits and whether it counts are kept, a tried letter is not.
    private func gpaView(_ q: Ask) throws -> Answer {
        let tried = q.o["tried"] as? [String: String] ?? [:]
        let rows = courses.map { c -> (Course, GPACourse, String) in (c, data.preferences.gpa?[c.id.uuidString] ?? GPACourse(), tried[c.id.uuidString] ?? grade(c)?.letter ?? "") }
        let r = math?.gpa(rows.map { c, s, l in .init(id: c.id.uuidString, letter: l, level: s.level ?? "regular", credits: s.credits ?? 1, counts: s.leftOut != true) }), two = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2)).locale(locale)
        return answer(["unweighted": r?.unweighted.map { $0.formatted(two) }, "weighted": rows.contains { $0.1.level != nil } ? r?.weighted.map { $0.formatted(two) } : nil, "counted": r?.counted ?? 0, "letters": r?.letters ?? [], "tried": !tried.isEmpty,
                       "courses": rows.map { c, s, l in answer(["id": c.id.uuidString, "name": name(c), "color": ink(c.colorHex), "letter": l.isEmpty ? nil : l, "tried": tried[c.id.uuidString] != nil, "percent": grade(c)?.pct.map(percent), "trend": grade(c)?.trend, "level": s.level ?? "regular", "credits": s.credits ?? 1, "counts": s.leftOut != true,
                                                              "words": full([s.leftOut == true ? "Not counted" : nil, s.level == "ap" ? "AP" : s.level == "honors" ? "Honors" : nil, s.credits.map { "\(number($0)) credits" }].compactMap { $0 }.joined(separator: " · "))]) }])
    }

    // MARK: Focus

    private var focus: FocusTimer? { home.flatMap(FocusTimer.load) }
    private func keepFocus(_ t: FocusTimer?) { if let home { FocusTimer.save(t, home) }; revision += 1 }
    /// What was worked is filed as a finished work session, once.
    private func finishFocus() {
        guard let t = focus, let s = t.session(now), !data.workSessions.contains(where: { $0.id == s.id && $0.actualMinutes == s.actualMinutes }) else { return }
        try? change { t.record(in: &$0, now: now) }
    }
    /// The timer ran out while nobody looked, perhaps while the program was closed.
    func settleFocus() { if let t = focus, t.isOver(now) { finishFocus() } }
    func focusView() -> Answer {
        var o = answer(["lengths": FocusTimer.lengths, "worked": FocusTimer.worked(on: now, in: data, calendar: calendar)]); guard let t = focus else { return o }
        let ref: String? = switch t.target { case .assignment(let i): WorkEntry.Ref.assignment(i).word; case .task(let i): WorkEntry.Ref.task(i).word; case nil: nil }
        o["on"] = answer(["id": t.id.uuidString, "rest": t.phase == .rest, "title": t.title, "course": t.course, "color": t.colorHex.isEmpty ? nil : ink(t.colorHex), "ref": ref, "minutes": t.minutes, "restMinutes": t.restMinutes, "paused": t.isPaused, "over": t.isOver(now),
                          "end": t.end.timeIntervalSince1970, "left": t.left(now), "length": t.length,
                          "alertTitle": t.phase == .rest ? "Break over" : "Time is up", "alertText": t.phase == .rest ? t.title : [t.title, "\(t.minutes) minutes"].filter { !$0.isEmpty }.joined(separator: " · ")])
        return o
    }

    // MARK: Projects and notes

    private func noteView(_ n: Note) -> Answer { answer(["id": n.id.uuidString, "title": n.title, "body": n.body, "project": n.projectID?.uuidString, "projectName": data.projects.first { $0.id == n.projectID }?.name, "on": dayName(LocalDate(n.modifiedAt, zone: zone))]) }
    private func projectCard(_ p: Project) -> Answer {
        let t = data.tasks.filter { $0.projectID == p.id && $0.deletedAt == nil }, all = t.count + p.milestones.count, done = t.filter(\.isCompleted).count + p.milestones.filter { $0.completedAt != nil }.count
        let due = p.deadline.map { DueDate.day($0, hasTime: false, calendar: calendar) }
        return answer(["id": p.id.uuidString, "name": p.name, "color": ink(p.colorHex), "hex": p.colorHex, "notes": p.notes, "archived": p.archived, "day": due?.description, "due": due.map(dayName), "late": due.map { $0 < today && done < all } ?? false, "all": all, "done": done])
    }
    private func projectsView() -> Answer {
        let all = data.projects.sorted { ($0.deadline ?? .distantFuture, $0.name) < ($1.deadline ?? .distantFuture, $1.name) }
        return ["projects": all.filter { !$0.archived }.map(projectCard), "archived": all.filter(\.archived).map(projectCard), "notes": data.notes.filter { n in n.projectID == nil || !data.projects.contains { $0.id == n.projectID } }.sorted { $0.modifiedAt > $1.modifiedAt }.map(noteView)]
    }
    private func projectView(_ q: Ask) throws -> Answer {
        guard let p = data.projects.first(where: { $0.id == q.id("id") }) else { return ["gone": true] }
        let ids = Set(data.tasks.filter { $0.projectID == p.id && $0.deletedAt == nil }.map(\.id)), entries = (work + filed).filter { if case .task(let i) = $0.id { return ids.contains(i) }; return false }
        return ["project": projectCard(p), "tasks": entries.sorted { ($0.isDone ? 1 : 0, $0.due ?? .distantFuture) < ($1.isDone ? 1 : 0, $1.due ?? .distantFuture) }.map { row($0) }, "notes": data.notes.filter { $0.projectID == p.id }.sorted { $0.modifiedAt > $1.modifiedAt }.map(noteView),
                "steps": p.milestones.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }.map { m in answer(["id": m.id.uuidString, "title": m.title, "done": m.completedAt != nil, "due": m.dueDate.map { dayName(DueDate.day($0, hasTime: false, calendar: calendar)) }]) }]
    }
    private func saveProject(_ q: Ask) throws -> Answer {
        let old = data.projects.first { $0.id == q.id("id") }; if q.id("id") != nil, old == nil { throw StoreError("This project was deleted on another screen or device.") }
        let n = q.text("name")?.trimmingCharacters(in: .whitespacesAndNewlines); if old == nil || n != nil, n?.isEmpty != false { throw StoreError("A project needs a name.") }
        var p = old ?? Project(name: n!); if old == nil { p.colorHex = Palette.color(for: n!); p.createdAt = now }
        if let n { p.name = String(n.prefix(120)) }; if let c = q.text("color"), ThemeTokens.isHex(c) { p.colorHex = c }; if let t = q.text("notes") { p.notes = t }; if let a = q.flag("archived") { p.archived = a }
        if q.has("day") { p.deadline = q.day("day").map(DueDate.dateOnly) }
        p.modifiedAt = now; let base = old ?? p; try change(old == nil ? "Added" : q.flag("archived").map { $0 ? "Archived" : "Brought back" } ?? "Saved") { Project.saveEdit(p, base: base, isNew: old == nil, in: &$0) }
        return ["id": p.id.uuidString]
    }
    private func steps(_ q: Ask, _ word: String?, _ body: (inout [Milestone]) -> Void) throws {
        guard data.projects.contains(where: { $0.id == q.id("id") }) else { throw StoreError("This project was deleted on another screen or device.") }
        try change(word) { d in if let i = d.projects.firstIndex(where: { $0.id == q.id("id") }) { body(&d.projects[i].milestones); d.projects[i].modifiedAt = self.now } }
    }
    /// The time set aside for a piece of work, what is ahead first.
    func plansView(_ r: WorkEntry.Ref) -> [Answer] {
        data.workSessions.filter { s in s.deletedAt == nil && (s.assignmentID.map { r == .assignment($0) } ?? s.taskID.map { r == .task($0) } ?? false) }.sorted { ($0.isCompleted ? 1 : 0, $0.start) < ($1.isCompleted ? 1 : 0, $1.start) }.prefix(12).map { s in
            let d = LocalDate(s.start, zone: zone); return answer(["id": s.id.uuidString, "day": d.description, "minute": WallTime(s.start, zone: zone).minute, "minutes": s.plannedMinutes, "done": s.isCompleted, "words": s.isCompleted ? "\(dayName(d)), \(s.workedMinutes) min" : "\(dayName(d)), \(clock(s.start)) – \(clock(s.end))"])
        }
    }
}
