import Foundation
import NexusCore

/// What this app read of Schoology, kept the way the extension keeps it, so the extension inside this app is given it instead of asking the school for the
/// same pages again. It can always be read anew, so it is in no backup. One per account, in that account's folder.
struct Reading {
    let home: URL
    init(_ home: URL) { self.home = home }
    private var file: URL { home.appendingPathComponent("reading.json") }
    private static let most = 4_000_000
    private var kept: [String: Any] { (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }
    private static func isEmpty(_ v: Any) -> Bool { v is NSNull || (v as? String)?.isEmpty == true || (v as? [Any])?.isEmpty == true }
    private func items(_ k: [String: Any]) -> [String: [String: Any]] { k["items"] as? [String: [String: Any]] ?? [:] }
    var ids: Set<String> { Set(items(kept).keys) }
    /// How well each page was read: scanner.js, READER.
    var readBy: [String: (by: Int, description: Int)] { items(kept).mapValues { let i = $0["item"] as? [String: Any]; return (i?["readBy"] as? Int ?? 1, (i?["description"] as? String ?? "").count) } }

    /// Adds one reading. A long one comes in several rounds, and a short one says nothing of the rest, so what was there before stays.
    func add(_ whole: [String: Any], at: Double, grades: Bool) throws {
        guard var run = whole["run"] as? [String: Any] else { return }
        var k = kept, all = items(k)
        for i in run["items"] as? [[String: Any]] ?? [] { guard let id = i["schoologyId"] as? String else { continue }; var i = i; if !grades { i["grade"] = nil }
            // Seen only in a list this time: what its own page said before stays.
            if i["checkedAt"] == nil, let was = all[id]?["item"] as? [String: Any] { i = was.merging(i) { a, b in Self.isEmpty(b) ? a : b }; if !grades { i["grade"] = nil } }
            all[id] = ["at": at, "item": i] }
        func course(_ c: [String: Any]) -> String { c["id"] as? String ?? "" }
        var courses = Dictionary((k["run"] as? [String: Any])?["courses"] as? [[String: Any]] ?? [], by: course)
        for (id, c) in Dictionary(run["courses"] as? [[String: Any]] ?? [], by: course) {
            var c = c; if let was = courses[id] { c["folders"] = Array(Set((was["folders"] as? [String] ?? []) + (c["folders"] as? [String] ?? []))).sorted(); if c["complete"] as? Bool != true, was["complete"] as? Bool == true { c["complete"] = true } }
            courses[id] = c
        }
        run["items"] = nil; run["courses"] = courses.sorted { $0.key < $1.key }.map(\.value)
        k["v"] = 1; k["at"] = at; k["run"] = run
        if grades, let r = whole["report"] as? [String: Any] { k["report"] = r; k["reportAt"] = at } else if !grades { k["report"] = nil; k["reportAt"] = nil }
        k["items"] = all; var out = try JSONSerialization.data(withJSONObject: k)
        if out.count > Self.most {                                          // what was read longest ago is read again when it is wanted
            let old = all.sorted { ($0.value["at"] as? Double ?? 0) < ($1.value["at"] as? Double ?? 0) }.prefix(all.count / 2); for (id, _) in old { all[id] = nil }
            k["items"] = all; out = try JSONSerialization.data(withJSONObject: k)
        }
        try out.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); FilePermissions.restrict(file)
        var u = file, v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
    }
    /// The student has taken their word back: nothing with a score in it stays here.
    func forgetGrades() throws {
        var k = kept; guard !k.isEmpty else { return }
        k["report"] = nil; k["reportAt"] = nil; k["items"] = items(k).mapValues { x in var x = x, i = x["item"] as? [String: Any] ?? [:]; i["grade"] = nil; x["item"] = i; return x }
        try JSONSerialization.data(withJSONObject: k).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// What the extension has not had yet. `since` is the time of the last reading it filed; `lines` how much of the recorded history it has.
    func news(since: Double, lines: Int, grades: Bool) -> [String: Any] {
        let k = kept; var out: [String: Any] = ["ok": true]
        if let at = k["at"] as? Double, at > since, var run = k["run"] as? [String: Any] {
            run["items"] = items(k).values.filter { $0["at"] as? Double ?? 0 > since }.compactMap { x in var i = x["item"] as? [String: Any]; if !grades { i?["grade"] = nil }; return i }
            out["run"] = run; out["at"] = at
            if grades, let r = k["report"], let t = k["reportAt"] as? Double, t > since { out["report"] = r; out["reportAt"] = t }
        }
        if grades, let all = try? GradeHistory.read(in: home.appendingPathComponent("Grades")), all.count != lines {
            out["history"] = (all.count > lines ? Array(all.dropFirst(lines)) : all).map { r in ["c": r.course, "p": r.period, "l": r.letter, "pct": r.pct as Any? ?? NSNull(), "at": r.at] }; out["lines"] = all.count
        }
        return out
    }
}
private extension Dictionary where Key == String, Value == [String: Any] {
    init(_ all: [[String: Any]], by key: ([String: Any]) -> String) { self.init(all.map { (key($0), $0) }, uniquingKeysWith: { _, b in b }) }
}

/// What the extension inside this app keeps for itself (notes, bookmarks, its own looks and settings, grades typed in by hand), as one of its own backup
/// files. This app's backup holds it too, and a backup from Enhanced Schoology or from Nexus in a browser is put into it.
extension MobileModel {
    /// Answers what only this app can: nil when it is an ordinary request, which `BridgeHost` answers as on a Mac.
    func answerInside(_ m: [String: Any], who: SyncAccount?, home: URL) -> [String: Any]? {
        guard let type = m["type"] as? String, ["read", "reading", "consent", "cover", "backup", "restoring", "restored"].contains(type) else { return nil }
        guard let who, let a = book.current, a.school == who else { return ["ok": false, "code": "other-account", "error": "Another account is open in Nexus."] }
        let kept = ExtensionKeeping(home)
        switch type {
        case "read":
            // Asked for by hand always, by a page that opened only when it has been a while. One that is going on already is the same answer.
            if !school.isReading, m["force"] as? Bool == true || wantsReading { Task { await readSchoology() } }
            return ["ok": true, "reading": school.isReading || m["force"] as? Bool == true || wantsReading]
        case "reading":
            var out = Reading(home).news(since: m["since"] as? Double ?? 0, lines: m["lines"] as? Int ?? 0, grades: a.readsGrades); out["reading"] = school.isReading
            if let p = school.problem { out["problem"] = p == .signedOut ? "login" : "failed" }
            return out
        case "consent": if let on = m["grades"] as? Bool, on != a.readsGrades { setGrades(on) }; return ["ok": true]
        case "cover": if let on = m["on"] as? Bool, on != gradesHidden { gradesHidden = on }; return ["ok": true]
        case "backup": guard let t = m["text"] as? String, (try? kept.save(t, for: who)) != nil else { return ["ok": false] }; wantsExtensionBackup = false; return ["ok": true]
        case "restoring": guard let w = kept.waiting else { return ["ok": false] }; return ["ok": true, "text": w.text, "prefer": w.prefer, "id": w.id]
        default: if m["ok"] as? Bool == true { kept.done(m["id"] as? String ?? "") } else { kept.refused(m["id"] as? String ?? ""); notice = Notice(text: "The Schoology part of the backup could not be put back. " + (m["error"] as? String ?? "")) }; return ["ok": true]
        }
    }
}
