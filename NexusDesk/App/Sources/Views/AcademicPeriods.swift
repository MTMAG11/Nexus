import SwiftUI
import NexusCore

/// Academic years and the periods inside them: semesters, trimesters, quarters, or whatever your school uses.
/// Optional. A school year with one unchanged timetable never needs this.
struct AcademicPeriodsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selected: UUID?
    @State private var starter = AcademicStarter.twoSemesters
    @State private var restart = false
    @State private var name = ""
    @State private var kind = "Semester"
    @State private var from = Date()
    @State private var through = Date()
    @State private var shared = true
    @State private var restartOne = false
    @State private var confirmRemove = false
    @State private var previewDate = Date()
    @State private var yearEnd = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()

    private static let kinds = ["Semester", "Trimester", "Quarter", "Term", "Grading period", "Block"]

    private var all: [Timetable] { model.data.timetables }
    private var live: [Timetable] { all.filter { $0.archivedAt == nil } }

    private func rows() -> [(Timetable, Int)] {
        var result: [(Timetable, Int)] = []
        func add(_ t: Timetable, _ depth: Int) {
            result.append((t, depth))
            for c in t.children(in: live) where depth < 6 { add(c, depth + 1) }
        }
        let roots = live.filter { t in t.parentID == nil || !live.contains { $0.id == t.parentID } }.sorted { ($0.start, $0.name) < ($1.start, $1.name) }
        roots.forEach { add($0, 0) }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Academic Periods").deskFont(.title3, weight: .semibold)
                    Text("Years, semesters, quarters and anything else your school uses. Optional: a year with one timetable needs none of this.")
                        .deskFont(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.timetableSheet = .setup } label: { Label("New Academic Year…", systemImage: "plus") }
                    .help("Set up a timetable for another year or school")
            }.padding(14)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                list.frame(width: 330)
                Divider()
                ScrollView { detail.padding(16).frame(maxWidth: .infinity, alignment: .leading) }
            }
            Divider()
            footer
        }
        .frame(width: 900, height: 680)
        .onAppear { if selected == nil { selected = rows().first?.0.id; syncDates() } }
        .onChange(of: selected) { syncDates(); previewDate = from }
        .confirmationDialog("Remove this period?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { if let id = selected { model.deleteTimetable(id); selected = rows().first?.0.id } }
        } message: {
            Text("Its dates, class changes and special days are removed. Periods inside it keep working as complete timetables of their own. Past events and assignments are not touched. You can undo this with ⌘Z.")
        }
    }

    // MARK: List

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                if rows().isEmpty { Text("No timetable yet.").foregroundStyle(.secondary).padding() }
                ForEach(rows(), id: \.0.id) { t, depth in
                    Button { selected = t.id } label: {
                        HStack(spacing: 6) {
                            Image(systemName: depth == 0 ? "calendar" : "arrow.turn.down.right").foregroundStyle(.secondary).frame(width: 16)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.name).fontWeight(selected == t.id ? .semibold : .regular)
                                Text(summary(t)).deskFont(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if let k = t.periodKind { Text(k).deskFont(.caption2).padding(.horizontal, 5).padding(.vertical, 1).overlay(Capsule().strokeBorder(Color.secondary.opacity(0.5))) }
                        }
                        .padding(.vertical, 5).padding(.horizontal, 8)
                        .padding(.leading, CGFloat(depth) * 18)
                        .background(selected == t.id ? Theme.accent.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(selected == t.id ? Theme.accent : Color.clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected == t.id ? .isSelected : [])
                }
            }.padding(10)
        }
    }

    private func summary(_ t: Timetable) -> String {
        let dates = "\(model.date(t.start).formatted(.dateTime.month(.abbreviated).day().year())) – " + (t.end.map { model.date($0).formatted(.dateTime.month(.abbreviated).day().year()) } ?? "no end date")
        let mode: String
        if t.isInheriting { mode = t.hasOverrides ? "changes some things" : "same as \(all.first { $0.id == t.parentID }?.name ?? "parent")" }
        else { mode = t.parentID == nil ? "" : "own timetable" }
        return [dates, mode].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Detail

    @ViewBuilder private var detail: some View {
        if let s = all.first(where: { $0.id == selected }) {
            let resolved = s.resolved(in: all)
            VStack(alignment: .leading, spacing: 14) {
                EditorSection(title: s.pathName(in: all), help: explanation(s)) {
                    HStack {
                        Button("Edit \(s.name)…") { model.timetableSheet = .edit(s.id) }
                            .help("Change its name, dates, classes by period, days and rotation")
                        Button("Remove…", role: .destructive) { confirmRemove = true }
                    }
                }
                EditorSection(title: "Add periods inside \(s.name)", help: "They take their schedule and classes from \(s.name) until you change them, so there is nothing to copy.") {
                    HStack {
                        Picker("Divide into", selection: $starter) { ForEach(AcademicStarter.allCases, id: \.self) { Text($0.label).tag($0) } }
                        Button(s.end == nil ? "Set End and Divide" : "Divide") { divide(s) }.buttonStyle(.borderedProminent)
                    }
                    if s.end == nil {
                        DatePicker("\(s.name) ends", selection: $yearEnd, in: model.date(s.start.adding(days: 60))..., displayedComponents: .date)
                        Text("The periods split the dates between its start and this end evenly.").deskFont(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("Start the rotation again at its first day in each new period", isOn: $restart)
                    Text("Names and dates can be changed afterwards. Even divisions are only a starting point.").deskFont(.caption).foregroundStyle(.secondary)
                    Divider()
                    Text("Or add one yourself").deskFont(.subheadline, weight: .semibold)
                    HStack {
                        TextField("Name", text: $name, prompt: Text("Semester 1")).scheduleField()
                        TextField("Kind", text: $kind).scheduleField().frame(width: 130)
                        Menu { ForEach(Self.kinds, id: \.self) { k in Button(k) { kind = k } } } label: { Image(systemName: "chevron.down.circle") }.menuStyle(.borderlessButton).fixedSize()
                    }
                    HStack {
                        DatePicker("From", selection: $from, displayedComponents: .date)
                        DatePicker("To", selection: $through, in: from..., displayedComponents: .date)
                    }
                    Picker("Schedule", selection: $shared) {
                        Text("Same as \(s.name), changing only what I edit").tag(true)
                        Text("An independent copy of \(s.name)").tag(false)
                    }.pickerStyle(.radioGroup)
                    if resolved.pattern == .rotation {
                        Toggle("Start the rotation again at its first day", isOn: $restartOne)
                    }
                    Button("Add Period") { addOne(s) }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                preview(s, resolved)
            }
        } else {
            Text("Choose a period on the left, or set up a timetable first.").foregroundStyle(.secondary)
        }
    }

    private func explanation(_ s: Timetable) -> String {
        let kids = s.children(in: live).count
        if s.isInheriting { return "Takes its schedule, periods and classes from \(all.first { $0.id == s.parentID }?.name ?? "its parent"). Anything you change in it applies to it only." }
        if kids > 0 { return "Changes here also reach the \(kids) period\(kids == 1 ? "" : "s") inside it that have not changed the same thing." }
        return "A complete timetable. Add periods inside it only if your school divides the year."
    }

    /// Gives the period an end date if it has none, then adds the periods inside it, in one undoable step.
    private func divide(_ s: Timetable) {
        var parent = s
        if parent.end == nil { parent.end = model.localDate(yearEnd) }
        let inside = starter.periods(in: parent, restartRotation: restart)
        guard !inside.isEmpty else { return }
        model.perform("Divide Academic Period", announce: "Added \(inside.count) academic period\(inside.count == 1 ? "" : "s")") { d in
            if let i = d.timetables.firstIndex(where: { $0.id == s.id }) { d.timetables[i].end = parent.end }
            d.timetables += inside
        }
        selected = inside.first?.id
    }

    private func addOne(_ s: Timetable) {
        let start = model.localDate(from), end = model.localDate(through)
        let trimmedKind = kind.trimmingCharacters(in: .whitespaces)
        var made: Timetable
        if shared {
            made = s.subperiod(name: name, kind: trimmedKind.isEmpty ? nil : trimmedKind, start: start, end: end, restartRotation: restartOne)
        } else {
            made = s.detachedCopy(in: all, name: name, start: start, end: end, parentID: s.id)
            made.periodKind = trimmedKind.isEmpty ? nil : trimmedKind
            if restartOne, made.pattern == .rotation { made.anchors = [RotationAnchor(date: start, position: 0)] }
        }
        model.addAcademicPeriods([made], "Add Academic Period")
        selected = made.id
        name = ""
    }

    private func syncDates() {
        guard let s = all.first(where: { $0.id == selected }) else { return }
        from = model.date(s.start)
        through = model.date(s.end ?? s.start.adding(days: 120))
    }

    /// What a chosen date shows once this period applies, so a change can be checked before it is relied on.
    private func preview(_ s: Timetable, _ resolved: Timetable) -> some View {
        let day = firstSchoolDay(from: model.localDate(previewDate), in: s)
        let shown = TimetableEngine.day(day, in: all, zone: model.schoolZone)
        let active = TimetableEngine.active(on: day, in: all)
        return EditorSection(title: "Preview") {
            DatePicker("Date", selection: $previewDate, in: model.date(s.start)...model.date(s.end ?? s.start.adding(days: 366)), displayedComponents: .date)
            if let active {
                Text("\(model.date(day).formatted(.dateTime.weekday(.wide).month().day())) uses " + active.pathName(in: all) + (shown.label.map { " · \($0)" } ?? ""))
                    .deskFont(.callout, weight: .medium)
            }
            if shown.blocks.isEmpty { Text("Nothing is scheduled on this date.").foregroundStyle(.secondary) }
            ForEach(shown.blocks) { b in
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: b.colorHex)).frame(width: 8, height: 8)
                    Text("\(model.schoolTime(b.start))").monospacedDigit().foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
                    Text(b.title)
                    if let p = b.periodName, b.isClass { Text(p).deskFont(.caption).foregroundStyle(.secondary) }
                }.deskFont(.callout)
            }
        }
    }

    private func firstSchoolDay(from day: LocalDate, in s: Timetable) -> LocalDate {
        var d = day
        for _ in 0..<10 where !s.resolved(in: all).isSchoolDay(d) { d = d.adding(days: 1) }
        return d
    }

    private var footer: some View {
        let problems = Timetable.academicProblems(all)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(problems.prefix(3).enumerated()), id: \.offset) { _, p in
                    Label(p.message, systemImage: p.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .deskFont(.caption).foregroundStyle(p.isError ? Color.red : Theme.warm)
                }
            }
            Spacer()
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
        }.padding(12)
    }
}
