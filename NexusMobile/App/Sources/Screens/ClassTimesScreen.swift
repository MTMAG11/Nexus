import SwiftUI
import NexusCore
import NexusArt

extension MobileModel {
    /// The timetable in force today, or else the next one, with everything it takes from the period around it.
    var timetable: Timetable? { let all = data.timetables.filter { $0.archivedAt == nil }; return (TimetableEngine.active(on: today, in: all) ?? all.filter { $0.start > today }.min { $0.start < $1.start } ?? all.last)?.resolved(in: all) }
    func save(_ t: Timetable, _ name: String) { change(name) { d in let s = Timetable.storing(t, in: d.timetables); if let i = d.timetables.firstIndex(where: { $0.id == t.id }) { d.timetables[i] = s } else { d.timetables.append(s) } } }
}

/// The schools whose days and bells the extension knows, from the extension's own file.
@MainActor private let schools = SchoolPresets(Bundle.main.url(forResource: "timetable", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")

private func minutes(_ m: Binding<Int>) -> Binding<Date> {
    let c = Calendar.current, midnight = c.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))
    return Binding { c.date(bySettingHour: min(23, m.wrappedValue / 60), minute: m.wrappedValue % 60, second: 0, of: midnight)! } set: { m.wrappedValue = c.component(.hour, from: $0) * 60 + c.component(.minute, from: $0) }
}
private func span(_ b: TimetableBlock) -> String { func t(_ m: Int) -> String { minutes(.constant(m)).wrappedValue.formatted(date: .omitted, time: .shortened) }; return "\(t(b.startMinute)) to \(t(b.endMinute))" }

struct ClassTimesScreen: View {
    @Environment(MobileModel.self) private var model
    @State private var sharing = false
    @State private var finding = false
    @Environment(\.look) private var look
    var body: some View {
        if let t = model.timetable {
            Form {
                Section("Days") { ForEach(t.templates) { d in NavigationLink { DayTimes(table: t.id, day: d.id) } label: { LabeledContent(d.name, value: "\(d.blocks.filter { $0.kind == .classPeriod }.count) classes") }.accessibilityIdentifier("day-times-\(d.name)") } }
                if !t.periods.isEmpty {
                    Section("Periods") { ForEach(t.periods) { p in
                        Picker(p.name ?? "Period \(p.label)", selection: Binding { t.schoolClass(p.classID)?.courseID } set: { c in var x = t; x.assign(model.course(c), to: p.label); model.save(x, "Class times changed") }) {
                            Text(t.schoolClass(p.classID).flatMap { $0.courseID == nil ? $0.name : nil } ?? "Free").tag(UUID?.none); ForEach(model.courses) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) }
                        }.accessibilityIdentifier("period-\(p.label)")
                    } }
                }
                Section("Classes") { ForEach(t.classes) { c in NavigationLink { ClassEditor(table: t.id, base: c) } label: { HStack { Circle().fill(look.course(c.colorHex)).frame(width: 9, height: 9); Text(c.name); Spacer(); Text(c.room).foregroundStyle(look.quiet) } }.accessibilityIdentifier("class-row-\(c.name)") }
                    NavigationLink("Add a class") { ClassEditor(table: t.id, base: SchoolClass(name: "", colorHex: Palette.colors[t.classes.count % Palette.colors.count])) }.foregroundStyle(look.accent).accessibilityIdentifier("add-class") }
                Section { NavigationLink("Days off and special days") { SchoolDaysScreen() }.accessibilityIdentifier("days-off"); if ServicePlace.service != nil { Button("Find your school") { finding = true }.accessibilityIdentifier("find-school"); Button("Share your school’s schedule") { sharing = true }.accessibilityIdentifier("share-school") } }
            }
            .formScreen(look).navigationTitle("Class times").sheet(isPresented: $finding) { FindSchool() }.sheet(isPresented: $sharing) { ShareSchoolForm(t, creator: model.creator).formScreen(look) }
        } else { NewTimes() }
    }
}

private struct FindSchool: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View { SchoolFinder(model.data.timetables, today: model.today) { p, into in let today = model.today, now = model.now; model.change(into == nil ? "Class times added" : "Class times changed") { $0.take(p, into: into, today: today, now: now) } }.formScreen(look) }
}

