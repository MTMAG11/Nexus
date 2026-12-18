import SwiftUI
import NexusCore

/// Edits one day's schedule: its entries, their order, bell times, periods and custom activities.
/// Used for a rotation day, a weekday, a saved special schedule, or one date.
struct DayEditorSheet: View {
    enum Scope: String, CaseIterable { case everywhere, thisDate }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var timetableID: UUID
    var templateID: UUID
    /// The date this was opened from, which makes "only this date" possible.
    var date: LocalDate?

    @State private var t: Timetable?
    @State private var loaded = false
    @State private var draft = DayTemplate(name: "")
    @State private var scope = Scope.everywhere
    @State private var sequenceText = ""
    @State private var selection: UUID?
    @State private var copying = false
    @State private var shiftMinutes = 5
    @State private var note: String?

    var body: some View {
        VStack(spacing: 0) {
            if let t, loaded {
                header(t)
                Divider()
                HStack(alignment: .top, spacing: 0) {
                    EntriesEditor(draft: $draft, context: Binding(get: { self.t ?? t }, set: { self.t = $0 }), selection: $selection, note: $note)
                    Divider()
                    tools(t).frame(width: 310)
                }
                Divider()
                footer(t)
            } else { Text("This schedule is no longer available.").padding(40) }
        }
        .frame(width: 960, height: 700)
        .onAppear(perform: load)
        .sheet(isPresented: $copying) { if let t { CopyFromSheet(timetable: t, into: draft) { draft = $0; note = "Copied. Nothing is saved until you press Save." } } }
    }

    // MARK: Header

