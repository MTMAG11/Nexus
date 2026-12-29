import Foundation

/// What Nexus can say about itself when something goes wrong: versions, counts, and how long ago. Never a name, title, address, grade, account, folder or server.
/// The program shows the whole text before anybody sends it, and nothing sends it by itself.
public enum TroubleText {
    /// Letters and figures only, cut short: whatever a program hands over cannot carry a page's text with it.
    public static func word(_ s: String?, _ n: Int = 80) -> String { String((s ?? "?").filter { $0.isASCII && ($0.isLetter || $0.isNumber || " .,:()-_/+".contains($0)) }.prefix(n)) }
    public static func yes(_ b: Bool) -> String { b ? "yes" : "no" }
    public static func ago(_ d: Date?, now: Date) -> String { guard let d else { return "never" }; let m = Int(now.timeIntervalSince(d) / 60); return m < 0 ? "in the future" : m < 120 ? "\(m) min ago" : m < 2880 ? "\(m / 60) h ago" : "\(m / 1440) days ago" }
    /// `more`: the program's own lines, already through `word` where somebody else wrote them.
    public static func make(app: String, system: String, accounts: Int, kind: String?, data d: AppData, store: URL?, more: [String]) -> String {
        let size = ((store.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path) }?[.size] as? NSNumber)?.intValue ?? 0) / 1024
        return (["Nexus \(word(app))", "System: \(word(system))", "Accounts: \(accounts), this one: \(kind ?? "none")",
                 "Kept: \(d.courses.count) courses, \(d.assignments.count) assignments, \(d.tasks.count) tasks, \(d.events.count) events, \(d.notes.count) notes, \(d.projects.count) projects, \(d.timetables.count) timetables",
                 "Data version: \(Store.currentSchemaVersion), size: \(size) KB"] + more).joined(separator: "\n")
    }
    /// A theme somebody made has a name they gave it.
    public static func theme(_ id: String?) -> String { guard let id, id != "system" else { return "automatic" }; return Themes.builtin.contains { $0.id == id } ? id : "own" }
}
