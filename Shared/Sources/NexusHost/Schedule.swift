import Foundation
import NexusCore

// The class schedule and the days that are not like the others. The rules are the core's; what is changed here is what the Mac, the iPhone and the extension change.
extension Engine {
    func isSchedule(_ what: String) -> Bool { what == "timetable" || what.hasPrefix("timetable.") || what == "daysoff" || what.hasPrefix("daysoff.") }

    /// The timetable in force today, or else the next one, with everything it takes from the period around it.
    private var timetable: Timetable? { let all = data.timetables.filter { $0.archivedAt == nil }; return (TimetableEngine.active(on: today, in: all) ?? all.filter { $0.start > today }.min { $0.start < $1.start } ?? all.last)?.resolved(in: all) }
    private func time(_ m: Int) -> String { clock(today.instant(minute: 0, in: .gmt).addingTimeInterval(Double(m) * 60 - Double(zone.secondsFromGMT(for: today.instant(minute: 0, in: .gmt).addingTimeInterval(Double(m) * 60))))) }
    private func edit(_ word: String?, _ body: (inout Timetable) throws -> Void) throws {
        guard var t = timetable else { throw StoreError("There is no class schedule yet.") }
        try body(&t); t.modifiedAt = now
        try change(word) { d in let s = Timetable.storing(t, in: d.timetables); if let i = d.timetables.firstIndex(where: { $0.id == t.id }) { d.timetables[i] = s } }
    }

