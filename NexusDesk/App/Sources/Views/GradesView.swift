import SwiftUI
import NexusCore

/// The extension's own sums, so Desk's GPA is the extension's to the hundredth. Asked again only when something in it changed.
@MainActor enum DeskGPA {
    private static let math: GradeMath? = {
        let t = ["util", "grades", "gpa"].compactMap { Bundle.main.url(forResource: $0, withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
        return t.count == 3 ? GradeMath(t) : nil
    }()
    private static var last: (key: String, value: GradeMath.GPA?)?
    static let letters = math?.gpa([])?.letters ?? []
    static func of(_ rows: [GradeMath.Row]) -> GradeMath.GPA? {
        let key = rows.map { "\($0.id)|\($0.letter)|\($0.level)|\($0.credits)|\($0.counts)" }.joined(separator: "\n")
        if let last, last.key == key { return last.value }
        let v = math?.gpa(rows); last = (key, v); return v
    }
}

/// The eye: covers every grade in Nexus Desk until it is pressed again. For who can see the screen; what is read, kept and shared stays as it is.
struct GradeEye: View {
    @Environment(AppModel.self) private var model
    var words = true
    var body: some View {
        let t = model.gradesHidden ? "Show Grades" : "Hide Grades"
        Button { model.gradesHidden.toggle() } label: {
            if words { Label(t, systemImage: model.gradesHidden ? "eye.slash" : "eye") } else { Image(systemName: model.gradesHidden ? "eye.slash" : "eye").frame(width: 22, height: 22).contentShape(Rectangle()) }
        }
        .buttonStyle(.borderless).help(t).accessibilityLabel(t)
    }
}

/// Where every course stands, what it comes to, and what another letter would make of it. Trying a letter changes nothing that is kept.
struct GradesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var tried: [UUID: String] = [:]
    @State private var counting: UUID?

    private func setup(_ c: Course) -> GPACourse { model.data.preferences.gpa?[c.id.uuidString] ?? GPACourse() }
    private func set(_ c: Course, _ body: @escaping (inout GPACourse) -> Void) {
        model.edit { d in
            var all = d.preferences.gpa ?? [:], x = all[c.id.uuidString] ?? GPACourse(); body(&x)
            all[c.id.uuidString] = x == GPACourse() ? nil : x; d.preferences.gpa = all.isEmpty ? nil : all
        }
    }

    var body: some View {
        let _ = model.gradesRevision
        let courses = model.sidebarCourses, grades = Dictionary(uniqueKeysWithValues: courses.compactMap { c in model.grade(for: c).map { (c.id, $0) } })
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: "Grades") { if !grades.isEmpty { GradeEye() } }
                Group {
                    if grades.isEmpty {
                        DeskEmpty(icon: "chart.xyaxis.line", title: "No grades here yet", detail: "In the extension: Settings, Nexus Desk, Share my grades. Or share them from Nexus on your iPhone.")
                    } else if model.gradesHidden {
                        DeskEmpty(icon: "eye.slash", title: "Grades are hidden", detail: "Nexus still receives them and keeps their history.", action: "Show Grades") { model.gradesHidden = false }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 18) {
                                list(courses, grades).frame(minWidth: 460)
                                VStack(spacing: 18) { gpa(courses, grades); changes(courses, grades) }.frame(width: 290)
                            }
                            VStack(spacing: 18) { gpa(courses, grades); list(courses, grades); changes(courses, grades) }
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 32)
            }
        }
    }

    private func shown(_ v: Double?) -> String { v.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "–" }

    private func gpa(_ courses: [Course], _ grades: [UUID: CourseGrade]) -> some View {
        let rows = courses.map { c in let s = setup(c); return GradeMath.Row(id: c.id.uuidString, letter: tried[c.id] ?? grades[c.id]?.letter ?? "", level: s.level ?? "regular", credits: s.credits ?? 1, counts: s.leftOut != true) }
        let r = DeskGPA.of(rows), weighted = rows.contains { $0.counts && $0.level != "regular" }
        return VStack(alignment: .leading, spacing: 6) {
            SectionTitle(tried.isEmpty ? "GPA" : "What if", trailing: tried.isEmpty ? nil : "My grades", action: { withAnimation { tried = [:] } })
            Text(shown(r?.unweighted)).font(desk.figure(46)).foregroundStyle(tried.isEmpty ? desk.text : desk.accent).contentTransition(.numericText())
            if weighted { Text("\(shown(r?.weighted)) with extra points for honors and AP").font(desk.font(13)).foregroundStyle(desk.muted) }
            Text("From \(r?.counted ?? 0) \(r?.counted == 1 ? "letter" : "letters") on a 4.0 scale. Your school may count differently.").font(desk.font(12)).foregroundStyle(desk.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16)
    }

    private func list(_ courses: [Course], _ grades: [UUID: CourseGrade]) -> some View {
        VStack(spacing: 0) {
            ForEach(courses) { c in
                let g = grades[c.id], s = setup(c)
                HStack(spacing: 12) {
                    HStack(spacing: 12) {
                        CoverView(course: c, still: true).frame(width: 76, height: 44).clipShape(RoundedRectangle(cornerRadius: desk.cardRadius == 0 ? 0 : 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.courseLabel(c)).font(desk.font(14.5, .semibold, heading: true)).foregroundStyle(desk.ink(c.colorHex)).lineLimit(1)
                            if let t = under(g, s) { Text(t).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1) }
                        }
                        Spacer(minLength: 8)
                        if let g, g.series.count > 1 { Sparkline(series: g.series, color: Color(hex: c.colorHex), showsEnd: false).frame(width: 90, height: 24) }
                        if let p = g?.pct { Text(p.formatted(.number.precision(.fractionLength(0...1))) + "%").font(desk.font(13)).monospacedDigit().foregroundStyle(desk.muted).frame(width: 54, alignment: .trailing) }
                    }
                    .contentShape(Rectangle())
                    .rowAction { model.selectedCourseID = c.id; model.section = .school }
                    .accessibilityLabel("\(model.courseLabel(c)), \(g.map { $0.letter } ?? "no grade")").help("Open \(model.courseLabel(c))")
                    Menu {
                        ForEach(DeskGPA.letters, id: \.self) { x in Button(x) { withAnimation { tried[c.id] = x == g?.letter ? nil : x } } }
                    } label: {
                        let l = tried[c.id] ?? g?.letter ?? ""
                        Text(l.isEmpty ? "–" : l).font(desk.font(15, .semibold)).foregroundStyle(tried[c.id] != nil ? desk.accent : desk.text)
                    }
                    .menuStyle(.borderlessButton).fixedSize().frame(width: 52, alignment: .trailing).help("Try another grade").accessibilityLabel("Try another grade in \(model.courseLabel(c))")
                    Button { counting = c.id } label: { Image(systemName: "slider.horizontal.3").foregroundStyle(desk.muted).frame(width: 22, height: 22).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help("How it counts").accessibilityLabel("How \(model.courseLabel(c)) counts")
                        .popover(isPresented: Binding(get: { counting == c.id }, set: { if !$0 { counting = nil } }), arrowEdge: .trailing) { counts(c, s) }
                }
                .padding(.vertical, 9)
                if c.id != courses.last?.id { Divider().overlay(desk.border).padding(.leading, 88) }
            }
        }
        .deskSurface(padding: 14)
    }
    private func under(_ g: CourseGrade?, _ s: GPACourse) -> String? {
        let t = [s.leftOut == true ? "Not counted" : nil, s.level == "ap" ? "AP" : s.level == "honors" ? "Honors" : nil, s.credits.map { "\($0.formatted()) credits" }, g.map { $0.trendWords ?? "" }, g?.period].compactMap { $0 }.filter { !$0.isEmpty }
        return t.isEmpty ? nil : t.joined(separator: " · ")
    }
    private func counts(_ c: Course, _ s: GPACourse) -> some View {
        Form {
            Picker("Level", selection: Binding { s.level ?? "regular" } set: { v in set(c) { $0.level = v == "regular" ? nil : v } }) { Text("Regular").tag("regular"); Text("Honors").tag("honors"); Text("AP").tag("ap") }.pickerStyle(.segmented)
            Stepper("\((s.credits ?? 1).formatted()) \((s.credits ?? 1) == 1 ? "credit" : "credits")", value: Binding { s.credits ?? 1 } set: { v in set(c) { $0.credits = v == 1 ? nil : v } }, in: 0.25...10, step: 0.25)
            Toggle("Counts in the GPA", isOn: Binding { s.leftOut != true } set: { v in set(c) { $0.leftOut = v ? nil : true } })
        }
        .padding(16).frame(width: 290)
    }

    @ViewBuilder private func changes(_ courses: [Course], _ grades: [UUID: CourseGrade]) -> some View {
        let all = courses.flatMap { c in (grades[c.id]?.changes ?? []).map { (course: c, change: $0) } }.sorted { $0.change.at > $1.change.at }.prefix(8)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle("Latest changes")
                ForEach(Array(all.enumerated()), id: \.offset) { _, x in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Circle().fill(Color(hex: x.course.colorHex)).frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(x.change.n.isEmpty ? x.change.t.capitalized : x.change.n).font(desk.font(13, .medium)).lineLimit(1)
                            Text(x.change.line).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16)
        }
    }
}

extension CourseGrade.Change {
    /// "Graded · 88 → 92 · Dec 3"
    var line: String {
        [t.capitalized, from.isEmpty && to.isEmpty ? nil : from.isEmpty ? to : to.isEmpty ? from : "\(from) → \(to)", Date(timeIntervalSince1970: at / 1000).formatted(.dateTime.month(.abbreviated).day())].compactMap { $0 }.joined(separator: " · ")
    }
}