    private func header(_ t: Timetable) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Edit Schedule").deskFont(.title3, weight: .semibold)
                TextField("Name", text: $draft.name).scheduleField().frame(maxWidth: 260)
                Spacer()
            }
            Text(usage(t)).deskFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let date {
                Picker("Apply changes to", selection: $scope) {
                    Text("Every date that uses this schedule (\(reach(t)))").tag(Scope.everywhere)
                    Text("Only \(model.date(date).formatted(.dateTime.weekday(.wide).month().day()))").tag(Scope.thisDate)
                }
                .pickerStyle(.radioGroup)
                Text(scope == .everywhere ? "The saved schedule changes, so every date shown above changes with it."
                     : "A separate copy is made for this one date. The saved schedule and every other date stay as they are.")
                    .deskFont(.callout).foregroundStyle(scope == .everywhere ? Theme.warm : .secondary)
            }
        }
        .padding(14)
    }

    private func usage(_ t: Timetable) -> String {
        let uses = t.usages(of: templateID)
        if uses.isEmpty { return "Not used by any day yet. Apply it to a date from Schedule, or pick it for a rotation day." }
        let parts = uses.map { use -> String in
            switch use {
            case .rotationDay(let label): return "every \(label)"
            case .weekday(let week, let weekday): return "\(t.cycleWeeks > 1 ? "week \(week + 1) " : "")\(Calendar.current.weekdaySymbols[weekday - 1])s"
            case .exception(_, let name, let start, let end): return "\(name) on \(start == end ? "\(model.date(start).formatted(.dateTime.month(.abbreviated).day()))" : "\(model.date(start).formatted(.dateTime.month(.abbreviated).day()))–\(model.date(end).formatted(.dateTime.month(.abbreviated).day()))")"
            }
        }
        return "Used by: " + parts.joined(separator: ", ") + (uses.count > 1 ? ". These days share this schedule, so changing it changes all of them." : ".") + academicScope(t)
    }

    /// Which academic period a change reaches, so editing never silently touches a wider stretch of the year.
    private func academicScope(_ t: Timetable) -> String {
        let all = model.data.timetables
        let kids = all.filter { $0.parentID == t.id && $0.archivedAt == nil }.count
        if t.isInheriting { return " Saved for \(t.name) only; \(all.first { $0.id == t.parentID }?.name ?? "its parent") keeps its own version." }
        if kids > 0 { return " This is \(t.name)'s schedule, so periods inside it that have not changed it follow." }
        return ""
    }

    private func reach(_ t: Timetable) -> String {
        let from = date ?? model.schoolToday
        let through = min(t.end ?? from.adding(days: 365), from.adding(days: 365))
        let n = t.dates(using: templateID, from: from, through: through, zone: model.schoolZone).count
        return "\(n) from this date on"
    }

    // MARK: Tools

    private func tools(_ t: Timetable) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                EditorSection(title: "Copy from another day", help: "Starts from a day you already set up. This makes an independent copy.") {
                    Button { copying = true } label: { Label("Copy From…", systemImage: "doc.on.doc") }
                }
                if draft.classSlotCount > 0 && !t.periods.isEmpty { sequenceSection(t) }
                EditorSection(title: "Shift times", help: "Moves bell times without changing the order.") {
                    HStack {
                        Stepper("\(shiftMinutes) min", value: $shiftMinutes, in: 1...120)
                    }
                    HStack {
                        Button("Earlier") { shift(-shiftMinutes) }
                        Button("Later") { shift(shiftMinutes) }
                    }
                    Text(selection == nil ? "Applies to the whole day." : "Applies from the selected entry to the end of the day.").deskFont(.caption).foregroundStyle(.secondary)
                }
                if let note { Label(note, systemImage: "info.circle").deskFont(.callout).foregroundStyle(Theme.warm) }
            }
            .padding(12)
        }
    }

    private func shift(_ minutes: Int) {
        let start = selection.flatMap { id in draft.sortedBlocks.firstIndex { $0.id == id } } ?? 0
        if let shifted = draft.shifting(from: start, by: minutes) { draft = shifted; note = nil }
        else { note = "That would overlap the entry before it, or leave the day, so nothing was shifted." }
    }

    private func sequenceSection(_ t: Timetable) -> some View {
        let parsed = PeriodSequence.parse(sequenceText, periods: t.periods)
        let result = draft.filled(with: parsed.periods, periods: t.periods)
        return EditorSection(title: "Period sequence", help: "The periods for this day's \(draft.classSlotCount) class slots, in order. Lunch, Community Time and other entries stay where they are.") {
            TextField("1 2 3 4 5", text: $sequenceText).scheduleField()
                .onSubmit(applySequence)
            if !sequenceText.isEmpty {
                if !parsed.unknown.isEmpty {
                    Label("“\(parsed.unknown.joined(separator: ", "))” is not one of your periods.", systemImage: "xmark.octagon.fill").foregroundStyle(.red).deskFont(.callout)
                } else {
                    Text(preview(result, t)).deskFont(.callout)
                    if !result.excess.isEmpty { Label("\(result.excess.count) more period\(result.excess.count == 1 ? "" : "s") than slots (\(result.excess.joined(separator: ", "))). They will not be used.", systemImage: "exclamationmark.triangle.fill").deskFont(.callout).foregroundStyle(Theme.warm) }
                    if result.unfilled > 0 { Label("\(result.unfilled) slot\(result.unfilled == 1 ? "" : "s") left as they are, because only \(parsed.periods.count) period\(parsed.periods.count == 1 ? " was" : "s were") given.", systemImage: "exclamationmark.triangle.fill").deskFont(.callout).foregroundStyle(Theme.warm) }
                    if result.replacedOverrides > 0 { Text("Replaces \(result.replacedOverrides) class chosen by hand.").deskFont(.caption).foregroundStyle(.secondary) }
                }
            }
            HStack {
                Button("Apply Sequence", action: applySequence).disabled(sequenceText.isEmpty || !parsed.unknown.isEmpty)
                Menu("Fill In Order From…") {
                    ForEach(t.periods) { p in Button(p.displayName) { fillSequentially(from: p.label, t) } }
                }.fixedSize()
            }
            Text("Type periods with spaces or commas. “6-3” means 6, 7, 1, 2, 3 and wraps round.").deskFont(.caption).foregroundStyle(.secondary)
        }
    }

    private func preview(_ result: AutofillResult, _ t: Timetable) -> String {
        let names = result.template.sortedBlocks.filter { $0.kind == .classPeriod && $0.activityID == nil }.map { b -> String in
            let period = t.period(b.period)
            return t.schoolClass(b.classID ?? period?.classID)?.name ?? period?.displayName ?? "—"
        }
        return "Will give: " + names.joined(separator: ", ")
    }

    private func applySequence() {
        guard let t else { return }
        let parsed = PeriodSequence.parse(sequenceText, periods: t.periods)
        guard parsed.unknown.isEmpty else { return }
        draft = draft.filled(with: parsed.periods, periods: t.periods).template
        note = "Applied. Press Save to keep it, or Cancel to discard."
    }

    private func fillSequentially(from label: String, _ t: Timetable) {
        let sequence = PeriodSequence.sequential(from: label, count: draft.classSlotCount, periods: t.periods)
        sequenceText = PeriodSequence.text(sequence)
        applySequence()
    }

    // MARK: Footer

    private func footer(_ t: Timetable) -> some View {
        let problems = problems(t)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(problems.prefix(3), id: \.self) { Label($0, systemImage: "exclamationmark.octagon.fill").deskFont(.callout).foregroundStyle(.red) }
                if problems.isEmpty, draft.sortedBlocks.contains(where: { $0.kind == .classPeriod && $0.activityID == nil && $0.period == nil && $0.classID == nil }) {
                    Text("Some class slots have no period yet. They show as “Class”.").deskFont(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Save", action: save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(!problems.isEmpty || draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(12)
    }

    private func problems(_ t: Timetable) -> [String] {
        var found: [String] = []
        let blocks = draft.sortedBlocks
        for b in blocks where b.endMinute <= b.startMinute || b.startMinute < 0 || b.endMinute > 24 * 60 {
            found.append("“\(t.effective(b).block.label)” has an end time that is not after its start.")
        }
        for (a, b) in zip(blocks, blocks.dropFirst()) where b.startMinute < a.endMinute {
            found.append("“\(t.effective(a).block.label)” and “\(t.effective(b).block.label)” overlap. Change a time or use Shift times.")
        }
        return found
    }

    private func load() {
        guard let found = model.resolvedTimetable(timetableID), let template = found.template(templateID) else { return }
        t = found
        loaded = true
        var d = template; d.blocks = template.sortedBlocks
        draft = d
        sequenceText = PeriodSequence.text(d.sequence.compactMap { $0 })
        scope = date != nil && found.usages(of: templateID).count > 1 || template.special == true ? .everywhere : .everywhere
    }

    private func save() {
        guard var result = t else { return }
        let zone = model.schoolZone
        let edited = draft
        if scope == .thisDate, let date { result = result.applyingEdit(edited, scope: .onlyOn(date), zone: zone) }
        else { result = result.applyingEdit(edited, scope: .allUses, zone: zone) }
        result.modifiedAt = Date()
        model.saveTimetable(result, name: "Edit Schedule", announce: scope == .thisDate ? "Changed just that date. Undo with ⌘Z." : "Saved “\(edited.name)”. Undo with ⌘Z.")
        dismiss()
    }
}


/// The list of entries in a day with everything for changing it: add, reorder, change times and periods, remove.
/// The same editor serves a rotation day, a special schedule, a date, and the daily structure in setup.
struct EntriesEditor: View {
    @Binding var draft: DayTemplate
    /// Supplies the periods, classes and activities. Activities made here are added to it.
    @Binding var context: Timetable
    var showPeriods = true
    @Binding var selection: UUID?
    @Binding var note: String?
    @State private var mode = ReorderMode.keepTimes
    @State private var activityDraft: TimetableActivity?
    @State private var activityIsNew = true

    var body: some View { content.sheet(item: $activityDraft) { _ in activitySheet } }

    private var content: some View {
        let t = context
        return VStack(spacing: 0) {
            HStack {
                Text("Entries").deskFont(.headline)
                Spacer()
                Picker("When moving", selection: $mode) {
                    Text("Times stay in place").tag(ReorderMode.keepTimes)
                    Text("Times move with the entry").tag(ReorderMode.carryTimes)
                }.fixedSize().help("Moving an entry either swaps places and leaves the bell times where they are, or lays the day out again using each entry's own length.")
                addMenu(t)
            }.padding(.horizontal, 14).padding(.vertical, 10)
            List(selection: $selection) {
                ForEach($draft.blocks) { $b in
                    EntryRow(block: $b, timetable: t, showPeriods: showPeriods, canMoveUp: index(of: b.id) > 0, canMoveDown: index(of: b.id) < draft.blocks.count - 1,
                             up: { move(b.id, by: -1) }, down: { move(b.id, by: 1) }, remove: { draft = draft.removing(b.id) },
                             duplicate: { duplicate(b.id) }, editActivity: { editActivity($0) })
                        .tag(b.id)
                }
                .onMove { source, destination in
                    guard let from = source.first else { return }
                    reorder(from: from, to: destination > from ? destination - 1 : destination)
                }
                if draft.blocks.isEmpty { Text("No entries yet. Use Add to put in a class slot or an activity.").foregroundStyle(.secondary) }
            }
            .listStyle(.inset)
            .onChange(of: draft.blocks.map { [$0.startMinute, $0.endMinute] }) { _, _ in
                // Times edited by hand keep the day in order.
                let sorted = draft.sortedBlocks
                if sorted.map(\.id) != draft.blocks.map(\.id) { draft.blocks = sorted }
            }
            .onMoveCommand { direction in
                guard let id = selection else { return }
                if direction == .up { move(id, by: -1) } else if direction == .down { move(id, by: 1) }
            }
        }
    }

    private func index(of id: UUID) -> Int { draft.blocks.firstIndex { $0.id == id } ?? 0 }

    private func reorder(from: Int, to: Int) {
        if let moved = draft.moving(from: from, to: to, mode: mode) { draft = moved; note = nil }
        else { note = "That would run past midnight, so it was not moved." }
    }
    private func move(_ id: UUID, by offset: Int) {
        let from = index(of: id), to = from + offset
        guard draft.blocks.indices.contains(to) else { return }
        reorder(from: from, to: to)
        selection = id
    }
    private func duplicate(_ id: UUID) {
        guard let i = draft.blocks.firstIndex(where: { $0.id == id }) else { return }
        var copy = draft.blocks[i]; copy.id = UUID()
        let length = copy.endMinute - copy.startMinute
        copy.startMinute = draft.blocks[i].endMinute; copy.endMinute = min(24 * 60, copy.startMinute + length)
        if copy.endMinute > copy.startMinute { draft = draft.appending(copy, at: i + 1) }
    }

    private func addMenu(_ t: Timetable) -> some View {
        Menu {
            Button("Class slot") { add(TimetableBlock(label: "Class", kind: .classPeriod, startMinute: 0, endMinute: 0), minutes: 50) }
            Divider()
            if !t.activities.isEmpty {
                ForEach(t.activities) { a in Button(a.name) { addActivity(a) } }
                Divider()
            }
            ForEach([("Lunch", BlockKind.lunch, 30), ("Break", .breakTime, 10), ("Advisory", .advisory, 20), ("Free period", .free, 50), ("Assembly", .other, 45)], id: \.0) { name, kind, minutes in
                if !t.activities.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    Button("\(name) (new)") { addActivity(TimetableActivity(name: name, kind: kind, defaultMinutes: minutes), isNew: true) }
                }
            }
            Divider()
            Button("New Custom Entry…") { activityIsNew = true; activityDraft = TimetableActivity(name: "", kind: .other, defaultMinutes: 30) }
        } label: { Label("Add", systemImage: "plus") }
        .fixedSize()
    }

    private func addActivity(_ a: TimetableActivity, isNew: Bool = false) {
        if isNew { context.activities.append(a) }
        var b = TimetableBlock(label: a.name, kind: a.kind, startMinute: 0, endMinute: 0)
        b.activityID = a.id
        add(b, minutes: a.defaultMinutes ?? 30)
    }

    private func add(_ block: TimetableBlock, minutes: Int) {
        var b = block
        guard let slot = draft.nextSlot(minutes: minutes) else { note = "There is no room left in the day for that."; return }
        b.startMinute = slot.start; b.endMinute = slot.end
        draft = draft.appending(b)
        selection = b.id
    }

    private func editActivity(_ id: UUID) {
        guard let a = context.activity(id) else { return }
        activityIsNew = false; activityDraft = a
    }

    private var activitySheet: some View {
        ActivityEditorSheet(activity: activityDraft ?? TimetableActivity(name: ""), isNew: activityIsNew) { saved in
            if let i = context.activities.firstIndex(where: { $0.id == saved.id }) { context.activities[i] = saved } else { context.activities.append(saved) }
            if activityIsNew { addActivity(saved) }
        }
    }
}

