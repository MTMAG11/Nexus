import Foundation

/// The one sentence a day opens with, the same as the extension's (`src/ui/voice.js`): made from what Schoology has shown and what the student marked done.
/// Nothing is guessed, nobody is praised or scolded.
public enum DayVoice {
    public struct Facts: Equatable, Sendable {
        public var known = false, late = 0, today = 0, tomorrow = 0, week = 0, doneToday = false
        public init(known: Bool = false, late: Int = 0, today: Int = 0, tomorrow: Int = 0, week: Int = 0, doneToday: Bool = false) { self.known = known; self.late = late; self.today = today; self.tomorrow = tomorrow; self.week = week; self.doneToday = doneToday }
        /// Counted from everything that can be listed. What was handed in or ticked asks nothing any more.
        public init(_ items: [WorkEntry], today day: LocalDate) {
            known = !items.isEmpty
            for i in items {
                if i.isDone || i.isSettled { if i.day == day { doneToday = true }; continue }
                if i.isOverdue { late += 1; continue }
                switch i.day.map({ day.days(until: $0) }) { case 0: today += 1; case 1: tomorrow += 1; case .some(2..<7): week += 1; default: break }
            }
        }
    }
    private static let words = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
    static func things(_ n: Int) -> String { "\(n < words.count ? words[n] : String(n)) \(n == 1 ? "thing" : "things")" }
    public static func headline(_ f: Facts) -> String {
        if !f.known { return "Your week will appear here." }
        if f.today > 0 { return f.today == 1 ? "One thing today, then you’re free." : "\(things(f.today)) due today." }
        if f.late > 0 { return "\(things(f.late)) to catch up on." }
        if f.tomorrow > 0 { return "\(f.doneToday ? "Today is done." : "Today is clear.") \(things(f.tomorrow)) for tomorrow." }
        if f.week > 0 { return "\(f.doneToday ? "Today is done." : "Nothing due today.") \(things(f.week)) later this week." }
        return f.doneToday ? "You’re done for the week." : "Nothing due this week."
    }
}