    func replySchedule(_ what: String, _ q: Ask) async throws -> Answer {
        switch what {
        case "timetable": return scheduleView()
        case "timetable.new":
            var t: Timetable
            if let p = q.text("preset") { guard let made = presets?.make(p, today: today) else { throw StoreError("That schedule could not be made.") }; t = made }
            else {
                let kind = q.text("kind").flatMap(Timetable.Starter.init(rawValue:)) ?? .fixedDaily, first = q.int("first") ?? 480, n = min(12, max(1, q.int("count") ?? 6)), long = min(240, max(10, q.int("length") ?? 50)), gap = min(120, max(0, q.int("gap") ?? 5))
                guard first >= 0, first + n * long + (n - 1) * gap <= 1440 else { throw StoreError("Those classes run past midnight.") }
                t = Timetable.starter(kind, name: "Class times", start: today, rotationLength: min(10, max(2, q.int("cycle") ?? 4)), periods: n, firstStartMinute: first, periodMinutes: long, gapMinutes: gap)
                t.classes = courses.map { c in var k = SchoolClass(name: name(c), colorHex: c.colorHex); k.courseID = c.id; return k }
            }
            t.createdAt = now; t.modifiedAt = now; try change("Class times added") { $0.timetables.append(t) }
        case "timetable.block": try saveBlock(q)
        case "timetable.block.delete": try edit("Deleted") { t in for i in t.templates.indices { t.templates[i].blocks.removeAll { $0.id == q.id("id") } } }
        // One day's times in another: its classes stay, and the periods carry on where the day before stopped.
        case "timetable.copy":
            guard let from = q.id("from"), let to = q.id("day"), from != to else { break }
            try edit("Times copied") { t in
                guard let a = t.template(from), let i = t.templates.firstIndex(where: { $0.id == to }) else { return }
                var day = t.templates[i]; let old = day.sortedBlocks.filter { $0.kind == .classPeriod }; var n = 0
                day.blocks = a.sortedBlocks.map { b in
                    var x = b; x.id = UUID()
                    if b.kind == .classPeriod { x.classID = nil; x.period = nil; if n < old.count { x.label = old[n].label; x.classID = old[n].classID; x.period = old[n].period }; n += 1 }
                    return x
                }
                t.templates[i] = day
            }
        case "timetable.class":
            let n = (q.text("name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            try edit("Saved") { t in
                var c = t.classes.first { $0.id == q.id("id") } ?? SchoolClass(name: n, colorHex: Palette.color(for: n))
                if q.has("name") { guard !n.isEmpty else { throw StoreError("A class needs a name.") }; c.name = String(n.prefix(80)) }
                if let r = q.text("room") { c.room = String(r.prefix(80)) }; if let r = q.text("teacher") { c.teacher = String(r.prefix(80)) }; if let h = q.text("color"), ThemeTokens.isHex(h) { c.colorHex = h }
                if q.has("course") { c.courseID = q.id("course"); if q.text("color") == nil, let k = course(c.courseID) { c.colorHex = k.colorHex } }
                if let i = t.classes.firstIndex(where: { $0.id == c.id }) { t.classes[i] = c } else { t.classes.append(c) }
            }
        case "timetable.class.delete":
            try edit("Deleted") { t in
                guard let id = q.id("id") else { return }; t.classes.removeAll { $0.id == id }
                for i in t.periods.indices where t.periods[i].classID == id { t.periods[i].classID = nil }
                for i in t.templates.indices { for j in t.templates[i].blocks.indices where t.templates[i].blocks[j].classID == id { t.templates[i].blocks[j].classID = nil } }
            }
        // "Today is Day 2": counting goes on from there.
        case "timetable.today":
            try edit("Saved") { t in guard let p = q.int("position"), t.rotationDays.indices.contains(p) else { return }; t.anchors.removeAll { $0.date >= self.today }; t.anchors.append(RotationAnchor(date: self.today, position: p)) }
        case "timetable.term":
            guard let a = q.day("start") else { throw StoreError("Choose the first day.") }; let b = q.day("end"); if let b, b < a { throw StoreError("It ends before it begins.") }
            try edit("Saved") { $0.start = a; $0.end = b }
        case "timetable.delete": guard let t = timetable else { break }; try change("Class times deleted") { d in for i in d.timetables.indices where d.timetables[i].id == t.id || d.timetables[i].parentID == t.id { d.timetables[i].archivedAt = self.now } }

        case "daysoff": return daysOffView()
        case "daysoff.add":
            let r = try draft(q), t = data.timetables, e = data.events, z = zone; try change("Added") { r.apply(to: &$0, zone: z) }
            if data.timetables == t, data.events == e { throw StoreError("There is no school on those days already.") }
        // What a choice would do to the rotation, before it is made.
        case "daysoff.look": return answer(["back": try draft(q).back(in: data, zone: zone).map { d, n in "\(weekday(d)), \(shortDay(d)) is \(n)." }])
        case "daysoff.refuse": if let u = SchoolDays.question(data, today: today, zone: zone) { try change { SchoolDays.refuse(u, in: &$0) } }
        case "daysoff.find": return try await findDays(q)
        case "daysoff.take":
            let ids = Set(q.texts("ids").compactMap(UUID.init(uuidString:))), days = foundDays.filter { ids.contains($0.id) }, link = foundLink; guard !days.isEmpty else { throw StoreError("Nothing was chosen.") }
            try change(days.count == 1 ? "Added 1 day" : "Added \(days.count) from your school") { d in
                let made = SchoolCalendar.apply(days, replacing: d.preferences.schoolCalendar?.made ?? [], in: &d, zone: self.zone); d.preferences.schoolCalendar = SchoolCalendarLink(url: link, made: made, at: self.now)
            }
            foundDays = []
        default: throw StoreError("Nexus does not know “\(what.prefix(40))”.")
        }
        return [:]
    }

    private func saveBlock(_ q: Ask) throws {
        try edit("Saved") { t in
            guard let i = t.templates.firstIndex(where: { $0.id == q.id("day") }) else { throw StoreError("This day is no longer here.") }
            let day = t.templates[i], old = day.blocks.first { $0.id == q.id("id") }, slot = day.nextSlot(minutes: 50, gap: 5)
            var b = old ?? TimetableBlock(label: "Period \(day.blocks.filter { $0.kind == .classPeriod }.count + 1)", startMinute: slot?.start ?? 480, endMinute: slot?.end ?? 530)
            if let k = q.text("kind").flatMap(BlockKind.init(rawValue:)) { b.kind = k; if k != .classPeriod { b.classID = nil; b.period = nil } }
            if let s = q.text("label")?.trimmingCharacters(in: .whitespaces) { b.label = s.isEmpty ? (b.kind == .classPeriod ? b.label : b.kind.label) : String(s.prefix(60)) }
            if let a = q.int("start") { b.startMinute = a }; if let z = q.int("end") { b.endMinute = z }
            guard b.startMinute >= 0, b.endMinute <= 1440, b.startMinute < b.endMinute else { throw StoreError("It ends before it begins.") }
            // A period that is taught on several days is the same class on all of them, unless this day has its own.
            if q.has("class") { let c = q.id("class"); if let p = t.periods.firstIndex(where: { $0.label.caseInsensitiveCompare(b.period ?? "") == .orderedSame }), q.flag("onlyHere") != true { t.periods[p].classID = c; b.classID = nil } else { b.classID = c } }
            if let j = t.templates[i].blocks.firstIndex(where: { $0.id == b.id }) { t.templates[i].blocks[j] = b } else { t.templates[i].blocks.append(b) }
            t.templates[i].blocks.sort { $0.startMinute < $1.startMinute }
        }
    }
    private func scheduleView() -> Answer {
        let offers: [Answer] = presets?.all.map { ["id": $0.id, "name": $0.name] } ?? []
        guard let t = timetable else { return ["presets": offers, "kinds": Timetable.Starter.allCases.map { ["id": $0.rawValue, "name": $0.label] }] }
        let now = TimetableEngine.day(today, in: data.timetables, zone: zone)
        func block(_ b: TimetableBlock, _ all: [TimetableBlock]) -> Answer {
            let c = t.schoolClass(b.classID ?? t.period(b.period)?.classID), clash = all.first { $0.id != b.id && $0.startMinute < b.endMinute && b.startMinute < $0.endMinute }
            return answer(["id": b.id.uuidString, "label": b.label, "kind": b.kind.rawValue, "kindName": b.kind.label, "start": b.startMinute, "end": b.endMinute, "times": "\(time(b.startMinute)) – \(time(b.endMinute))", "period": b.period, "class": c?.id.uuidString, "className": c?.name, "color": c.map { ink($0.colorHex) }, "room": c?.room,
                           "clash": clash.map { "Overlaps with " + (t.schoolClass($0.classID ?? t.period($0.period)?.classID)?.name ?? $0.label) }])
        }
        return answer(["presets": offers, "table": answer(["id": t.id.uuidString, "name": t.name, "start": t.start.description, "end": t.end?.description, "term": t.end.map { span(t.start, $0) } ?? "From \(shortDay(t.start))", "rotates": t.pattern == .rotation && t.rotationDays.count > 1,
                       "rotation": t.rotationDays.map(\.label), "todayIs": now.label,
                       "kinds": BlockKind.allCases.filter { $0 != .passing }.map { ["id": $0.rawValue, "name": $0.label] },
                       "days": t.templates.map { d in ["id": d.id.uuidString, "name": d.name, "blocks": d.sortedBlocks.map { block($0, d.blocks) }] as Answer },
                       "classes": t.classes.map { c in answer(["id": c.id.uuidString, "name": c.name, "room": c.room, "teacher": c.teacher, "color": c.colorHex, "ink": ink(c.colorHex), "course": c.courseID?.uuidString]) }]),
                       "courses": courses.map { ["id": $0.id.uuidString, "name": name($0)] }])
    }

    // MARK: Days off

    private func draft(_ q: Ask) throws -> SchoolDayDraft {
        guard let a = q.day("from") else { throw StoreError("Choose a day.") }; let b = max(a, q.day("to") ?? a)
        var d = SchoolDayDraft(name: q.text("name") ?? "", from: a, to: b)
        switch q.text("kind") { case "short": d.kind = .short; case "other": d.kind = .other; default: d.kind = .off }
        d.late = q.flag("late") ?? false; if let m = q.int("minute"), (0..<1440).contains(m) { d.minute = m }; d.squeezed = q.flag("squeezed") ?? true; d.shape = q.id("shape"); d.waits = q.flag("waits"); return d
    }
    private func daysOffView() -> Answer {
        let ahead = SchoolDays.ahead(data, from: today, zone: zone), taken = Set(ahead.map { $0.name.lowercased() }), t = timetable, question = SchoolDays.question(data, today: today, zone: zone)
        func usual(_ u: SchoolDays.Usual) -> Answer { ["name": u.name, "from": u.start.description, "to": u.end.description, "words": span(u.start, u.end)] }
        return answer(["ahead": ahead.map { s -> Answer in let n = today.days(until: s.start); return ["name": s.name, "closed": s.kind == .closed, "words": span(s.start, s.end), "count": n <= 0 ? "Now" : n == 1 ? "Tomorrow" : "in \(n) days", "ids": s.exceptions.map(\.uuidString)] },
                       "usual": SchoolDays.usual(from: today).filter { !taken.contains($0.name.lowercased()) }.map(usual), "question": question.map(usual), "hasTimes": t != nil, "rotates": t.map { $0.pattern == .rotation && $0.rotationLength > 1 } ?? false, "waits": t.map { $0.defaultClosure == .pause } ?? true,
                       "shapes": t?.templates.map { ["id": $0.id.uuidString, "name": $0.name] } ?? [], "link": data.preferences.schoolCalendar?.url])
    }
    /// A calendar the school publishes, read once and looked through: only what changes the school day is offered, and only what is ticked goes in.
    private func findDays(_ q: Ask) async throws -> Answer {
        let text: String, link: String?
        if q.has("path") { text = String(decoding: try BoundedFile.read(try file(q), limit: 5_000_000), as: UTF8.self); link = nil }
        else { guard let l = q.text("link"), let u = FeedFetcher.normalize(l) else { throw StoreError("That is not a calendar link.") }; let whose = book.currentID; text = try await (feedFetch ?? { try await FeedFetcher.fetch($0) })(u); guard whose == book.currentID else { throw StoreError("Another account was opened.") }; link = l }
        foundDays = SchoolCalendar.days(try ICalParser.parse(text, now: now, localZone: zone), zone: zone, from: today); foundLink = link
        return ["days": foundDays.map { d -> Answer in
            @CoreActor func at(_ m: Int?) -> String { m.map { " at " + time($0) } ?? "" }
            let what = switch d.kind { case .closed: "No school"; case .leavesEarly(let m): "Ends early" + at(m); case .startsLate(let m): "Starts late" + at(m); case .exams: "Exams" }
            return ["id": d.id.uuidString, "name": d.name, "words": span(d.start, d.end) + " · " + what, "sure": d.isSure]
        }]
    }
}