/// Enough to begin: how days repeat, how many classes, when they start. Everything can be corrected afterwards.
private struct NewTimes: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var kind = Timetable.Starter.fixedDaily
    @State private var cycle = 4
    @State private var count = 6
    @State private var first = 8 * 60
    @State private var length = 50
    @State private var gap = 5
    @State private var finding = false
    @State private var offers: [(id: String, name: String)] = []
    var body: some View {
        Form {
            if !offers.isEmpty || ServicePlace.service != nil { Section("Your school") { if ServicePlace.service != nil { Button("Find your school") { finding = true }.accessibilityIdentifier("find-school") }; ForEach(offers, id: \.id) { o in Button(o.name) { if var t = schools.make(o.id, today: model.today) { t.createdAt = model.now; model.save(t, "Class times added") } }.accessibilityIdentifier("school-\(o.id)") } } }
            Section {
                Picker("Classes", selection: $kind) { Text("Same every day").tag(Timetable.Starter.fixedDaily); Text("A and B days").tag(Timetable.Starter.alternatingDays); Text("Longer rotation").tag(Timetable.Starter.rotation); Text("By weekday").tag(Timetable.Starter.weekly) }
                if kind == .rotation { Stepper("\(cycle) days in the rotation", value: $cycle, in: 3...10) }
            } footer: { if kind == .alternatingDays || kind == .rotation { Text("Today counts as the first day. If it is not, add this in Nexus Desk instead, or start it on a day that is.") } }
            Section {
                Stepper("\(count) classes a day", value: $count, in: 1...12)
                DatePicker("The first starts", selection: minutes($first), displayedComponents: .hourAndMinute)
                Stepper("\(length) minutes each", value: $length, in: 15...180, step: 5); Stepper("\(gap) minutes between", value: $gap, in: 0...60)
            }
            Section { Button("Continue") { make() }.accessibilityIdentifier("make-times") } footer: { Text("Is your timetable on your Mac already? It comes with Other Devices, in Settings.") }
        }
        .formScreen(look).navigationTitle("Class times").onAppear { offers = schools.all }
        .sheet(isPresented: $finding) { FindSchool() }
    }
    private func make() {
        var t = Timetable.starter(kind, name: "Class times", start: model.today, rotationLength: cycle, periods: count, firstStartMinute: first, periodMinutes: length, gapMinutes: gap)
        t.classes = model.courses.map { c in var k = SchoolClass(name: c.nickname ?? c.name, colorHex: c.colorHex); k.courseID = c.id; return k }
        guard t.templates.allSatisfy({ $0.blocks.allSatisfy { $0.endMinute <= 1440 } }) else { model.notice = .init(text: "Those classes run past midnight."); return }
        model.save(t, "Class times added")
    }
}

/// One kind of day: when each class is, and which it is.
private struct DayTimes: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var table: UUID, day: UUID
    var body: some View {
        if let t = model.timetable, t.id == table, let i = t.templates.firstIndex(where: { $0.id == day }) {
            let d = t.templates[i]
            Form {
                ForEach(d.blocks) { b in
                    Section {
                        Picker(b.label, selection: Binding { b.classID ?? t.period(b.period)?.classID } set: { v in give(v, to: b.id, t, i) }) { Text(b.kind == .classPeriod ? "Free" : b.kind.label).tag(UUID?.none); ForEach(t.classes) { Text($0.name).tag(UUID?.some($0.id)) }; ForEach(others(t)) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) } }.accessibilityIdentifier("class-\(b.label)")
                        DatePicker("Starts", selection: minutes(Binding { b.startMinute } set: { v in edit(t, i, b.id) { let l = $0.minutes; $0.startMinute = v; $0.endMinute = min(1439, v + l) } }), displayedComponents: .hourAndMinute)
                        DatePicker("Ends", selection: minutes(Binding { b.endMinute } set: { v in edit(t, i, b.id) { if v > $0.startMinute { $0.endMinute = v } } }), displayedComponents: .hourAndMinute)
                        if let o = t.clash(b, in: d.blocks) { Label("Overlaps with \(t.title(o))", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(look.warning) }
                    }
                    .swipeActions { Button("Delete", role: .destructive) { var x = t; x.templates[i] = d.removing(b.id); model.save(x, "Deleted") } }
                }
                Section { Button("Add a class") { guard let s = d.nextSlot(minutes: 50, gap: 5) else { return }; var x = t; x.templates[i] = d.appending(TimetableBlock(label: "Period \(d.blocks.count + 1)", startMinute: s.start, endMinute: s.end)); model.save(x, "Added") } }
            }
            .formScreen(look).navigationTitle(d.name)
        }
    }
    /// Courses that came after these class times were made.
    private func others(_ t: Timetable) -> [Course] { model.courses.filter { c in !t.classes.contains { $0.courseID == c.id } } }
    private func give(_ v: UUID?, to block: UUID, _ t: Timetable, _ i: Int) {
        var x = t, v = v
        if let c = others(t).first(where: { $0.id == v }) { var k = SchoolClass(name: c.nickname ?? c.name, colorHex: c.colorHex); k.courseID = c.id; x.classes.append(k); v = k.id }
        edit(x, i, block) { $0.classID = v }
    }
    private func edit(_ t: Timetable, _ i: Int, _ id: UUID, _ body: (inout TimetableBlock) -> Void) {
        var x = t; guard let j = x.templates[i].blocks.firstIndex(where: { $0.id == id }) else { return }
        body(&x.templates[i].blocks[j]); x.templates[i].blocks.sort { $0.startMinute < $1.startMinute }; model.save(x, "Class times changed")
    }
}
private struct ClassEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var table: UUID
    @State var base: SchoolClass
    var body: some View {
        Form {
            Section { TextField("Name", text: $base.name).accessibilityIdentifier("class-name"); TextField("Room", text: $base.room).accessibilityIdentifier("room"); TextField("Teacher", text: $base.teacher) }
            Section { Picker("Course", selection: $base.courseID) { Text("None").tag(UUID?.none); ForEach(model.courses) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) } }; ColorPicker("Color", selection: Binding { Color(hex: base.colorHex) } set: { base.colorHex = UIColor($0).hex }, supportsOpacity: false) }
        }
        .formScreen(look).navigationTitle(base.name.isEmpty ? "New class" : base.name)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save") { if var t = model.timetable, t.id == table { if let i = t.classes.firstIndex(where: { $0.id == base.id }) { t.classes[i] = base } else { t.classes.append(base) }; model.save(t, "Saved") }; dismiss() }.disabled(base.name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("save-class") } }
    }
}