// MARK: Rows

private struct EntryRow: View {
    @Binding var block: TimetableBlock
    var timetable: Timetable
    var showPeriods = true
    var canMoveUp: Bool
    var canMoveDown: Bool
    var up: () -> Void
    var down: () -> Void
    var remove: () -> Void
    var duplicate: () -> Void
    var editActivity: (UUID) -> Void

    var body: some View {
        let resolved = timetable.effective(block)
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true).help("Drag to reorder")
            Circle().fill(Color(hex: resolved.activity?.colorHex ?? resolved.schoolClass?.colorHex ?? "#8B8D98")).frame(width: 10, height: 10).accessibilityHidden(true)
            content(resolved)
            Spacer(minLength: 4)
            MinutePicker(title: "Starts", minutes: $block.startMinute).labelsHidden().fixedSize()
            Text("to").foregroundStyle(.secondary)
            MinutePicker(title: "Ends", minutes: $block.endMinute).labelsHidden().fixedSize()
            Button(action: up) { Image(systemName: "chevron.up") }.buttonStyle(.borderless).disabled(!canMoveUp).accessibilityLabel("Move up").help("Move up")
            Button(action: down) { Image(systemName: "chevron.down") }.buttonStyle(.borderless).disabled(!canMoveDown).accessibilityLabel("Move down").help("Move down")
            Button(role: .destructive, action: remove) { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Remove entry").help("Remove")
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("Move Up", action: up).disabled(!canMoveUp)
            Button("Move Down", action: down).disabled(!canMoveDown)
            Button("Duplicate", action: duplicate)
            if let id = block.activityID { Button("Edit Entry…") { editActivity(id) } }
            Divider()
            Button("Remove", role: .destructive, action: remove)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Move up") { if canMoveUp { up() } }
        .accessibilityAction(named: "Move down") { if canMoveDown { down() } }
    }

