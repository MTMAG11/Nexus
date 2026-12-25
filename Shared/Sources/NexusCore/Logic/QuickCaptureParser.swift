import Foundation

public struct QuickCapture: Equatable {
    public var title: String
    public var due: Date?
    public var hasTime = false
    public var priority = Priority.none
    public var projectName: String?
    public var repeats: RecurrenceRule?
    /// As typed after an @: "bio".
    public var courseName: String?
}

/// Small, predictable date phrases. Anything not recognised stays in the title.
///
/// today · tonight · tomorrow · thursday · next friday · next week · in 3 days ·
/// dec 20 · 12/20 · at 5pm · 14:30 · every day · every monday · every 2 weeks · !high · #project · @course
public enum QuickCaptureParser {
    private static let weekdays = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
                                   "sun": 1, "mon": 2, "tue": 3, "tues": 3, "wed": 4, "thu": 5, "thur": 5, "thurs": 5, "fri": 6, "sat": 7]
    private static let months = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]

    public static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> QuickCapture {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = QuickCapture(title: text)
        let today = calendar.startOfDay(for: now)
        func add(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }

        /// Removes the first match that the closure accepts, returning its value.
        func take<T>(_ pattern: String, keepCase: Bool = false, _ value: ([String]) -> T?) -> T? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
            for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let groups = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { keepCase ? String(text[$0]) : String(text[$0]).lowercased() } ?? "" }
                if let v = value(groups), let range = Range(m.range, in: text) {
                    text.replaceSubrange(range, with: " ")
                    return v
                }
            }
            return nil
        }

        if let p: Priority = take(#"(?<=^|\s)!(high|medium|med|low)\b"#, { g in
            g[1] == "high" ? .high : g[1] == "low" ? .low : .medium
        }) { result.priority = p }
        result.projectName = take(#"(?<=^|\s)#([\p{L}\p{N}_-]+)"#, keepCase: true, { g in g[1].replacingOccurrences(of: "-", with: " ") })

        result.courseName = take(#"(?<=^|\s)@([\p{L}\p{N}_-]+)"#, keepCase: true, { g in g[1].replacingOccurrences(of: "-", with: " ") })

        // Repeats. One weekday at most: "every monday and friday" stays in the title rather than losing a day.
        let unit = ["day": RecurrenceRule.Frequency.daily, "week": .weekly, "month": .monthly, "year": .yearly]
        var first: Date?
        if let r: RecurrenceRule = take(#"\b(?:every|each)\s+(?:(other)\s+|(\d{1,2})\s+)?(day|week|month|year)s?\b"#, { g in
            unit[g[3]].map { RecurrenceRule(frequency: $0, interval: g[1].isEmpty ? min(30, Int(g[2]) ?? 1) : 2) } }) { result.repeats = r }
        else if take(#"\b(?:every|each)\s+(?:weekday|school\s*day)s?\b"#, { _ in true }) != nil {
            result.repeats = RecurrenceRule(frequency: .weekdays); var d = today; while calendar.isDateInWeekend(d) { d = calendar.date(byAdding: .day, value: 1, to: d)! }; first = d }
        else if let n: Int = take(#"\b(?:every|each)\s+(monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tues|tue|wed|thurs|thur|thu|fri|sat|sun)s?\b(?!\s*(?:,|&|\+|/|and\b))"#, { g in weekdays[g[1]] }) {
            result.repeats = RecurrenceRule(frequency: .weekly); first = add((n - calendar.component(.weekday, from: today) + 7) % 7) }
        // At the end only: a "daily journal" is a journal.
        else if let r: RecurrenceRule = take(#"(?<=\S)\s+(daily|weekly|monthly)\s*[.!]?$"#, { g in RecurrenceRule(frequency: g[1] == "daily" ? .daily : g[1] == "weekly" ? .weekly : .monthly) }) { result.repeats = r }

        let lead = #"(?:\b(?:due|by|on)\s+)?"#
        var day: Date? = take(lead + #"\b(today|tonight|tomorrow|tmrw)\b"#) { g in g[1].hasPrefix("tom") || g[1] == "tmrw" ? add(1) : today }
        if day == nil { day = take(lead + #"\bnext\s+week\b"#) { _ in add(7) } }
        if day == nil {
            day = take(#"\bin\s+(\d{1,3})\s+(day|week|month)s?\b"#) { g in
                guard let n = Int(g[1]) else { return nil }
                if g[2] == "month" { return calendar.date(byAdding: .month, value: n, to: today) }
                return add(g[2] == "week" ? n * 7 : n)
            }
        }
        if day == nil {
            let names = "monday|tuesday|wednesday|thursday|friday|saturday|sunday"
            func weekday(_ name: String, next: Bool) -> Date? {
                guard let target = weekdays[name] else { return nil }
                var delta = (target - calendar.component(.weekday, from: today) + 7) % 7
                if delta == 0 { delta = 7 }
                // "next friday" skips past a Friday that is only a day or two away.
                if next && delta < 3 { delta += 7 }
                return add(delta)
            }
            // Short forms only count after due/by/on/next, so "sat" or "sun" in a title survive.
            day = take(lead + #"\b(next\s+)?\b("# + names + #")\b"#) { g in weekday(g[2], next: !g[1].isEmpty) }
                ?? take(#"\b(?:(?:due|by|on)\s+|(next)\s+)(mon|tues|tue|wed|thurs|thur|thu|fri|sat|sun)\b"#) { g in weekday(g[2], next: !g[1].isEmpty) }
        }
        func dated(_ month: Int, _ dayOfMonth: Int, _ year: Int?) -> Date? {
            var y = year ?? calendar.component(.year, from: now)
            if y < 100 { y += 2000 }
            func make(_ y: Int) -> Date? {
                let d = calendar.date(from: DateComponents(year: y, month: month, day: dayOfMonth))
                return d.flatMap { calendar.component(.day, from: $0) == dayOfMonth && calendar.component(.month, from: $0) == month ? $0 : nil }
            }
            guard let d = make(y) else { return nil }
            return year == nil && d < today ? make(y + 1) : d
        }
        if day == nil {
            day = take(lead + #"\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)(?:uary|ruary|ch|il|e|y|ust|t|tember|ober|ember)?\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b"#) { g in
                months[g[1]].flatMap { m in Int(g[2]).flatMap { dated(m, $0, nil) } }
            }
        }
        if day == nil {
            day = take(lead + #"(?<![\d/])(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?![\d/])"#) { g in
                guard let m = Int(g[1]), let d = Int(g[2]), (1...12).contains(m) else { return nil }
                return dated(m, d, Int(g[3]))
            }
        }

        let said = day != nil
        if result.repeats != nil, day == nil { day = first ?? today }
        var time: (Int, Int)? = take(#"(?:\bat\s+)?\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b"#) { g in
            guard var h = Int(g[1]), (1...12).contains(h) else { return nil }
            let m = Int(g[2]) ?? 0
            h = h % 12 + (g[3] == "pm" ? 12 : 0)
            return m < 60 ? (h, m) : nil
        }
        if time == nil {
            time = take(#"\bat\s+(\d{1,2}):(\d{2})\b"#) { g in
                guard let h = Int(g[1]), let m = Int(g[2]), h < 24, m < 60 else { return nil }
                return (h, m)
            }
        }
        if let (h, m) = time {
            var date = calendar.date(bySettingHour: h, minute: m, second: 0, of: day ?? today)!
            if !said, date < now { date = result.repeats.map { $0.next(after: date, calendar: calendar) } ?? calendar.date(byAdding: .day, value: 1, to: date)! }
            result.due = date
            result.hasTime = true
        } else {
            result.due = day.map { DueDate.dateOnly(picked: $0, device: calendar) }
        }

        var title = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " ,;-."))
        result.title = title.isEmpty ? input.trimmingCharacters(in: .whitespacesAndNewlines) : title
        return result
    }

    /// The course a line is about: the one named after an @, else one whose name has a word of the title in it, when only one has.
    public static func course(of c: QuickCapture, in data: AppData) -> Course? {
        func words(_ s: String) -> [String] { s.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let all: [(course: Course, words: [String])] = data.courses.filter { !$0.archived && $0.hidden != true }.map { ($0, words(($0.nickname ?? "") + " " + $0.name)) }
        func only(_ fits: ([String]) -> Bool) -> Course? { let m = all.filter { fits($0.words) }; return m.count == 1 ? m[0].course : nil }
        if let n = c.courseName {
            let w = words(n); guard !w.isEmpty else { return nil }
            return only { have in w.allSatisfy(have.contains) } ?? only { have in w.allSatisfy { k in have.contains { $0.hasPrefix(k) } } }
        }
        let said = Set(words(c.title))
        return only { have in
            have.contains { w in
                guard w.count >= 3, !common.contains(w), w.contains(where: \.isLetter) else { return false }
                return said.contains(w) || short[w].map(said.contains) == true
            }
        }
    }
    /// Words in many course names, and in many things to do.
    private static let common: Set<String> = ["the", "and", "for", "with", "honors", "honours", "advanced", "class", "course", "period", "per", "intro", "introduction", "general", "studies", "study", "studio", "world", "modern", "american", "united", "states", "college", "school", "high", "semester", "year", "grade", "level", "team", "club", "home", "room", "homeroom", "advisory", "lab", "design", "reading", "writing", "computer", "health", "part", "section", "new"]
    private static let short = ["biology": "bio", "chemistry": "chem", "calculus": "calc", "economics": "econ", "statistics": "stats", "literature": "lit", "trigonometry": "trig", "government": "gov", "psychology": "psych", "geometry": "geo", "history": "hist", "philosophy": "phil", "mathematics": "math"]

    @discardableResult
    public static func add(_ input: String, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> UUID? {
        guard input.nonEmpty != nil else { return nil }
        let parsed = parse(input, now: now, calendar: calendar)
        var task = TaskItem(title: parsed.title, dueDate: parsed.due, hasTime: parsed.hasTime)
        task.priority = parsed.priority; task.recurrence = parsed.repeats
        task.courseID = course(of: parsed, in: data)?.id
        task.source = .quickCapture
        if let name = parsed.projectName {
            let key = TextNormalize.key(name)
            if let project = data.projects.first(where: { TextNormalize.key($0.name) == key }) { task.projectID = project.id }
            else { task.category = name }
        }
        data.tasks.append(task)
        return task.id
    }
}

extension RecurrenceRule {
    /// "Every day", "Every 2 weeks": for the places that say it in a word or two.
    public var words: String {
        if frequency == .weekdays { return "Every weekday" }
        let one = [Frequency.daily: "day", .weekly: "week", .monthly: "month", .yearly: "year"][frequency]!
        return interval == 1 ? "Every \(one)" : "Every \(interval) \(one)s"
    }
}
