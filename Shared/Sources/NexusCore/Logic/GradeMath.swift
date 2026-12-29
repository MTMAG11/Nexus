import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

/// The extension's own sums (gpa.js, whatif.js and what they need), run as they are, so every Nexus gives the same figure. The program hands over the files' text.
public struct GradeMath: Sendable {
    /// In this order.
    public static let files = ["util", "grades", "gpa", "gradebook", "report", "whatif"]
    private let script: String
    public init(_ scripts: [String]) { script = scripts.joined(separator: "\n;\n") + "\n;\n" + Self.own }
    private func run(_ name: String, _ o: Any) -> [String: Any]? {
        guard let c = JSContext(), let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        c.evaluateScript(script)
        guard let f = c.objectForKeyedSubscript(name), let v = f.call(withArguments: [String(decoding: d, as: UTF8.self), 0.0, 0.0]), v.isString, let t = v.toString() else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any]
    }
    public struct Row { public var id: String, letter: String, level: String, credits: Double, counts: Bool; public init(id: String, letter: String, level: String, credits: Double, counts: Bool) { self.id = id; self.letter = letter; self.level = level; self.credits = credits; self.counts = counts } }
    public struct GPA: Equatable { public var weighted: Double?; public var unweighted: Double?; public var counted: Int; public var letters: [String] }
    public func gpa(_ rows: [Row]) -> GPA? {
        guard let r = run("nexusGPA", rows.map { ["id": $0.id, "letter": $0.letter, "level": $0.level, "credits": $0.credits, "include": $0.counts] as [String: Any] }) else { return nil }
        return GPA(weighted: (r["weighted"] as? NSNumber)?.doubleValue, unweighted: (r["unweighted"] as? NSNumber)?.doubleValue, counted: (r["counted"] as? NSNumber)?.intValue ?? 0, letters: r["letters"] as? [String] ?? [])
    }
    /// `course` as course.js reports it, `entries` by the item's number: a score, and what it is out of when the report does not say.
    public func whatIf(course: [String: Any], entries: [String: Any]) -> (before: Double?, percent: Double?, letter: String?)? {
        guard let o = run("nexusTry", ["course": course, "entries": entries]) else { return nil }
        // Several periods without weights: how the school makes one grade of them is not known, so the newest with work in it answers.
        let one = o["overall"] as? [String: Any] ?? (o["periods"] as? [[String: Any]])?.last { (($0["now"] as? [String: Any])?["percent"] as? NSNumber) != nil }
        guard let then = one?["then"] as? [String: Any] else { return nil }
        return (((one?["now"] as? [String: Any])?["percent"] as? NSNumber)?.doubleValue, (then["percent"] as? NSNumber)?.doubleValue, then["letter"] as? String)
    }
    private static let own = """
    function nexusTry(json) { const a = JSON.parse(json), ps = a.course.periods.filter((p) => a.course.periods.length === 1 || NexusReport.NAMED(p) || p.items.length);
      const e = NexusWhatIf.evaluate(ps.map((p) => ({ id: p.id, name: p.name, weight: typeof p.weight === 'number' ? p.weight : null, base: NexusWhatIf.baseOf(nexusFill(p), {}) })), a.entries);
      const out = (r) => r ? { percent: r.percent ?? null, letter: r.letter ?? null } : null;
      return JSON.stringify({ overall: e.overall && { now: out(e.overall.baseline), then: out(e.overall.result) }, periods: e.periods.map((p) => ({ id: p.id, now: out(p.baseline), then: out(p.result) })), needsMax: e.needsMax }); }
    function nexusFill(p) { const i = (x) => ({ ...x, max: x.max ?? null, score: x.score ?? null, letter: x.letter || '', percentShown: x.percentShown || '', exception: x.exception || '' }), g = (x) => ({ percent: x.percent ?? null, letter: x.letter || '' });
      return { ...p, grade: g(p.grade), items: p.items.map(i), categories: p.categories.map((c) => ({ ...c, grade: g(c.grade), items: c.items.map(i) })) }; }
    function nexusGPA(json) { const r = NexusGPA.calculate(JSON.parse(json), {}) || {}; return JSON.stringify({ weighted: r.weighted ?? null, unweighted: r.unweighted ?? null, counted: r.counted ?? 0, letters: NexusGPA.STANDARD_SCALE.map((x) => x.letter) }); }
    """
}

/// Schools whose days, bells and dates the extension knows (timetable.js), made there and read here, so no list of schools is kept twice.
public struct SchoolPresets: Sendable {
    private let script: String
    public init(_ timetable: String) {
        // The script asks the browser for random numbers; here the core gives them.
        script = "globalThis.crypto = { getRandomValues: (a) => { for (let i = 0; i < a.length; i++) a[i] = Math.floor(Math.random() * 256); return a; } };\n" + timetable + "\n;function nexusPreset(json) { const a = JSON.parse(json); return JSON.stringify(a.id ? { made: NexusTimetable.fromPreset(a.id, a.today, null) } : { all: NexusTimetable.PRESETS.map((p) => ({ id: p.id, name: p.name })) }); }"
    }
    private func run(_ o: [String: String]) -> [String: Any]? {
        guard let c = JSContext(), let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        c.evaluateScript(script)
        guard let f = c.objectForKeyedSubscript("nexusPreset"), let v = f.call(withArguments: [String(decoding: d, as: UTF8.self), 0.0, 0.0]), v.isString, let t = v.toString() else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any]
    }
    public var all: [(id: String, name: String)] { (run([:])?["all"] as? [[String: String]] ?? []).compactMap { p in p["id"].flatMap { i in p["name"].map { (i, $0) } } } }
    public func make(_ id: String, today: LocalDate) -> Timetable? {
        guard let o = run(["id": id, "today": today.description])?["made"] as? [String: Any], let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return try? JSONDecoder().decode(Timetable.self, from: d)
    }
}
