import Foundation

public struct QuickCapture: Equatable {
    public var title: String
    public var due: Date?
    public var hasTime = false
    public var priority = Priority.none
    public var projectName: String?
}

/// Small, predictable date phrases. Anything not recognised stays in the title.
///
/// today · tonight · tomorrow · thursday · next friday · next week · in 3 days ·
/// dec 20 · 12/20 · at 5pm · 14:30 · !high · #project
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
            if day == nil && date < now { date = calendar.date(byAdding: .day, value: 1, to: date)! }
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

    @discardableResult
    public static func add(_ input: String, to data: inout AppData, now: Date = Date(), calendar: Calendar = .current) -> UUID? {
        guard input.nonEmpty != nil else { return nil }
        let parsed = parse(input, now: now, calendar: calendar)
        var task = TaskItem(title: parsed.title, dueDate: parsed.due, hasTime: parsed.hasTime)
        task.priority = parsed.priority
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
