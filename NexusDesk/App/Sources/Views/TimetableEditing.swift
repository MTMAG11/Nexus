import SwiftUI
import NexusCore
import NexusArt

// MARK: Periods and classes

/// Where you say once which class is in which period. Everything that shows a period follows what is here.
struct PeriodsEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var periods: [PeriodDef]
    @Binding var classes: [SchoolClass]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Period").frame(width: 110, alignment: .leading)
                Text("Class").frame(maxWidth: .infinity, alignment: .leading)
                Text("Colour").frame(width: 50)
                Text("Course").frame(width: 150, alignment: .leading)
                Color.clear.frame(width: 52)
            }.deskFont(.caption, weight: .semibold).foregroundStyle(.secondary)
            ForEach(periods.indices, id: \.self) { i in
                let p = periods[i]
                HStack(spacing: 8) {
                    TextField("Label", text: $periods[i].label).scheduleField().frame(width: 110).accessibilityLabel("Period label")
                    HStack(spacing: 4) {
                        TextField("No class", text: className(i)).scheduleField().accessibilityLabel("Class for period \(p.label)")
                        Menu {
                            Button("No class") { periods[i].classID = nil }
                            ForEach(classes) { c in Button(c.name) { periods[i].classID = c.id } }
                        } label: { Image(systemName: "chevron.down.circle") }.menuStyle(.borderlessButton).fixedSize().help("Use a class you already entered")
                    }
                    colour(i).frame(width: 50)
                    course(i).frame(width: 150, alignment: .leading)
                    Button(role: .destructive) { periods.remove(at: i) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).accessibilityLabel("Remove period \(p.label)").frame(width: 22)
                    Menu {
                        Button("Add a name for this period…") { periods[i].name = periods[i].name ?? periods[i].displayName }
                        Button("Remove the custom name") { periods[i].name = nil }.disabled(periods[i].name == nil)
                    } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize().frame(width: 22).help("Period name").accessibilityLabel("Name of period \(p.label)")
                }
                if let name = p.name {
                    HStack { Text("Shown as").foregroundStyle(.secondary).frame(width: 110, alignment: .leading); TextField("Name", text: Binding(get: { name }, set: { periods[i].name = $0 })).scheduleField() }
                }
            }
            HStack {
                Button { addPeriod() } label: { Label("Add Period", systemImage: "plus") }
                Menu("Number Periods…") {
                    ForEach([4, 5, 6, 7, 8, 9, 10], id: \.self) { n in Button("1 to \(n)") { number(n) } }
                }.fixedSize()
            }
        }
    }

    private func addPeriod() {
        var next = periods.count + 1
        while periods.contains(where: { $0.label == "\(next)" }) { next += 1 }
        periods.append(PeriodDef(label: "\(next)"))
    }

    /// Makes the list 1…n, keeping what is already entered for matching labels.
    private func number(_ n: Int) {
        var next = SetupPlan.numberedPeriods(n)
        for i in next.indices { if let old = periods.first(where: { $0.label == next[i].label }) { next[i] = old } }
        periods = next
    }

    private func className(_ i: Int) -> Binding<String> {
        Binding(get: { classes.first { $0.id == periods[i].classID }?.name ?? "" }, set: { new in
            let name = new
            if name.trimmingCharacters(in: .whitespaces).isEmpty { periods[i].classID = nil; return }
            if let id = periods[i].classID, let c = classes.firstIndex(where: { $0.id == id }) { classes[c].name = name; return }
            if let existing = classes.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { periods[i].classID = existing.id; return }
            let made = SchoolClass(name: name, colorHex: Palette.colors[classes.count % Palette.colors.count])
            classes.append(made); periods[i].classID = made.id
        })
    }

    @ViewBuilder private func colour(_ i: Int) -> some View {
        if let id = periods[i].classID, let c = classes.firstIndex(where: { $0.id == id }) {
            ColorPicker("Colour", selection: Binding(get: { Color(hex: classes[c].colorHex) }, set: { classes[c].colorHex = $0.hex }), supportsOpacity: false).labelsHidden()
        } else { Color.clear }
    }

    @ViewBuilder private func course(_ i: Int) -> some View {
        if let id = periods[i].classID, let c = classes.firstIndex(where: { $0.id == id }) {
            let linked = model.data.courses.first { $0.id == classes[c].courseID }
            Menu {
                Button("No course") { classes[c].courseID = nil }.disabled(classes[c].courseID == nil)
                Divider()
                ForEach(model.data.courses.filter { !$0.archived }) { course in
                    Button(model.courseLabel(course)) {
                        classes[c].courseID = course.id
                        // A class takes the course's name and colour only if you have not set your own.
                        if classes[c].name.trimmingCharacters(in: .whitespaces).isEmpty { classes[c].name = model.courseLabel(course) }
                        classes[c].colorHex = course.colorHex
                    }
                }
            } label: { Text(linked.map { model.courseLabel($0) } ?? "Link course…").lineLimit(1) }.menuStyle(.borderlessButton)
                .help("Optional. Linking lets the class open its Schoology course. Nothing is linked unless you choose it.")
        } else { Text("—").foregroundStyle(.tertiary) }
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
    private static let steps = ["School days", "Periods and classes", "Day structure", "Period sequences", "Start and holidays"]
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    @State private var note: String?
    @State private var slotCount = 7
    @State private var firstStart = 8 * 60
    @State private var length = 50
    @State private var gap = 5
    @State private var zoneID = TimeZone.current.identifier
    @State private var closure = ScheduleException(start: LocalDate(year: 2026, month: 1, day: 1), name: "", kind: .closed)
    @State private var closureFrom = Date()
    @State private var closureTo = Date()
    @State private var finding = false
    @State private var confirmDiscard = false

    private var plan: Binding<SetupPlan> {
        Binding(get: { model.setupPlan ?? SetupPlan(start: model.schoolToday) }, set: { model.setupPlan = $0 })
    }
    private var step: Int { model.setupStep }
    private var symbols: [String] { Calendar.current.shortWeekdaySymbols }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch step {
                        case 0: basics
                        case 1: periodsStep
                        case 2: structureStep
                        case 3: sequencesStep
                        default: startStep
                        }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }
                if step >= 2 { Divider(); preview.frame(width: 290) }
            }
            Divider()
            footer
        }
        .frame(width: step >= 2 ? 1060 : 800, height: 700)
        .onAppear(perform: begin)
        .confirmationDialog("Discard this setup?", isPresented: $confirmDiscard) {
            Button("Discard Setup", role: .destructive) { model.setupPlan = nil; model.setupSchool = nil; model.setupStep = 0; dismiss() }
        } message: { Text("Everything you entered here is thrown away.") }
    }

    private static let schools = SchoolPresets(Bundle.main.url(forResource: "timetable", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    private static let offers = schools.all
    private func made(_ id: String) -> Timetable? { id == "found" ? model.setupFound?.timetable(today: model.schoolToday) : Self.schools.make(id, today: model.schoolToday) }
    /// The school's own timetable: what is left to say is which class is in each period.
    private func take(_ id: String) {
        guard let t = made(id) else { return }
        plan.wrappedValue.periods = t.periods; model.setupSchool = id; model.setupStep = 1
    }
    private func finishSchool() {
        guard let id = model.setupSchool, var t = made(id) else { return }
        t.classes = plan.wrappedValue.classes; t.periods = plan.wrappedValue.periods; t.createdAt = Date(); t.modifiedAt = Date()
        if model.data.preferences.schoolTimeZone == nil { model.setSchoolTimeZone(zoneID) }
        model.perform("Add Timetable", announce: "Timetable added") { $0.timetables.append(t) }
        model.setupPlan = nil; model.setupStep = 0; model.setupSchool = nil; model.section = .schedule; dismiss()
    }

    private func begin() {
        guard model.setupPlan == nil else { return }
        var p = SetupPlan(start: model.schoolToday)
        p.periods = SetupPlan.numberedPeriods(7)
        p.structure = SetupPlan.evenSlots(classSlots: 7, firstStart: 8 * 60, length: 50, gap: 5)
        p.resetDays(symbols: symbols)
        model.setupPlan = p
        model.setupStep = 0
    }

    // MARK: Chrome

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Set Up Your Timetable").deskFont(.title3, weight: .semibold)
                Spacer()
                Text("Your progress is kept if you close this.").deskFont(.callout).foregroundStyle(.secondary)
            }
            if model.setupSchool == nil {
            HStack(spacing: 6) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, name in
                    Button { model.setupStep = i } label: {
                        HStack(spacing: 5) {
                            Image(systemName: i < step ? "checkmark.circle.fill" : "\(i + 1).circle\(i == step ? ".fill" : "")")
                            Text(name)
                        }
                        .font(.callout.weight(i == step ? .semibold : .regular))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .foregroundStyle(i == step ? Theme.onAccent : Color.primary)
                        .background(i == step ? Theme.accent : Color.primary.opacity(0.07), in: Capsule())
                        .overlay(Capsule().strokeBorder(i == step ? Theme.accent : Color.primary.opacity(0.35)))
                    }.buttonStyle(.plain).accessibilityAddTraits(i == step ? .isSelected : [])
                }
            }
            }
        }.padding(14)
    }

    private var footer: some View {
        let errors = plan.wrappedValue.issues().filter(\.isError)
        return HStack {
            Button("Discard Setup…") { confirmDiscard = true }
            if step == 4, let first = errors.first { Label(first.message, systemImage: "xmark.octagon.fill").foregroundStyle(.red).deskFont(.callout) }
            Spacer()
            Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).help("Closes this window and keeps what you entered")
            if step > 0 { Button("Back") { if model.setupSchool != nil { plan.wrappedValue.periods = SetupPlan.numberedPeriods(7); model.setupSchool = nil }; model.setupStep = step - 1 } }
            if model.setupSchool != nil {
                Button("Create Timetable", action: finishSchool).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else if step < 4 {
                Button("Next") { model.setupStep = step + 1 }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!canAdvance)
            } else {
                Button("Create Timetable", action: finish).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!errors.isEmpty)
            }
        }.padding(12)
    }

    private var canAdvance: Bool {
        let p = plan.wrappedValue
        switch step {
        case 0: return !p.schoolWeekdays.isEmpty && !p.name.trimmingCharacters(in: .whitespaces).isEmpty
        case 1: return !p.periods.isEmpty && Set(p.periods.map { $0.label.lowercased() }).count == p.periods.count && !p.periods.contains { $0.label.isEmpty }
        case 2: return !p.structure.isEmpty
        default: return true
        }
    }

    // MARK: Steps

    private var basics: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 14) {
            if !Self.offers.isEmpty || ServicePlace.service != nil {
                EditorSection(title: "Is your school here?") {
                    HStack { if ServicePlace.service != nil { Button("Find Your School…") { finding = true }.sheet(isPresented: $finding) { SchoolFinder(model.data.timetables, today: model.schoolToday) { p, into in
                        // Into class times that are there already: nothing is left to say, and it can be undone.
                        if let into { let today = model.schoolToday; model.perform("Use School Schedule", announce: "Class times changed") { $0.take(p, into: into, today: today, now: Date()) }; model.setupPlan = nil; model.setupStep = 0; model.setupSchool = nil; model.section = .schedule; dismiss() } else { model.setupFound = p; take("found") }
                    } } }; ForEach(Self.offers, id: \.id) { s in Button(s.name) { take(s.id) } } }
                }
            }
            EditorSection(title: "How do your school's days work?") {
                Picker("Schedule type", selection: Binding(get: { p.wrappedValue.kind }, set: { p.wrappedValue.kind = $0; p.wrappedValue.resetDays(symbols: symbols) })) {
                    ForEach(Timetable.Starter.allCases, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.radioGroup)
                Text(description(p.wrappedValue.kind)).deskFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if p.wrappedValue.kind == .rotation {
                    Stepper("Days in the rotation: \(p.wrappedValue.rotationLength)", value: Binding(get: { p.wrappedValue.rotationLength }, set: { p.wrappedValue.rotationLength = $0; p.wrappedValue.resetDays(symbols: symbols) }), in: 2...12)
                }
            }
            EditorSection(title: "Which days is there school?") {
                WeekdayChips(selection: Binding(get: { p.wrappedValue.schoolWeekdays }, set: { p.wrappedValue.schoolWeekdays = $0; p.wrappedValue.resetDays(symbols: symbols) }))
            }
            EditorSection(title: "Term") {
                TextField("Name", text: p.name).scheduleField()
                DatePicker("Starts", selection: Binding(get: { model.date(p.wrappedValue.start) }, set: { p.wrappedValue.start = model.localDate($0); if p.wrappedValue.anchorDate < p.wrappedValue.start { p.wrappedValue.anchorDate = p.wrappedValue.start } }), displayedComponents: .date)
                Toggle("Has an end date", isOn: Binding(get: { p.wrappedValue.end != nil }, set: { p.wrappedValue.end = $0 ? p.wrappedValue.start.adding(days: 180) : nil }))
                if let end = p.wrappedValue.end { DatePicker("Ends", selection: Binding(get: { model.date(end) }, set: { p.wrappedValue.end = model.localDate($0) }), displayedComponents: .date) }
            }
            EditorSection(title: "Semesters, trimesters or quarters (optional)", help: "Skip this if your timetable is the same all year. You can add periods later from Schedule › Edit Day › Academic Periods.") {
                DisclosureGroup("Divide the year") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Divide into", selection: Binding(get: { p.wrappedValue.academicStarter }, set: { p.wrappedValue.academicStarter = $0 })) {
                            Text("Not divided").tag(AcademicStarter?.none)
                            ForEach(AcademicStarter.allCases, id: \.self) { Text($0.label).tag(AcademicStarter?.some($0)) }
                        }
                        if p.wrappedValue.academicStarter != nil {
                            if p.wrappedValue.end == nil { Label("Turn on “Has an end date” above so the year can be divided.", systemImage: "info.circle").deskFont(.callout).foregroundStyle(Theme.warm) }
                            Toggle("Start the rotation again at its first day in each period", isOn: p.restartEachPeriod)
                        }
                    }.padding(.top, 6)
                }
            }
            if model.data.preferences.schoolTimeZone == nil {
                EditorSection(title: "Time zone", help: "Class times are in your school's time zone, so they stay right when you travel.") {
                    ZonePicker(title: "Your school’s time zone", chosen: zoneID) { zoneID = $0 }
                }
            }
        }
    }

    private func description(_ kind: Timetable.Starter) -> String {
        switch kind {
        case .fixedDaily: return "Every school day has the same periods at the same times."
        case .weekly: return "Each weekday has its own schedule, repeating every week."
        case .alternatingDays: return "School days alternate between an A day and a B day."
        case .rotation: return "School days cycle through a set number of days, for example Day 1, Day 2, Day 3. The cycle moves on each school day, not each calendar day."
        case .alternatingWeeks: return "Week 1 and week 2 have different schedules and repeat."
        }
    }

    private var periodsStep: some View {
        let p = plan
        return EditorSection(title: "Which class is in each period?", help: "Do this once. Later you only say which periods a day has, and the classes fill in by themselves.") {
            PeriodsEditor(periods: p.periods, classes: p.classes)
        }
    }

    private var structureStep: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 14) {
            EditorSection(title: "Lay out a school day", help: "Define the shape of a day once: class slots with bell times, and the other things in it such as Lunch or Community Time. Which period goes in each class slot comes next.") {
                HStack(spacing: 14) {
                    Stepper("\(slotCount) class slots", value: $slotCount, in: 1...14)
                    MinutePicker(title: "First starts", minutes: $firstStart)
                    Stepper("\(length) min each", value: $length, in: 10...180, step: 5)
                    Stepper("\(gap) min between", value: $gap, in: 0...30)
                }
                HStack {
                    Button("Lay Out Class Slots") {
                        p.wrappedValue.structure = SetupPlan.evenSlots(classSlots: slotCount, firstStart: firstStart, length: length, gap: gap)
                        note = "Laid out \(slotCount) class slots. Add Lunch or other entries below, and adjust any time."
                    }
                    Text(p.wrappedValue.structure.isEmpty ? "" : "Replaces the entries below.").deskFont(.callout).foregroundStyle(Theme.warm)
                }
            }
            EditorSection(title: "The day", help: "Add Lunch, Community Time or anything else. Drag entries, or use the arrows, to put them in order.") {
                EntriesEditor(draft: Binding(get: { p.wrappedValue.structureTemplate }, set: { p.wrappedValue.setStructure($0) }),
                              context: Binding(get: { p.wrappedValue.context }, set: { p.wrappedValue.context = $0 }),
                              showPeriods: false, selection: $selection, note: $note)
                    .frame(height: 330)
                if let note { Label(note, systemImage: "info.circle").deskFont(.callout).foregroundStyle(.secondary) }
            }
        }
    }

    private var sequencesStep: some View {
        let p = plan
        let built = p.wrappedValue.build()
        return VStack(alignment: .leading, spacing: 14) {
            EditorSection(title: "Which periods are in each day?", help: "For each day, type its periods in order, for example “1 2 3 4 5” or “6 7 1 2 3”. They fill the class slots; Lunch and the other entries stay where they are. Nothing is assumed: a day can use any periods, in any order, even the same one twice.") {
                HStack {
                    Button("Fill Every Day In Order") { p.wrappedValue.fillSequentially() }
                        .help("Day 1 gets the first periods, day 2 carries on after them, wrapping round. Only if your school works that way.")
                    Text("Only if your school rotates in order. You can still change any day.").deskFont(.callout).foregroundStyle(.secondary)
                }
            }
            ForEach(Array(p.wrappedValue.days.enumerated()), id: \.element.id) { i, day in
                let slots = (day.structure ?? p.wrappedValue.structure).filter(\.isClassSlot).count
                let parsed = PeriodSequence.parse(day.sequenceText, periods: p.wrappedValue.periods)
                EditorSection(title: day.label) {
                    HStack {
                        TextField("1 2 3 4 5", text: Binding(get: { p.wrappedValue.days[i].sequenceText }, set: {
                            p.wrappedValue.days[i].sequenceText = $0
                            p.wrappedValue.days[i].sequence = PeriodSequence.parse($0, periods: p.wrappedValue.periods).periods
                        })).scheduleField().accessibilityLabel("Periods for \(day.label)")
                        Menu("Fill From…") {
                            ForEach(p.wrappedValue.periods) { period in
                                Button(period.displayName) {
                                    let seq = PeriodSequence.sequential(from: period.label, count: slots, periods: p.wrappedValue.periods)
                                    p.wrappedValue.days[i].sequence = seq; p.wrappedValue.days[i].sequenceText = PeriodSequence.text(seq)
                                }
                            }
                        }.fixedSize()
                    }
                    if !parsed.unknown.isEmpty {
                        Label("“\(parsed.unknown.joined(separator: ", "))” is not one of your periods.", systemImage: "xmark.octagon.fill").foregroundStyle(.red).deskFont(.callout)
                    } else if !day.sequenceText.isEmpty && parsed.periods.count != slots {
                        Label(parsed.periods.count > slots ? "\(parsed.periods.count) periods but only \(slots) class slots. The extra \(parsed.periods.count - slots) will not be used."
                              : "\(parsed.periods.count) periods for \(slots) class slots. The last \(slots - parsed.periods.count) will stay empty.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warm).deskFont(.callout)
                    } else if !day.sequenceText.isEmpty { Label("\(slots) of \(slots) slots filled", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent).deskFont(.callout) }
                    if built.templates.indices.contains(i) {
                        Text(built.entryTitles(built.templates[i]).joined(separator: "  ·  ")).deskFont(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var startStep: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 14) {
            if p.wrappedValue.kind == .rotation || p.wrappedValue.kind == .alternatingDays || p.wrappedValue.kind == .fixedDaily {
                EditorSection(title: "Where is the rotation?", help: "Pick any date you are sure of, such as the first day of school or today.") {
                    DatePicker("On this date", selection: Binding(get: { model.date(p.wrappedValue.anchorDate) }, set: { p.wrappedValue.anchorDate = model.localDate($0) }), displayedComponents: .date)
                    Picker("it is", selection: p.anchorPosition) {
                        ForEach(Array(p.wrappedValue.days.enumerated()), id: \.offset) { Text($1.label).tag($0) }
                    }
                }
            }
            EditorSection(title: "Holidays and breaks (optional)", help: "Pause: the rotation waits, and the next school day gets the day that was missed. Keep going: the rotation moves on as if the day had happened. You can add more later from Schedule.") {
                ForEach(p.wrappedValue.closures) { c in
                    HStack {
                        Text(c.name).fontWeight(.medium)
                        Text(verbatim: c.start == c.end ? "\(c.start)" : "\(c.start) to \(c.end)").foregroundStyle(.secondary)
                        Text(c.rotation == .pause ? "pauses the rotation" : "keeps the rotation going").deskFont(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) { p.wrappedValue.closures.removeAll { $0.id == c.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Remove \(c.name)")
                    }
                }
                HStack {
                    TextField("Name, for example Winter break", text: $closure.name).scheduleField()
                    DatePicker("From", selection: $closureFrom, displayedComponents: .date).labelsHidden()
                    DatePicker("To", selection: $closureTo, in: closureFrom..., displayedComponents: .date).labelsHidden()
                    Picker("Rotation", selection: $closure.rotation) { Text("Pause").tag(RotationEffect.pause); Text("Keep going").tag(RotationEffect.keep) }.labelsHidden().frame(width: 120)
                    Button("Add") {
                        p.wrappedValue.closures.append(ScheduleException(start: model.localDate(closureFrom), end: model.localDate(closureTo), name: closure.name.isEmpty ? "No school" : closure.name, kind: .closed, rotation: closure.rotation))
                        closure.name = ""
                    }
                }
            }
            let problems = p.wrappedValue.issues()
            if !problems.isEmpty {
                EditorSection(title: "Check") {
                    ForEach(Array(problems.enumerated()), id: \.offset) { _, i in
                        Label(i.message, systemImage: i.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill").foregroundStyle(i.isError ? Color.red : Theme.warm).deskFont(.callout)
                    }
                }
            }
        }
    }

    // MARK: Live preview

    private var preview: some View {
        let p = plan.wrappedValue
        let t = p.build()
        let zone = TimeZone(identifier: model.data.preferences.schoolTimeZone ?? zoneID) ?? .current
        let first = p.kind == .weekly || p.kind == .alternatingWeeks ? p.start : p.anchorDate
        let shown = (0..<30).map { first.adding(days: $0) }.map { t.resolve($0, zone: zone) }.filter(\.hasSchool).prefix(6)
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Preview").deskFont(.headline)
                ForEach(Array(shown), id: \.date) { day in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(model.date(day.date).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(day.label ?? "")").deskFont(.callout, weight: .semibold)
                        ForEach(day.blocks) { b in
                            HStack(spacing: 6) {
                                Circle().fill(Color(hex: b.colorHex)).frame(width: 7, height: 7)
                                Text(clockText(b.block.startMinute)).monospacedDigit().foregroundStyle(.secondary).frame(width: 62, alignment: .leading)
                                Text(b.title).lineLimit(1)
                                if let name = b.periodName, b.schoolClass != nil { Text(name.replacingOccurrences(of: "Period ", with: "P")).deskFont(.caption).foregroundStyle(.secondary) }
                            }.deskFont(.caption)
                        }
                    }
                    Divider()
                }
                if shown.isEmpty { Text("No school days yet.").foregroundStyle(.secondary) }
            }.padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func finish() {
        var made = plan.wrappedValue.buildAll()
        made[0].modifiedAt = Date()
        if model.data.preferences.schoolTimeZone == nil { model.setSchoolTimeZone(zoneID) }
        let count = made.count - 1
        model.perform("Add Timetable", announce: count > 0 ? "Timetable added with \(count) academic period\(count == 1 ? "" : "s")" : "Timetable added") { $0.timetables += made }
        model.setupPlan = nil; model.setupStep = 0
        model.section = .schedule
        dismiss()
    }
}

// MARK: Editing an existing timetable

struct TimetableEditSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var t: Timetable?
    @State private var originalLabels: [String] = []
    @State private var editingDay: UUID?
    @State private var activityDraft: TimetableActivity?
    @State private var activityIsNew = true
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Edit Timetable").deskFont(.title3, weight: .semibold); Spacer() }.padding(14)
            Divider()
            ScrollView {
                if t != nil {
                    VStack(alignment: .leading, spacing: 14) {
                        term
                        academic
                        EditorSection(title: "Periods and classes", help: periodsHelp) {
                            PeriodsEditor(periods: Binding(get: { t!.periods }, set: { t!.periods = $0 }), classes: Binding(get: { t!.classes }, set: { t!.classes = $0 }))
                        }
                        if t!.pattern == .rotation { rotation } else { weeks }
                        activities
                        special
                        anchorsAndExceptions
                        problems
                    }.padding(16)
                }
            }
            Divider()
            HStack {
                Button("Delete…", role: .destructive) { confirmDelete = true }
                Button((t?.archivedAt == nil) ? "Archive" : "Restore") { model.archiveTimetable(id, t?.archivedAt == nil); dismiss() }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!(t?.problems().filter(\.isError).isEmpty ?? true))
            }.padding(12)
        }
        .frame(width: 900, height: 740)
        .onAppear(perform: reload)
        .sheet(item: Binding(get: { editingDay.map { Wrapper(id: $0) } }, set: { editingDay = $0?.id }), onDismiss: reload) { w in
            DayEditorSheet(timetableID: id, templateID: w.id, date: nil).environment(model)
        }
        .sheet(item: $activityDraft) { _ in
            ActivityEditorSheet(activity: activityDraft ?? TimetableActivity(name: ""), isNew: activityIsNew) { saved in
                if let i = t?.activities.firstIndex(where: { $0.id == saved.id }) { t?.activities[i] = saved } else { t?.activities.append(saved) }
            }
        }
        .confirmationDialog("Delete this timetable?", isPresented: $confirmDelete) {
            Button("Delete Timetable", role: .destructive) { model.deleteTimetable(id); dismiss() }
        } message: {
            Text("Its classes, periods and special days are removed" + (childCount > 0 ? ", and the \(childCount) period\(childCount == 1 ? "" : "s") inside it become timetables of their own" : "") + ". You can undo this right after with ⌘Z. Your assignments and events are not touched.")
        }
    }

    private struct Wrapper: Identifiable { var id: UUID }

    private func reload() {
        t = model.resolvedTimetable(id)
        originalLabels = t?.periods.map(\.label) ?? []
    }

    /// Nested editors save what is here first, so nothing typed so far is lost when they open.
    private func openDay(_ templateID: UUID) { saveQuietly(); editingDay = templateID }

    private func saveQuietly() { if let t { model.saveTimetable(finalised(t), name: "Edit Timetable") ; originalLabels = t.periods.map(\.label) } }

    /// A period renamed here is renamed in every day that uses it.
    private func finalised(_ input: Timetable) -> Timetable {
        var t = input
        for (i, old) in originalLabels.enumerated() where t.periods.indices.contains(i) && t.periods[i].label != old {
            for a in t.templates.indices { for b in t.templates[a].blocks.indices where t.templates[a].blocks[b].period == old { t.templates[a].blocks[b].period = t.periods[i].label } }
        }
        t.modifiedAt = Date()
        return t
    }

    private func save() { if let t { model.saveTimetable(finalised(t), name: "Edit Timetable", announce: "Saved the timetable. Undo with ⌘Z.") }; dismiss() }

    // MARK: Sections

    private var term: some View {
        EditorSection(title: "Term") {
            TextField("Name", text: Binding(get: { t!.name }, set: { t!.name = $0 })).scheduleField()
            DatePicker("Starts", selection: Binding(get: { model.date(t!.start) }, set: { t!.start = model.localDate($0) }), displayedComponents: .date)
            Toggle("Has an end date", isOn: Binding(get: { t!.end != nil }, set: { t!.end = $0 ? t!.start.adding(days: 180) : nil }))
            if let end = t!.end { DatePicker("Ends", selection: Binding(get: { model.date(end) }, set: { t!.end = model.localDate($0) }), displayedComponents: .date) }
            Text("School days").deskFont(.subheadline, weight: .semibold)
            WeekdayChips(selection: Binding(get: { t!.schoolWeekdays }, set: { t!.schoolWeekdays = $0 })).disabled(locked)
            Picker("When a school day is removed", selection: Binding(get: { t!.defaultClosure }, set: { t!.defaultClosure = $0 })) {
                Text("Pause the rotation").tag(RotationEffect.pause)
                Text("Keep the rotation going").tag(RotationEffect.keep)
            }.disabled(locked)
            if locked { Text("Same as \(parentName). Turn on “Use its own school days and rotation” below to change them for this period.").deskFont(.caption).foregroundStyle(.secondary) }
        }
    }

    private var locked: Bool { t?.isInheriting == true && t?.ownsDays != true }
    private var parentName: String { model.data.timetables.first { $0.id == t?.parentID }?.name ?? "its parent" }
    private var childCount: Int { model.data.timetables.filter { $0.parentID == id && $0.archivedAt == nil }.count }

    private var periodsHelp: String {
        if t?.isInheriting == true { return "Which class is in each period. Changes here apply to \(t!.name) only; \(parentName) keeps its own." }
        if childCount > 0 { return "Which class is in each period. Changes here also reach the \(childCount) period\(childCount == 1 ? "" : "s") inside it that have not changed the same thing." }
        return "Which class is in each period. Changing one here changes every day that uses that period."
    }

    /// Only shown where it matters: a period inside another, or one that contains others.
    @ViewBuilder private var academic: some View {
        if t!.parentID != nil || childCount > 0 || t!.periodKind != nil {
            EditorSection(title: "Academic period", help: "Where \(t!.name) sits in the school year. A grading period needs no timetable of its own: leave everything inherited.") {
                if t!.parentID != nil {
                    Toggle("Takes its schedule, periods and classes from \(parentName)", isOn: Binding(get: { t!.inherits == true }, set: { t!.inherits = $0 ? true : nil }))
                    Text(t!.inherits == true ? "Only what you change here is kept for this period. Changes to \(parentName) reach it automatically."
                         : "This is a complete timetable of its own. Changes to \(parentName) do not reach it.").deskFont(.caption).foregroundStyle(.secondary)
                }
                if t!.isInheriting && t!.pattern == .rotation {
                    Picker("Rotation at its start", selection: Binding(get: { t!.restartRotation == true }, set: { t!.restartRotation = $0 ? true : nil })) {
                        Text("Carry on from the days before").tag(false)
                        Text("Start again at the first day").tag(true)
                    }.pickerStyle(.radioGroup).disabled(t!.ownsDays)
                    Toggle("Use its own school days and rotation", isOn: Binding(get: { t!.ownsDays }, set: { t!.ownDays = $0 ? true : nil }))
                }
                TextField("What it is called (optional)", text: Binding(get: { t!.periodKind ?? "" }, set: { t!.periodKind = $0.isEmpty ? nil : $0 }), prompt: Text("Semester, Quarter, Trimester…")).scheduleField()
                if childCount > 0 { Text("\(childCount) period\(childCount == 1 ? "" : "s") inside it. Manage them from Schedule › Edit Day › Academic Periods.").deskFont(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private var rotation: some View {
        EditorSection(title: "Rotation days", help: "Each day shows one schedule. Days that share a schedule change together; make a separate copy to edit one on its own.") {
            ForEach(t!.rotationDays) { day in
                let shared = t!.rotationDays.filter { $0.id != day.id && $0.templateID != nil && $0.templateID == day.templateID }.map(\.label)
                HStack {
                    TextField("Day name", text: Binding(get: { day.label }, set: { v in if let i = t!.rotationDays.firstIndex(where: { $0.id == day.id }) { t!.rotationDays[i].label = v } })).scheduleField().frame(width: 140).disabled(locked)
                    Picker("Schedule", selection: Binding(get: { day.templateID }, set: { v in if let i = t!.rotationDays.firstIndex(where: { $0.id == day.id }) { t!.rotationDays[i].templateID = v } })) {
                        Text("None").tag(UUID?.none)
                        ForEach(t!.templates) { Text($0.name).tag(UUID?.some($0.id)) }
                    }.labelsHidden().frame(width: 200).disabled(locked)
                    Button("Edit…") { if let id = day.templateID { openDay(id) } }.disabled(day.templateID == nil)
                    if !shared.isEmpty {
                        Text("shared with \(shared.joined(separator: ", "))").deskFont(.caption).foregroundStyle(Theme.warm)
                        Button("Make Separate Copy") { t = t!.unlinkingRotationDay(day.id) }.disabled(locked)
                    }
                    Spacer()
                    Button(role: .destructive) { t!.rotationDays.removeAll { $0.id == day.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).disabled(t!.rotationDays.count <= 1 || locked).accessibilityLabel("Remove day")
                }
            }
            HStack {
                Button {
                    let copy = (t!.templates.last ?? DayTemplate(name: "Day")).copy(named: "Day \(t!.rotationDays.count + 1)")
                    t!.templates.append(copy)
                    t!.rotationDays.append(RotationDay(label: copy.name, templateID: copy.id))
                } label: { Label("Add Rotation Day", systemImage: "plus") }.disabled(locked)
                Text("Starts as a copy of the last day.").deskFont(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var weeks: some View {
        EditorSection(title: "Weekly schedules") {
            Stepper("Weeks in the cycle: \(t!.cycleWeeks)", value: Binding(get: { t!.cycleWeeks }, set: { t!.cycleWeeks = $0 }), in: 1...6)
            ForEach(0..<t!.cycleWeeks, id: \.self) { week in
                ForEach(t!.schoolWeekdays.sorted(by: { ($0 + 5) % 7 < ($1 + 5) % 7 }), id: \.self) { weekday in
                    let key = Timetable.weeklyKey(week: week, weekday: weekday)
                    HStack {
                        Text("\(t!.cycleWeeks > 1 ? "Week \(week + 1) · " : "")\(Calendar.current.weekdaySymbols[weekday - 1])").frame(width: 160, alignment: .leading)
                        Picker("Schedule", selection: Binding(get: { t!.weeklyTemplates[key] }, set: { t!.weeklyTemplates[key] = $0 })) {
                            Text("None").tag(UUID?.none)
                            ForEach(t!.templates) { Text($0.name).tag(UUID?.some($0.id)) }
                        }.labelsHidden().frame(width: 220)
                        Button("Edit…") { if let id = t!.weeklyTemplates[key] { openDay(id) } }.disabled(t!.weeklyTemplates[key] == nil)
                    }
                }
            }
        }
    }

    private var activities: some View {
        EditorSection(title: "Custom entries", help: "Community Time, Assembly, Advisory… Make one here and add it to any day or special schedule.") {
            if t!.activities.isEmpty { Text("None yet. You can also make one while editing a day.").foregroundStyle(.secondary) }
            ForEach(t!.activities) { a in
                HStack {
                    Circle().fill(a.colorHex.map(Color.init(hex:)) ?? Color.secondary.opacity(0.5)).frame(width: 10, height: 10)
                    Text(a.name).fontWeight(.medium)
                    Text([a.defaultMinutes.map { "\($0) min" }, a.location].compactMap { $0 }.joined(separator: " · ")).deskFont(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Edit…") { activityIsNew = false; activityDraft = a }
                    Button(role: .destructive) { remove(a) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Remove \(a.name)")
                }
            }
            Button { activityIsNew = true; activityDraft = TimetableActivity(name: "", defaultMinutes: 30) } label: { Label("New Custom Entry…", systemImage: "plus") }
        }
    }

    /// Removing a custom entry also takes it out of the days that use it, so nothing is left pointing at it.
    private func remove(_ a: TimetableActivity) {
        t!.activities.removeAll { $0.id == a.id }
        for i in t!.templates.indices { t!.templates[i].blocks.removeAll { $0.activityID == a.id } }
    }

    private var special: some View {
        EditorSection(title: "Saved special schedules", help: "Early dismissal, assembly, exams. Apply one to a date from Schedule › Edit Day.") {
            let list = t!.specialTemplates
            if list.isEmpty { Text("None yet.").foregroundStyle(.secondary) }
            ForEach(list) { s in
                let uses = t!.usages(of: s.id).count
                HStack {
                    Text(s.name).fontWeight(.medium)
                    Text(uses == 0 ? "not used" : "used on \(uses) date\(uses == 1 ? "" : "s")").deskFont(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Edit…") { openDay(s.id) }
                    Button("Duplicate") { var c = s.copy(named: s.name + " copy"); c.special = true; t = t!.addingTemplate(c) }
                    Button(role: .destructive) { t!.templates.removeAll { $0.id == s.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).disabled(uses > 0).help(uses > 0 ? "Remove it from its dates first" : "Delete").accessibilityLabel("Delete \(s.name)")
                }
            }
            Button { var blank = DayTemplate(name: "New special schedule"); blank.special = true; t = t!.addingTemplate(blank); openDay(blank.id) } label: { Label("New Special Schedule…", systemImage: "plus") }
        }
    }

    private var anchorsAndExceptions: some View {
        EditorSection(title: "Rotation position and special days") {
            if t!.pattern == .rotation {
                ForEach(t!.anchors) { a in
                    HStack {
                        Text(verbatim: "From \(a.date) it is").foregroundStyle(.secondary)
                        Text(t!.rotationDays.indices.contains(a.position) ? t!.rotationDays[a.position].label : "position \(a.position + 1)").fontWeight(.medium)
                        Spacer()
                        Button(role: .destructive) { t!.anchors.removeAll { $0.id == a.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).disabled(t!.anchors.count <= 1).accessibilityLabel("Remove")
                    }
                }
                Divider()
            }
            if t!.exceptions.isEmpty { Text("No holidays or special days.").foregroundStyle(.secondary) }
            ForEach(t!.exceptions) { e in
                HStack {
                    Text(e.name).fontWeight(.medium)
                    Text(e.kind == .closed ? "No school" : e.kind == .special ? "Special schedule" : "Corrected day").deskFont(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: e.start == e.end ? "\(e.start)" : "\(e.start) to \(e.end)").foregroundStyle(.secondary)
                    Button(role: .destructive) { t = t!.removingException(e.id) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Remove \(e.name)")
                }
            }
        }
    }

    @ViewBuilder private var problems: some View {
        let found = t!.problems()
        if !found.isEmpty {
            EditorSection(title: "Check") {
                ForEach(Array(found.enumerated()), id: \.offset) { _, p in
                    Label(p.message, systemImage: p.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill").foregroundStyle(p.isError ? Color.red : Theme.warm).deskFont(.callout)
                }
            }
        }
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
            Text("Copy Into a New Period").deskFont(.headline)
            Text("This makes an independent copy of “\(old?.name ?? "")” for a new stretch of time, so you can change its classes or times without touching the old one. Past days do not change. To keep following the old one instead, add a period inside it from Academic Periods.")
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
        let all = model.data.timetables
        // An independent, complete copy of what the old period shows (inherited parts included).
        var term = old.detachedCopy(in: all, name: name, start: day, end: nil, parentID: old.parentID)
        let position = carryOn ? old.resolved(in: all).continuingPosition(on: day) : 0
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