    @ViewBuilder private func content(_ resolved: (block: TimetableBlock, schoolClass: SchoolClass?, activity: TimetableActivity?, periodName: String?)) -> some View {
        if let id = block.activityID {
            Button { editActivity(id) } label: { Text(resolved.block.label).fontWeight(.medium) }.buttonStyle(.link).help("Edit this entry")
            if let place = resolved.activity?.location ?? resolved.block.room, !place.isEmpty { Text(place).deskFont(.caption).foregroundStyle(.secondary) }
        } else if block.kind == .classPeriod && !showPeriods {
            Text("Class slot").fontWeight(.medium)
            Text("filled from each day's period sequence").deskFont(.caption).foregroundStyle(.secondary)
        } else if block.kind == .classPeriod {
            Picker("Period", selection: Binding(get: { block.period ?? "" }, set: { block.period = $0.isEmpty ? nil : $0; block.classID = nil })) {
                Text("No period yet").tag("")
                ForEach(timetable.periods) { p in
                    Text(p.displayName + (timetable.schoolClass(p.classID).map { " · \($0.name)" } ?? "")).tag(p.label)
                }
                if let stray = block.period, timetable.period(stray) == nil { Text("Period \(stray) (not in list)").tag(stray) }
            }.labelsHidden().frame(width: 230)
            if block.classID != nil { Text("class chosen by hand").deskFont(.caption).foregroundStyle(Theme.warm) }
            Menu {
                Button("Use the period's class") { block.classID = nil }.disabled(block.classID == nil)
                Divider()
                ForEach(timetable.classes) { c in Button("Use \(c.name) in this slot only") { block.classID = c.id } }
            } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize().help("Choose a different class for just this slot")
        } else {
            TextField("Name", text: $block.label).scheduleField().frame(width: 150)
        }
    }
}

