import SwiftUI
import UniformTypeIdentifiers
import NexusCore

/// Breaks, holidays, short days and exams: what lies ahead on the left, one being added on the right. The rules are NexusCore's (`SchoolDays`).
struct SchoolDaysSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.dismiss) private var dismiss
    @State var draft: SchoolDayDraft
    @State private var fromSchool = false
    @State private var address = ""
    @State private var found: [SchoolCalendarDay]?
    @State private var chosen = Set<UUID>()
    @State private var problem: String?
    @State private var reading = false
    @State private var picking = false

    var body: some View {
        let ahead = SchoolDays.ahead(model.data, from: model.schoolToday, zone: model.schoolZone)
        VStack(spacing: 0) {
            HStack { Text("Breaks and Days Off").deskFont(.title3, weight: .semibold); Spacer() }.padding(14)
            Divider()
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        if ahead.isEmpty { Text("Nothing ahead").foregroundStyle(.secondary).padding(10) }
                        ForEach(ahead) { d in row(d) }
                    }.padding(10)
                }.frame(width: 300)
                Divider()
                ScrollView { VStack(alignment: .leading, spacing: 14) { if fromSchool { school } else { form(taken: Set(ahead.map { $0.name.lowercased() })) } }.padding(16).frame(maxWidth: .infinity, alignment: .leading) }
            }
            Divider()
            HStack {
                Button(fromSchool ? "Add One Yourself" : "From Your School’s Calendar…") { fromSchool.toggle(); problem = nil }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                if fromSchool {
                    if found == nil { Button("Find") { read() }.disabled(address.isEmpty || reading).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }
                    else { Button("Add \(chosen.count)") { addFound() }.disabled(chosen.isEmpty).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }
                } else { Button("Add") { add() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }
            }.padding(12)
        }
        .frame(width: 820, height: 520)
        .onAppear { address = model.data.preferences.schoolCalendar?.url ?? "" }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.calendarEvent]) { r in
            guard case .success(let u) = r else { return }
            do { address = ""; try show(String(decoding: BoundedFile.read(u, limit: 5_000_000), as: UTF8.self)) } catch { problem = "That file could not be read." }
        }
    }

    private func word(_ d: LocalDate) -> String { model.date(d).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    private func span(_ a: LocalDate, _ z: LocalDate) -> String { a == z ? word(a) : "\(word(a)) – \(word(z))" }
    private func row(_ d: SpecialDays) -> some View {
        HStack(spacing: 10) {
            Image(systemName: d.kind == .closed ? "moon.zzz.fill" : "clock.fill").foregroundStyle(d.kind == .closed ? Theme.accent : Color.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) { Text(d.name); Text(span(d.start, d.end)).deskFont(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            Button { remove(d) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).help("Delete").accessibilityLabel("Delete \(d.name)")
        }
        .padding(.vertical, 6).padding(.horizontal, 8)
        .contextMenu { Button("Show in Schedule") { model.scheduleDate = model.date(d.start); model.section = .schedule; dismiss() }; Button("Delete", role: .destructive) { remove(d) } }
    }
    private func remove(_ d: SpecialDays) { model.perform("Delete \(d.name)", announce: "Deleted \(d.name). Undo with ⌘Z.") { SchoolDays.remove(d.exceptions, in: &$0) } }

    // MARK: One of your own

    private func day(_ k: WritableKeyPath<SchoolDayDraft, LocalDate>) -> Binding<Date> { Binding { model.date(draft[keyPath: k]) } set: { draft[keyPath: k] = model.localDate($0); if draft.to < draft.from { draft.to = draft.from } } }
    private var time: Binding<Date> { Binding { Calendar.current.date(bySettingHour: draft.minute / 60, minute: draft.minute % 60, second: 0, of: Date()) ?? Date() } set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); draft.minute = (c.hour ?? 0) * 60 + (c.minute ?? 0) } }
    @ViewBuilder private func form(taken: Set<String>) -> some View {
        let t = model.timetable(on: draft.from) ?? model.timetables.first
        HStack(spacing: 6) { ForEach(SchoolDays.usual(from: model.schoolToday).filter { !taken.contains($0.name.lowercased()) }) { u in Button(u.name) { draft = SchoolDayDraft(name: u.name, from: u.start, to: u.end) }.fixedSize() } }
        if t != nil { Picker("Kind", selection: $draft.kind) { ForEach(SchoolDayDraft.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden() }
        TextField("Name", text: $draft.name, prompt: Text(draft.kind == .off ? "Winter break" : draft.usualName)).scheduleField()
        HStack { DatePicker("From", selection: day(\.from), displayedComponents: .date); DatePicker("To", selection: day(\.to), in: model.date(draft.from)..., displayedComponents: .date); Spacer() }
        if draft.kind == .short {
            HStack { Picker("School", selection: $draft.late) { Text("Ends early").tag(false); Text("Starts late").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize(); DatePicker("at", selection: time, displayedComponents: .hourAndMinute); Spacer() }
            Toggle("Every class, but shorter", isOn: $draft.squeezed)
        }
        if draft.kind == .other, let t { Picker("Schedule", selection: $draft.shape) { Text("As usual").tag(UUID?.none); ForEach(t.templates) { Text($0.name).tag(UUID?.some($0.id)) } }.fixedSize() }
        if draft.kind == .off, let t, t.pattern == .rotation, t.rotationLength > 1 {
            Toggle("The rotation waits", isOn: Binding { draft.waits ?? (t.defaultClosure == .pause) } set: { draft.waits = $0 })
            if let (d, name) = draft.back(in: model.data, zone: model.schoolZone) { Text("\(model.date(d).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) is \(name).").deskFont(.callout).foregroundStyle(.secondary) }
        }
        if let problem { Text(problem).foregroundStyle(Theme.warm) }
    }
    private func add() {
        let before = model.data, d = draft, zone = model.schoolZone
        model.perform("Add \(d.usualName)", announce: "Added. Undo with ⌘Z.") { d.apply(to: &$0, zone: zone) }
        guard model.data.timetables != before.timetables || model.data.events != before.events else { problem = "There is no school on those days already."; return }
        problem = nil; draft = SchoolDayDraft(on: d.to.adding(days: 1), kind: d.kind)
    }

    // MARK: The school's calendar

    @ViewBuilder private var school: some View {
        if let found {
            if found.isEmpty { Text("That calendar has nothing ahead that changes a school day.").foregroundStyle(.secondary) }
            ForEach(found) { d in
                Toggle(isOn: Binding { chosen.contains(d.id) } set: { on in if on { chosen.insert(d.id) } else { chosen.remove(d.id) } }) {
                    VStack(alignment: .leading, spacing: 1) { Text(d.name); Text(span(d.start, d.end) + " · " + what(d.kind)).deskFont(.caption).foregroundStyle(.secondary) }
                }
            }
        } else {
            HStack { TextField("Link", text: $address, prompt: Text("webcal://…")).scheduleField().onSubmit { read() }; Button("Open File…") { picking = true } }
            Text("Look for “Subscribe” or “iCal” on your school’s website.").deskFont(.callout).foregroundStyle(.secondary)
            if reading { ProgressView().controlSize(.small) }
        }
        if let problem { Text(problem).foregroundStyle(Theme.warm) }
    }
    private func what(_ k: SchoolCalendarDay.Kind) -> String {
        switch k { case .closed: "No school"; case .leavesEarly(let m): "Ends early" + (m.map { " at " + clockText($0) } ?? ""); case .startsLate(let m): "Starts late" + (m.map { " at " + clockText($0) } ?? ""); case .exams: "Exams" }
    }
    private func read() {
        guard !reading, let url = FeedFetcher.normalize(address) else { problem = "That is not a calendar link."; return }
        reading = true; problem = nil
        Task { defer { reading = false }; do { try show(try await FeedFetcher.fetch(url)) } catch { problem = (error as? StoreError)?.localizedDescription ?? "The calendar did not answer." } }
    }
    private func show(_ text: String) throws {
        let days = SchoolCalendar.days(try ICalParser.parse(text, now: model.now, localZone: model.schoolZone), zone: model.schoolZone, from: model.schoolToday)
        found = days; chosen = Set(days.filter(\.isSure).map(\.id)); problem = nil
    }
    private func addFound() {
        let days = (found ?? []).filter { chosen.contains($0.id) }, zone = model.schoolZone, link = address.isEmpty ? nil : address, at = model.now
        model.perform("Add School Days", announce: "Added \(days.count) from your school’s calendar. Undo with ⌘Z.") { d in
            let made = SchoolCalendar.apply(days, replacing: d.preferences.schoolCalendar?.made ?? [], in: &d, zone: zone); d.preferences.schoolCalendar = SchoolCalendarLink(url: link, made: made, at: at)
        }
        fromSchool = false; found = nil
    }
}
