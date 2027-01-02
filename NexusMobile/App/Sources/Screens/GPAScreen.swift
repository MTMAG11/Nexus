import SwiftUI
import JavaScriptCore
import NexusCore

/// The extension's own GPA sums (gpa.js), run as they are, so both products always give the same figure.
enum GPAEngine {
    struct Row { var id: String, letter: String, level: String, credits: Double, counts: Bool }
    struct Result: Equatable { var weighted: Double?; var unweighted: Double?; var counted: Int }
    private static let engine: JSValue? = {
        guard let c = JSContext(), let u = Bundle.main.url(forResource: "gpa", withExtension: "js"), let s = try? String(contentsOf: u, encoding: .utf8) else { return nil }
        c.evaluateScript(s); return c.objectForKeyedSubscript("NexusGPA")
    }()
    static var letters: [String] { (engine?.objectForKeyedSubscript("STANDARD_SCALE")?.toArray() as? [[String: Any]])?.compactMap { $0["letter"] as? String } ?? [] }
    static func calculate(_ rows: [Row]) -> Result? {
        guard let r = engine?.invokeMethod("calculate", withArguments: [rows.map { ["id": $0.id, "letter": $0.letter, "level": $0.level, "credits": $0.credits, "include": $0.counts] as [String: Any] }, [:]]), r.isObject else { return nil }
        func n(_ k: String) -> Double? { let v = r.objectForKeyedSubscript(k); return v?.isNumber == true ? v?.toDouble() : nil }
        return Result(weighted: n("weighted"), unweighted: n("unweighted"), counted: Int(n("counted") ?? 0))
    }
}

/// What the letters on record come to, and what other letters would. Trying a letter changes nothing that is kept.
struct GPAScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var tried: [UUID: String] = [:]
    @State private var open: UUID?
    private func setup(_ c: Course) -> GPACourse { model.data.preferences.gpa?[c.id.uuidString] ?? GPACourse() }
    private func set(_ c: Course, _ body: @escaping (inout GPACourse) -> Void) { model.change { d in var g = d.preferences.gpa ?? [:], x = g[c.id.uuidString] ?? GPACourse(); body(&x); g[c.id.uuidString] = x == GPACourse() ? nil : x; d.preferences.gpa = g.isEmpty ? nil : g } }
    private func letter(_ c: Course) -> String { tried[c.id] ?? model.grade(c)?.letter ?? "" }
    var body: some View {
        let rows = model.courses.map { c in let s = setup(c); return GPAEngine.Row(id: c.id.uuidString, letter: letter(c), level: s.level ?? "regular", credits: s.credits ?? 1, counts: s.leftOut != true) }, r = GPAEngine.calculate(rows)
        let weighted = rows.contains { $0.level != "regular" }
        ScrollView {
            if model.gradesHidden { GradesCovered() } else {
            VStack(alignment: .leading, spacing: 16) {
                PageHead(name: "Grades", fact: tried.isEmpty ? "From Schoology" : "What if, only on this page")
                Panel {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tried.isEmpty ? "GPA" : "What if").font(.subheadline.weight(.semibold)).foregroundStyle(tried.isEmpty ? look.quiet : look.warning)
                        Text(shown(r?.unweighted)).font(look.title(.largeTitle, weight: 300)).fontDesign(nil).monospacedDigit().accessibilityIdentifier("gpa")
                        if weighted { Text("\(shown(r?.weighted)) with extra points for honors and AP").foregroundStyle(look.quiet) }
                        Text(r?.counted == 0 ? "No letter grades yet. Pick a letter below to try one." : "From \(r?.counted ?? 0) \(r?.counted == 1 ? "letter" : "letters") on a 4.0 scale. Your school may count differently.").font(.footnote).foregroundStyle(look.quiet)
                        if !tried.isEmpty { Button("Back to my grades") { withAnimation { tried = [:] } }.foregroundStyle(look.accent).frame(minHeight: 44) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 12, alignment: .top)], spacing: 10) { ForEach(model.courses) { c in Panel(padding: 0) { row(c) } } }
            }.padding(16).frame(maxWidth: 1100).frame(maxWidth: .infinity)
            }
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { GradeEye().foregroundStyle(look.ink) } }
        .overlay { if model.courses.isEmpty { EmptyNote(symbol: "books.vertical", title: "No courses yet", text: "They appear once Schoology has been read.") } }
        .screen(look).named("Grades", showsInBar: false)
    }
    @ViewBuilder private func row(_ c: Course) -> some View {
        let s = setup(c), l = letter(c)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { withAnimation(.snappy) { open = open == c.id ? nil : c.id } } label: {
                    HStack(spacing: 12) { CourseArt(course: c).frame(width: 60, height: 42).clipShape(RoundedRectangle(cornerRadius: min(9, look.corner), style: .continuous)); VStack(alignment: .leading, spacing: 1) { Text(c.nickname ?? c.name).fontWeight(.medium).lineLimit(1).foregroundStyle(s.leftOut == true ? look.quiet : look.text(c.colorHex)); let d = [model.grade(c)?.pct.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" }, detail(s)].compactMap { $0 }.joined(separator: " · "); if !d.isEmpty { Text(d).font(.footnote).monospacedDigit().foregroundStyle(look.quiet) } }; Spacer() }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("How it counts")
                Menu {
                    ForEach(GPAEngine.letters, id: \.self) { x in Button(x) { withAnimation { tried[c.id] = x == model.grade(c)?.letter ? nil : x } } }
                } label: { Text(l.isEmpty ? "None" : l).fontWeight(.semibold).foregroundStyle(tried[c.id] != nil ? look.warning : l.isEmpty ? look.quiet : look.accent).frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Try another grade in \(c.nickname ?? c.name), now \(l.isEmpty ? "none" : l)").accessibilityIdentifier("try-\(c.name)")
            }.frame(minHeight: 62)
            if open == c.id {
                VStack(spacing: 10) {
                    Picker("Level", selection: Binding { s.level ?? "regular" } set: { v in set(c) { $0.level = v == "regular" ? nil : v } }) { Text("Regular").tag("regular"); Text("Honors").tag("honors"); Text("AP").tag("ap") }.pickerStyle(.segmented)
                    Stepper("\((s.credits ?? 1).formatted()) \((s.credits ?? 1) == 1 ? "credit" : "credits")", value: Binding { s.credits ?? 1 } set: { v in set(c) { $0.credits = v == 1 ? nil : v } }, in: 0.25...10, step: 0.25)
                    Toggle("Counts", isOn: Binding { s.leftOut != true } set: { v in set(c) { $0.leftOut = v ? nil : true } })
                }.padding(.bottom, 12)
            }
        }.padding(.leading, 10).padding(.trailing, 12)
    }
    private func detail(_ s: GPACourse) -> String? { let t = [s.leftOut == true ? "Not counted" : nil, s.level == "ap" ? "AP" : s.level == "honors" ? "Honors" : nil, s.credits.map { "\($0.formatted()) credits" }].compactMap { $0 }; return t.isEmpty ? nil : t.joined(separator: " · ") }
    private func shown(_ v: Double?) -> String { v.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "None yet" }
}