// MARK: Activities

struct ActivityEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var activity: TimetableActivity
    var isNew: Bool
    var save: (TimetableActivity) -> Void
    @State private var hasColor = false
    @State private var hasDuration = true
    @State private var color = Color.gray

    init(activity: TimetableActivity, isNew: Bool, save: @escaping (TimetableActivity) -> Void) {
        _activity = State(initialValue: activity); self.isNew = isNew; self.save = save
        _hasColor = State(initialValue: activity.colorHex != nil)
        _hasDuration = State(initialValue: activity.defaultMinutes != nil)
        _color = State(initialValue: activity.colorHex.map(Color.init(hex:)) ?? .gray)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "New Custom Entry" : "Edit Entry").deskFont(.headline)
            Text("Name it once, then add it to any day or special schedule. Changing it here changes it everywhere it is used.").deskFont(.callout).foregroundStyle(.secondary)
            Form {
                TextField("Name", text: $activity.name, prompt: Text("Community Time"))
                Toggle("Colour", isOn: $hasColor)
                if hasColor { ColorPicker("Colour", selection: $color, supportsOpacity: false).labelsHidden() }
                Toggle("Usual length", isOn: $hasDuration)
                if hasDuration { Stepper("\(activity.defaultMinutes ?? 30) minutes", value: Binding(get: { activity.defaultMinutes ?? 30 }, set: { activity.defaultMinutes = $0 }), in: 5...240, step: 5) }
                TextField("Location", text: Binding(get: { activity.location ?? "" }, set: { activity.location = $0.isEmpty ? nil : $0 }))
                TextField("Notes", text: Binding(get: { activity.notes ?? "" }, set: { activity.notes = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(1...4)
                DisclosureGroup("More") {
                    Toggle("Keep it off Calendar", isOn: Binding(get: { activity.isQuiet }, set: { activity.isQuiet = $0 }))
                    Text("For breaks and free time you would rather not see in Calendar. Schedule still shows it.").deskFont(.caption).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") {
                    activity.colorHex = hasColor ? color.hex : nil
                    if !hasDuration { activity.defaultMinutes = nil }
                    activity.name = activity.name.trimmingCharacters(in: .whitespaces)
                    save(activity); dismiss()
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(activity.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20).frame(width: 460, height: 460)
    }
}

// MARK: Copy

struct CopyFromSheet: View {
    @Environment(\.dismiss) private var dismiss
    var timetable: Timetable
    var into: DayTemplate
    var done: (DayTemplate) -> Void
    @State private var sourceID: UUID?
    @State private var entries = true
    @State private var times = true
    @State private var sequence = true

    var body: some View {
        let sources = timetable.templates.filter { $0.id != into.id }
        let source = sources.first { $0.id == sourceID } ?? sources.first
        VStack(alignment: .leading, spacing: 12) {
            Text("Copy From Another Day").deskFont(.headline)
            if sources.isEmpty { Text("There is no other day to copy from yet.").foregroundStyle(.secondary) }
            else {
                Picker("Copy from", selection: Binding(get: { source?.id }, set: { sourceID = $0 })) {
                    ForEach(sources) { s in Text(label(s)).tag(UUID?.some(s.id)) }
                }
                Text("Choose what to copy").deskFont(.subheadline, weight: .semibold)
                Toggle("Entries: class slots, Lunch, Community Time and the rest, in order", isOn: $entries)
                Toggle("Start and end times", isOn: $times)
                Toggle("Which period is in each class slot", isOn: $sequence)
                Text(entries ? "This replaces the entries of “\(into.name)”." : "Only the parts you choose change. Entries stay as they are.")
                    .deskFont(.callout).foregroundStyle(entries && !into.blocks.isEmpty ? Theme.warm : .secondary)
                Text("A copy is independent: editing it later never changes “\(source?.name ?? "")”. To make days share one schedule, choose the same schedule for them in the rotation editor.").deskFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Copy") {
                    guard let source else { return }
                    var options: CopyOptions = []
                    if entries { options.insert(.entries) }; if times { options.insert(.times) }; if sequence { options.insert(.sequence) }
                    done(into.copying(from: source, options, periods: timetable.periods)); dismiss()
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(source == nil || (!entries && !times && !sequence))
            }
        }
        .padding(20).frame(width: 520, height: 400)
    }

    private func label(_ s: DayTemplate) -> String {
        let uses = timetable.usages(of: s.id)
        if case .rotationDay(let d)? = uses.first { return "\(s.name) (\(d))" }
        return s.special == true ? "\(s.name) (special schedule)" : s.name
    }
}
