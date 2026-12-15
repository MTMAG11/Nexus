import SwiftUI
import NexusCore

/// A time of day as minutes after midnight.
struct MinutePicker: View {
    var title: String
    @Binding var minutes: Int
    var body: some View {
        DatePicker(title, selection: Binding(
            get: { Calendar.current.date(bySettingHour: min(23, minutes / 60), minute: min(59, minutes % 60), second: 0, of: Date()) ?? Date() },
            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0) }),
            displayedComponents: .hourAndMinute)
    }
}

/// Classes, days, rotation and term. Used when setting up a timetable and when changing one.
struct TimetableDetailsEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var t: Timetable
    var includeTerm = true

    var body: some View {
        if includeTerm { termSection }
        classesSection
        if t.pattern == .rotation { rotationSection } else { weeklySection }
        daysSection
        problemsSection
    }

    // MARK: Term

    private var termSection: some View {
        SwiftUI.Section("Term") {
            TextField("Name", text: $t.name)
            DatePicker("Starts", selection: Binding(get: { model.date(t.start) }, set: { t.start = model.localDate($0) }), displayedComponents: .date)
            Toggle("Has an end date", isOn: Binding(get: { t.end != nil }, set: { t.end = $0 ? t.start.adding(days: 180) : nil }))
            if let end = t.end {
                DatePicker("Ends", selection: Binding(get: { model.date(end) }, set: { t.end = model.localDate($0) }), displayedComponents: .date)
            }
            HStack {
                Text("School days")
                Spacer()
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                    Toggle(Calendar.current.shortWeekdaySymbols[weekday - 1], isOn: Binding(
                        get: { t.schoolWeekdays.contains(weekday) },
                        set: { on in
                            if on { t.schoolWeekdays = Array(Set(t.schoolWeekdays + [weekday])).sorted() } else { t.schoolWeekdays.removeAll { $0 == weekday } }
                        })).toggleStyle(.button).controlSize(.small)
                }
            }
            Picker("When a school day is removed", selection: $t.defaultClosure) {
                Text("Pause the rotation").tag(RotationEffect.pause)
                Text("Keep the rotation going").tag(RotationEffect.keep)
            }
        }
    }

    // MARK: Classes

    private var classesSection: some View {
        SwiftUI.Section("Classes") {
            ForEach($t.classes) { $c in
                HStack {
                    ColorPicker("Colour", selection: Binding(get: { Color(hex: c.colorHex) }, set: { c.colorHex = $0.hex }), supportsOpacity: false).labelsHidden()
                    TextField("Class name", text: $c.name)
                    TextField("Room", text: $c.room).frame(width: 70)
                    TextField("Teacher", text: $c.teacher).frame(width: 110)
                    Picker("Course", selection: $c.courseID) {
                        Text("No course").tag(UUID?.none)
                        ForEach(model.data.courses.filter { !$0.archived }) { Text(model.courseLabel($0)).tag(UUID?.some($0.id)) }
                    }.labelsHidden().frame(width: 130)
                    Button(role: .destructive) { remove(c.id) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Remove class")
                }
            }
            Button { t.classes.append(SchoolClass(name: "New class", colorHex: Palette.colors[t.classes.count % Palette.colors.count])) } label: { Label("Add Class", systemImage: "plus") }
            Hint("A class can fill several periods. Linking to a course is optional and only done when you choose it.")
        }
    }

    private func remove(_ id: UUID) {
        t.classes.removeAll { $0.id == id }
        for i in t.templates.indices { for j in t.templates[i].blocks.indices where t.templates[i].blocks[j].classID == id { t.templates[i].blocks[j].classID = nil } }
    }

    // MARK: Rotation and weeks

    private var rotationSection: some View {
        SwiftUI.Section("Rotation") {
            ForEach($t.rotationDays) { $day in
                HStack {
                    TextField("Day name", text: $day.label)
                    Picker("Schedule", selection: $day.templateID) {
                        Text("None").tag(UUID?.none)
                        ForEach(t.templates) { Text($0.name).tag(UUID?.some($0.id)) }
                    }.labelsHidden().frame(width: 190)
                    Button(role: .destructive) { t.rotationDays.removeAll { $0.id == day.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).disabled(t.rotationDays.count <= 1).accessibilityLabel("Remove day")
                }
            }
            Button {
                let template = DayTemplate(name: "Day \(t.rotationDays.count + 1)", blocks: t.templates.last?.blocks.map { var b = $0; b.id = UUID(); return b } ?? [])
                t.templates.append(template)
                t.rotationDays.append(RotationDay(label: template.name, templateID: template.id))
            } label: { Label("Add Rotation Day", systemImage: "plus") }
            Hint("The rotation moves to the next day after each school day. Days with no school pause it or keep it going, as you choose when you remove them.")
        }
    }

    private var weeklySection: some View {
        SwiftUI.Section("Weeks") {
            Stepper("Weeks in the cycle: \(t.cycleWeeks)", value: $t.cycleWeeks, in: 1...6)
            ForEach(0..<t.cycleWeeks, id: \.self) { week in
                ForEach(t.schoolWeekdays.sorted(by: { ($0 + 5) % 7 < ($1 + 5) % 7 }), id: \.self) { weekday in
                    let key = Timetable.weeklyKey(week: week, weekday: weekday)
                    Picker("\(t.cycleWeeks > 1 ? "Week \(week + 1) · " : "")\(Calendar.current.weekdaySymbols[weekday - 1])", selection: Binding(get: { t.weeklyTemplates[key] }, set: { t.weeklyTemplates[key] = $0 })) {
                        Text("None").tag(UUID?.none)
                        ForEach(t.templates) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
            }
        }
    }

    // MARK: Days

    private var daysSection: some View {
        SwiftUI.Section("Day schedules") {
            ForEach($t.templates) { $template in
                DisclosureGroup {
                    ForEach($template.blocks) { $b in
                        HStack {
                            TextField("Label", text: $b.label).frame(width: 110)
                            Picker("Kind", selection: $b.kind) { ForEach(BlockKind.allCases, id: \.self) { Text($0.label).tag($0) } }.labelsHidden().frame(width: 110)
                            Picker("Class", selection: $b.classID) {
                                Text("No class").tag(UUID?.none)
                                ForEach(t.classes) { Text($0.name).tag(UUID?.some($0.id)) }
                            }.labelsHidden().frame(width: 130).disabled(b.kind != .classPeriod)
                            MinutePicker(title: "Starts", minutes: $b.startMinute).labelsHidden()
                            Text("to")
                            MinutePicker(title: "Ends", minutes: $b.endMinute).labelsHidden()
                            Button(role: .destructive) { template.blocks.removeAll { $0.id == b.id } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Remove entry")
                        }
                    }
                    HStack {
                        Button { addBlock(to: &template, kind: .classPeriod) } label: { Label("Add Period", systemImage: "plus") }
                        Button { addBlock(to: &template, kind: .lunch) } label: { Label("Add Lunch", systemImage: "fork.knife") }
                        Menu("More") {
                            Button("Add Break") { addBlock(to: &template, kind: .breakTime) }
                            Button("Add Advisory") { addBlock(to: &template, kind: .advisory) }
                            Button("Add Free Period") { addBlock(to: &template, kind: .free) }
                            Divider()
                            Menu("Copy Times From") {
                                ForEach(t.templates.filter { $0.id != template.id }) { other in
                                    Button(other.name) { copyTimes(from: other, to: &template) }
                                }
                            }
                            Button("Duplicate This Day") { duplicate(template) }
                        }.fixedSize()
                    }
                } label: {
                    HStack {
                        TextField("Name", text: $template.name).textFieldStyle(.plain).font(.body.weight(.medium))
                        Text("\(template.blocks.count) entries").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) { removeTemplate(template.id) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                            .disabled(t.templates.count <= 1).accessibilityLabel("Delete day schedule")
                    }
                }
            }
            Button { t.templates.append(DayTemplate(name: "New schedule")) } label: { Label("Add Schedule", systemImage: "plus") }
            Hint("Schedules not used by a rotation day can be applied to a single date from Schedule › Timetable › Use a Special Schedule.")
        }
    }

    private func addBlock(to template: inout DayTemplate, kind: BlockKind) {
        let last = template.blocks.map(\.endMinute).max() ?? 8 * 60
        let length = kind == .lunch ? 30 : kind == .breakTime ? 10 : 50
        let number = template.blocks.filter { $0.kind == .classPeriod }.count + 1
        let label = kind == .classPeriod ? "Period \(number)" : kind.label
        template.blocks.append(TimetableBlock(label: label, kind: kind, startMinute: min(last + 5, 23 * 60), endMinute: min(last + 5 + length, 24 * 60 - 1)))
    }

    private func copyTimes(from other: DayTemplate, to template: inout DayTemplate) {
        for i in template.blocks.indices where other.blocks.indices.contains(i) {
            template.blocks[i].startMinute = other.blocks[i].startMinute
            template.blocks[i].endMinute = other.blocks[i].endMinute
        }
    }

    private func duplicate(_ template: DayTemplate) {
        var copy = template
        copy.id = UUID(); copy.name = template.name + " copy"
        copy.blocks = template.blocks.map { var b = $0; b.id = UUID(); return b }
        t.templates.append(copy)
    }

    private func removeTemplate(_ id: UUID) {
        t.templates.removeAll { $0.id == id }
        for i in t.rotationDays.indices where t.rotationDays[i].templateID == id { t.rotationDays[i].templateID = nil }
        t.weeklyTemplates = t.weeklyTemplates.filter { $0.value != id }
        t.exceptions.removeAll { $0.templateID == id }
    }

    @ViewBuilder private var problemsSection: some View {
        let problems = t.problems()
        if !problems.isEmpty {
            SwiftUI.Section("Check") {
                ForEach(Array(problems.enumerated()), id: \.offset) { _, p in
                    Label(p.message, systemImage: p.isError ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(p.isError ? Color.red : Theme.warm).font(.callout)
                }
            }
        }
    }
}

extension Color {
    /// "#RRGGBB" for storing a chosen colour.
    var hex: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return String(format: "#%02X%02X%02X", Int(round(ns.redComponent * 255)), Int(round(ns.greenComponent * 255)), Int(round(ns.blueComponent * 255)))
    }
}

// MARK: Setup

struct TimetableSetupSheet: View {
    enum Step: Int { case basics, details, start }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.basics
    @State private var kind = Timetable.Starter.rotation
    @State private var name = "School year"
    @State private var startDate = Date()
    @State private var hasEnd = false
    @State private var endDate = Calendar.current.date(byAdding: .month, value: 9, to: Date()) ?? Date()
    @State private var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    @State private var rotationLength = 3
    @State private var periods = 7
    @State private var firstStart = 8 * 60
    @State private var length = 50
    @State private var gap = 5
    @State private var draft: Timetable?
    @State private var builtFrom = ""
    @State private var anchorDate = Date()
    @State private var anchorPosition = 0
    @State private var closures: [ScheduleException] = []
    @State private var closureName = ""
    @State private var closureFrom = Date()
    @State private var closureTo = Date()
    @State private var closureEffect = RotationEffect.pause
    @State private var zoneID = TimeZone.current.identifier

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Set Up Your Timetable").font(.headline)
                Spacer()
                Text("Step \(step.rawValue + 1) of 3").foregroundStyle(.secondary)
            }.padding(.horizontal, 16).padding(.top, 14)
            Form {
                switch step {
                case .basics: basics
                case .details: if draft != nil { TimetableDetailsEditor(t: Binding(get: { draft! }, set: { draft = $0 }), includeTerm: false) }
                case .start: start
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if step != .basics { Button("Back") { step = Step(rawValue: step.rawValue - 1) ?? .basics } }
                if step == .start {
                    Button("Create Timetable") { finish() }.buttonStyle(.borderedProminent).disabled(!(draft?.problems().filter(\.isError).isEmpty ?? false))
                } else {
                    Button("Next") { advance() }.buttonStyle(.borderedProminent).disabled(weekdays.isEmpty)
                }
            }.padding(12)
        }
        .frame(width: 760, height: 640)
    }

    private var basics: some View {
        Group {
            SwiftUI.Section("How your school's days work") {
                Picker("Schedule type", selection: $kind) { ForEach(Timetable.Starter.allCases, id: \.self) { Text($0.label).tag($0) } }
                switch kind {
                case .fixedDaily: Hint("Every school day has the same periods at the same times.")
                case .weekly: Hint("Each weekday has its own schedule, repeating every week.")
                case .alternatingDays: Hint("School days alternate between an A day and a B day.")
                case .rotation: Hint("School days cycle through a set number of days, for example Day 1, Day 2, Day 3. The cycle moves on each school day, not each calendar day.")
                case .alternatingWeeks: Hint("Week 1 and week 2 have different schedules and repeat.")
                }
                if kind == .rotation { Stepper("Days in the rotation: \(rotationLength)", value: $rotationLength, in: 2...12) }
                Stepper("Periods in a day: \(periods)", value: $periods, in: 1...14)
            }
            SwiftUI.Section("Term") {
                TextField("Name", text: $name)
                DatePicker("Starts", selection: $startDate, displayedComponents: .date)
                Toggle("Has an end date", isOn: $hasEnd)
                if hasEnd { DatePicker("Ends", selection: $endDate, in: startDate..., displayedComponents: .date) }
                HStack {
                    Text("School days")
                    Spacer()
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                        Toggle(Calendar.current.shortWeekdaySymbols[weekday - 1], isOn: Binding(get: { weekdays.contains(weekday) }, set: { if $0 { weekdays.insert(weekday) } else { weekdays.remove(weekday) } }))
                            .toggleStyle(.button).controlSize(.small)
                    }
                }
            }
            SwiftUI.Section("Starting point for times") {
                MinutePicker(title: "First period starts", minutes: $firstStart)
                Stepper("Period length: \(length) min", value: $length, in: 10...180, step: 5)
                Stepper("Time between periods: \(gap) min", value: $gap, in: 0...30)
                Hint("These only draw a first version. You will name the periods, set real times, and add lunch and breaks next.")
            }
            if model.data.preferences.schoolTimeZone == nil {
                SwiftUI.Section("Time zone") {
                    Picker("Your school's time zone", selection: $zoneID) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers.sorted(), id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) }
                    }
                    Hint("Class times are in your school's time zone, so they stay right when you travel.")
                }
            }
        }
    }

    private var key: String { "\(kind)\(rotationLength)\(periods)\(firstStart)\(length)\(gap)\(weekdays.sorted())\(name)\(startDate)\(hasEnd)\(endDate)" }

    private func advance() {
        if step == .basics {
            if draft == nil || builtFrom != key {
                var t = Timetable.starter(kind, name: name, start: model.localDate(startDate), rotationLength: rotationLength, periods: periods,
                                          firstStartMinute: firstStart, periodMinutes: length, gapMinutes: gap, schoolWeekdays: Array(weekdays))
                t.end = hasEnd ? model.localDate(endDate) : nil
                t.anchors = []
                draft = t
                builtFrom = key
                anchorDate = startDate
                anchorPosition = 0
            }
            step = .details
        } else { step = .start }
    }

    private var start: some View {
        Group {
            if let t = draft {
                if t.pattern == .rotation {
                    SwiftUI.Section("Where the rotation is") {
                        DatePicker("On this date", selection: $anchorDate, displayedComponents: .date)
                        Picker("it was", selection: $anchorPosition) {
                            ForEach(Array(t.rotationDays.enumerated()), id: \.offset) { Text($1.label).tag($0) }
                        }
                        Hint("Pick any date you are sure of, such as the first day of school or today.")
                    }
                }
                SwiftUI.Section("Holidays and breaks (optional)") {
                    ForEach(closures) { c in
                        HStack { Text(c.name); Spacer(); Text(c.start == c.end ? "\(c.start)" : "\(c.start) – \(c.end)").foregroundStyle(.secondary)
                            Text(c.rotation == .pause ? "pauses" : "keeps").font(.caption).foregroundStyle(.secondary)
                            Button(role: .destructive) { closures.removeAll { $0.id == c.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless) }
                    }
                    HStack {
                        TextField("Name", text: $closureName)
                        DatePicker("From", selection: $closureFrom, displayedComponents: .date).labelsHidden()
                        DatePicker("To", selection: $closureTo, in: closureFrom..., displayedComponents: .date).labelsHidden()
                        Picker("Rotation", selection: $closureEffect) { Text("Pause").tag(RotationEffect.pause); Text("Keep going").tag(RotationEffect.keep) }.labelsHidden().frame(width: 120)
                        Button("Add") {
                            closures.append(ScheduleException(start: model.localDate(closureFrom), end: model.localDate(closureTo), name: closureName.isEmpty ? "No school" : closureName, kind: .closed, rotation: closureEffect))
                            closureName = ""
                        }
                    }
                    Hint("Pause: the rotation waits and the next school day gets the missed day. Keep going: the rotation moves on as if the day had happened.")
                }
                SwiftUI.Section("Preview") {
                    let built = assembled(t)
                    let zone = TimeZone(identifier: model.data.preferences.schoolTimeZone ?? zoneID) ?? .current
                    ForEach(0..<14, id: \.self) { offset in
                        let day = model.localDate(anchorDate).adding(days: offset)
                        let r = built.resolve(day, zone: zone)
                        HStack {
                            Text(model.date(day).formatted(.dateTime.weekday(.abbreviated).month().day())).frame(width: 110, alignment: .leading)
                            Text(TimetableEngine.describe(r)).foregroundStyle(r.hasSchool ? .primary : .secondary)
                            Spacer()
                            if r.hasSchool { Text("\(r.blocks.filter(\.isClass).count) classes").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }

    private func assembled(_ base: Timetable) -> Timetable {
        var t = base
        if t.pattern == .rotation { t.anchors = [RotationAnchor(date: model.localDate(anchorDate), position: anchorPosition)] }
        t.exceptions = closures
        return t
    }

    private func finish() {
        guard let draft else { return }
        if model.data.preferences.schoolTimeZone == nil { model.setSchoolTimeZone(zoneID) }
        model.addTimetable(assembled(draft))
        model.section = .schedule
        dismiss()
    }
}

/// Changing a timetable that already exists.
struct TimetableEditSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var t: Timetable?

    var body: some View {
        VStack(spacing: 0) {
            Text("Edit Timetable").font(.headline).padding(.top, 14)
            Form {
                if t != nil {
                    TimetableDetailsEditor(t: Binding(get: { t! }, set: { t = $0 }))
                    SwiftUI.Section("Rotation anchors") {
                        ForEach(t!.anchors) { a in
                            HStack {
                                Text("\(a.date)"); Text(t!.rotationDays.indices.contains(a.position) ? t!.rotationDays[a.position].label : "Position \(a.position + 1)").foregroundStyle(.secondary)
                                Spacer()
                                Button(role: .destructive) { t!.anchors.removeAll { $0.id == a.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).disabled(t!.anchors.count <= 1)
                            }
                        }
                        Hint("The first anchor starts the count; later ones are corrections that apply from their date on.")
                    }
                    SwiftUI.Section("Holidays and special days") {
                        if t!.exceptions.isEmpty { Hint("None.") }
                        ForEach(t!.exceptions) { e in
                            HStack {
                                Text(e.name); Text(e.kind == .closed ? "No school" : e.kind == .special ? "Special schedule" : "Corrected day").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(e.start == e.end ? "\(e.start)" : "\(e.start) – \(e.end)").foregroundStyle(.secondary)
                                Button(role: .destructive) { t = t!.removingException(e.id) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Button("Delete…", role: .destructive) { model.deleteTimetable(id); dismiss() }
                Button((t?.archivedAt == nil) ? "Archive" : "Restore") { model.archiveTimetable(id, t?.archivedAt == nil); dismiss() }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { if let t { model.saveTimetable(t) }; dismiss() }.keyboardShortcut("s").buttonStyle(.borderedProminent)
                    .disabled(!(t?.problems().filter(\.isError).isEmpty ?? true))
            }.padding(12)
        }
        .frame(width: 800, height: 680)
        .onAppear { t = model.data.timetables.first { $0.id == id } }
    }
}

/// A new term that starts from a copy of an existing one.
struct NewTermSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var from: UUID
    @State private var name = ""
    @State private var start = Date()
    @State private var carryOn = true
    @State private var endPrevious = true

    var body: some View {
        let old = model.data.timetables.first { $0.id == from }
        VStack(alignment: .leading, spacing: 12) {
            Text("Start a New Term").font(.headline)
            Text("This copies “\(old?.name ?? "")” so you can change the classes or times for the new term. The old term keeps its dates and its past days do not change.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Name", text: $name)
            DatePicker("Starts", selection: $start, displayedComponents: .date)
            if old?.pattern == .rotation {
                Picker("Rotation", selection: $carryOn) {
                    Text("Carry on from where the old term ends").tag(true)
                    Text("Start again at \(old?.rotationDays.first?.label ?? "the first day")").tag(false)
                }.pickerStyle(.radioGroup)
            }
            Toggle("End the old term the day before", isOn: $endPrevious)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") { create(old) }.buttonStyle(.borderedProminent).disabled(name.isEmpty)
            }
        }
        .padding(20).frame(width: 480)
        .onAppear { name = "\(old?.name ?? "Term") (new)" }
    }

    private func create(_ old: Timetable?) {
        guard let old else { return }
        let day = model.localDate(start)
        var term = old
        term.id = UUID(); term.name = name; term.start = day; term.end = nil; term.archivedAt = nil; term.createdAt = Date()
        term.exceptions = old.exceptions.filter { $0.start >= day }
        term.templates = old.templates.map { var t = $0; t.blocks = t.blocks.map { var b = $0; b.id = UUID(); return b }; return t }
        // New ids for copied entries must be mapped across rotation days and weeks.
        for (a, b) in zip(old.templates, term.templates) {
            for i in term.rotationDays.indices where term.rotationDays[i].templateID == a.id { term.rotationDays[i].templateID = b.id }
            for (k, v) in term.weeklyTemplates where v == a.id { term.weeklyTemplates[k] = b.id }
            for i in term.exceptions.indices where term.exceptions[i].templateID == a.id { term.exceptions[i].templateID = b.id }
            for i in term.templates.indices where term.templates[i].id == b.id { for j in term.templates[i].blocks.indices { term.templates[i].blocks[j].id = b.blocks[j].id } }
        }
        let position = carryOn ? old.continuingPosition(on: day) : 0
        term.anchors = [RotationAnchor(date: day, position: position)]
        model.perform("New Term", announce: "Created “\(name)”") { d in
            d.timetables.append(term)
            if endPrevious, let i = d.timetables.firstIndex(where: { $0.id == old.id }) {
                let before = day.adding(days: -1)
                if d.timetables[i].end == nil || d.timetables[i].end! > before { d.timetables[i].end = max(before, d.timetables[i].start) }
            }
        }
        dismiss()
    }
}
