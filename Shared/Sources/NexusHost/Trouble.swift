import Foundation
import NexusCore

// What a tester can add to "something went wrong". Only what this file writes down, all of it numbers, yes and no, and words of Nexus's own: no name, school, address, title, note,
// grade, account, folder or server. The program shows the whole text before anybody sends it, and nothing sends it by itself.
extension Engine {
    /// `app` and `system` come from the program: its version, and the system's.
    func trouble(_ q: Ask) -> Answer {
        func word(_ s: String?, _ n: Int = 80) -> String { String((s ?? "?").filter { $0.isASCII && ($0.isLetter || $0.isNumber || " .,:()-_/+".contains($0)) }.prefix(n)) }
        func yes(_ b: Bool) -> String { b ? "yes" : "no" }
        func ago(_ d: Date?) -> String { guard let d else { return "never" }; let m = Int(now.timeIntervalSince(d) / 60); return m < 0 ? "in the future" : m < 120 ? "\(m) min ago" : m < 2880 ? "\(m / 60) h ago" : "\(m / 1440) days ago" }
        let d = data, a = book.current; var l = ["Nexus \(word(q.text("app")))", "System: \(word(q.text("system")))"]
        l.append("Accounts: \(book.accounts.count), this one: \(a.map { "\($0.kind)" } ?? "none")")
        l.append("Kept: \(d.courses.count) courses, \(d.assignments.count) assignments, \(d.tasks.count) tasks, \(d.events.count) events, \(d.notes.count) notes, \(d.projects.count) projects, \(d.timetables.count) timetables")
        l.append("Data version: \(Store.currentSchemaVersion), size: \(((home.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.appendingPathComponent("nexus.sqlite").path) }?[.size] as? NSNumber)?.intValue ?? 0) / 1024) KB")
        let p = room.problem ?? room.feedProblem, kind = p.map { x in switch x { case .signedOut: "signed out"; case .offline: "offline"; case .otherAccount: "another account"; case .failed: "could not be read" } }
        l.append("Schoology: signed in \(yes(signedIn)), calendar link \(yes(a?.usesFeed == true)), linked \(yes(d.syncLink != nil)), read \(ago(room.lastRead)), unfinished \(yes(room.isUnfinished)), problem: \(kind ?? "none"), grades failed \(yes(room.gradesFailed))")
        l.append("Sharing: \(a?.folder.map { $0.hasPrefix("http") ? "server" : "folder" } ?? "off"), last \(ago(a?.last)), other devices \(report?.devices ?? 0), unreadable files \((report?.damaged ?? 0) + (report?.foreign ?? 0)), newer \(report?.newer ?? 0), problem \(yes(sharingProblem != nil))")
        l.append("Theme: \(lookKind), time zone: \(word(zone.identifier)), clock: \(locale.identifier.filter { $0.isLetter || $0 == "_" || $0 == "-" }.prefix(12))")
        if !refusals.isEmpty { l.append("Refused: " + refusals.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) }
        if let more = q.o["more"] as? [String] { l += more.prefix(12).map { word($0, 160) } }
        return ["text": l.joined(separator: "\n")]
    }
    /// A theme somebody made has a name they gave it.
    private var lookKind: String { let t = theme(nil); return Themes.builtin.contains { $0.id == t.id } ? t.id : "own" }
}
