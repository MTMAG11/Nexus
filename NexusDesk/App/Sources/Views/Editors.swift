import SwiftUI
import NexusCore

struct EditorSheet: View {
    var editor: Editor
    var body: some View {
        switch editor {
        case .task(let t, let isNew): TaskEditor(base: t, isNew: isNew)
        case .assignment(let a, let isNew): AssignmentEditor(base: a, isNew: isNew)
        case .localEvent(let e, let isNew): EventEditor(local: e, isNewLocal: isNew)
        case .appleEvent(let e): EventEditor(apple: e)
        case .newEvent(let d): EventEditor(start: d)
        case .project(let p, let isNew): ProjectEditor(project: p, isNew: isNew)
        case .note(let n, let isNew): NoteEditor(note: n, isNew: isNew)
        case .session(let s, let isNew): SessionEditor(base: s, isNew: isNew)
        case .classBlock(let b): ClassBlockSheet(block: b)
        }
    }
}

/// Common sheet layout: a form above Delete / Cancel / Save.
private struct SheetFrame<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var canSave: Bool
    var height: CGFloat = 520
    var delete: (() -> Void)?
    var save: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Text(title).deskFont(.headline).padding(.top, 14)
            Form { content }.formStyle(.grouped)
            Divider()
            HStack {
                if let delete { Button("Delete", role: .destructive) { delete(); dismiss() } }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(); dismiss() }.keyboardShortcut("s").buttonStyle(.borderedProminent).disabled(!canSave)
            }
            .padding(12)
        }
        .frame(width: 540, height: height)
    }
}

private struct DueFields: View {
    @Binding var date: Date?
    @Binding var hasTime: Bool
    var body: some View {
        Toggle("Due date", isOn: Binding(get: { date != nil }, set: { on in
            date = on ? DueDate.dateOnly(picked: Date()) : nil
            if !on { hasTime = false }
        }))
        if let value = date {
            // A time is edited on the school's clock, as it is shown everywhere else. A date alone is that date on any clock.
            Group {
                if hasTime {
                    DatePicker("Date", selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .date)
                } else {
                    DateOnlyPicker("Date", date: Binding(get: { value }, set: { date = $0 }))
                }
                Toggle("At a specific time", isOn: Binding(get: { hasTime }, set: { on in
                    date = DueDate.setting(hasTime: on, on: value, hadTime: hasTime, school: Format.schoolCalendar)
                    hasTime = on
                }))
                if hasTime { DatePicker("Time", selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .hourAndMinute) }
            }
            .environment(\.timeZone, hasTime ? Format.school : .current)
        }
    }
}

/// Picks a date with no time. It shows the written day whatever zone the Mac is in.
struct DateOnlyPicker: View {
    let title: String
    @Binding var date: Date
    init(_ title: String, date: Binding<Date>) { self.title = title; _date = date }
    var body: some View {
        DatePicker(title, selection: Binding(get: { DueDate.pickerDate(date) }, set: { date = DueDate.repicked(date, picked: $0) }),
                   displayedComponents: .date)
    }
}

struct EstimateField: View {
    @Binding var minutes: Int?
    var body: some View {
        Picker("Estimated time", selection: $minutes) {
            Text("Not set").tag(Int?.none)
            ForEach(Array(Set([15, 30, 45, 60, 90, 120, 180, 240, 480] + [minutes].compactMap { $0 })).sorted(), id: \.self) { m in
                Text(m < 60 ? "\(m) min" : "\((Double(m) / 60).formatted()) h").tag(Int?.some(m))
            }
        }
    }
}

private struct PriorityField: View {
    @Binding var priority: Priority
    var body: some View {
        Picker("Priority", selection: $priority) { ForEach(Priority.allCases, id: \.self) { Text($0.label) } }
    }
}

struct TaskEditor: View {
    @Environment(AppModel.self) private var model
    var base: TaskItem
    var isNew: Bool
    @State private var draft: TaskItem

    init(base: TaskItem, isNew: Bool) {
        self.base = base
        self.isNew = isNew
        _draft = State(initialValue: base)
    }

    /// Open assignments, plus the one already linked even if it has since been finished.
    private var linkable: [Assignment] {
        model.data.assignments.filter { $0.deletedAt == nil && ($0.isOpen || $0.id == draft.assignmentID) }
            .sorted { ($0.dueDate ?? .distantFuture, $0.title) < ($1.dueDate ?? .distantFuture, $1.title) }
    }

    var body: some View {
        SheetFrame(title: isNew ? "New Task" : "Task", canSave: !draft.title.trimmingCharacters(in: .whitespaces).isEmpty, height: 600,
                   delete: isNew ? nil : { model.perform("Delete Task", announce: "Deleted “\(base.title)”") { d in
                       if let i = d.tasks.firstIndex(where: { $0.id == base.id }) { d.tasks[i].deletedAt = Date() } } },
                   save: save) {
            SwiftUI.Section {
                TextField("Title", text: $draft.title)
                TextField("Description", text: $draft.notes, axis: .vertical).lineLimit(3...8)
            }
            SwiftUI.Section {
                DueFields(date: $draft.dueDate, hasTime: $draft.hasTime)
                Picker("Repeats", selection: Binding(get: { draft.recurrence?.frequency }, set: { f in
                    draft.recurrence = f.map { RecurrenceRule(frequency: $0, interval: draft.recurrence?.interval ?? 1) }
                })) {
                    Text("Never").tag(RecurrenceRule.Frequency?.none)
                    ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
                }
                if let rule = draft.recurrence, rule.frequency != .weekdays {
                    Stepper("Every \(rule.interval)", value: Binding(get: { rule.interval }, set: { draft.recurrence?.interval = $0 }), in: 1...30)
                }
            }
            SwiftUI.Section {
                PriorityField(priority: $draft.priority)
                TextField("Category", text: $draft.category)
                Picker("Project", selection: $draft.projectID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.data.projects) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                Picker("Course", selection: $draft.courseID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.data.courses) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                EstimateField(minutes: $draft.estimatedMinutes)
            }
            SwiftUI.Section {
                Picker("For assignment", selection: Binding(get: { draft.assignmentID }, set: { id in
                    draft.assignmentID = id
                    if let id, let a = model.data.assignments.first(where: { $0.id == id }), draft.courseID == nil { draft.courseID = a.courseID }
                })) {
                    Text("Not linked").tag(UUID?.none)
                    ForEach(linkable) { a in
                        Text(a.title + (a.dueDate.map { " · due " + Format.due($0, hasTime: a.hasTime) } ?? "")).tag(UUID?.some(a.id))
                    }
                }
                if draft.hasTime, draft.dueDate != nil {
                    Toggle("Has a block of time", isOn: Binding(get: { draft.blockEnd != nil }, set: { on in
                        draft.blockEnd = on ? draft.dueDate.map { $0.addingTimeInterval(3600) } : nil
                    }))
                    if let due = draft.dueDate, let end = draft.blockEnd {
                        DatePicker("Until", selection: Binding(get: { end }, set: { draft.blockEnd = max($0, due.addingTimeInterval(900)) }),
                                   displayedComponents: [.hourAndMinute])
                    }
                }
            }
            if !isNew {
                SwiftUI.Section {
                    Toggle("Completed", isOn: Binding(get: { draft.isCompleted }, set: { draft.completedAt = $0 ? Date() : nil }))
                    LabeledContent("Source", value: base.source.label)
                    LabeledContent("Created", value: Format.stamp(base.createdAt))
                    LabeledContent("Modified", value: Format.stamp(base.modifiedAt))
                }
            }
        }
    }

    private func save() {
        model.perform(isNew ? "Add Task" : "Edit Task") { data in
            if isNew { data.tasks.append(draft) }
            else { TaskActions.saveEdit(draft, base: base, in: &data) }
        }
        if base.reminderID != nil || model.data.preferences.remindersExportListID != nil { Task { await model.syncReminders() } }
    }
}

struct AssignmentEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var base: Assignment
    var isNew: Bool
    @State private var draft: Assignment

    init(base: Assignment, isNew: Bool) {
        self.base = base
        self.isNew = isNew
        _draft = State(initialValue: base)
    }

    var body: some View {
        SheetFrame(title: isNew ? "New Assignment" : "Assignment", canSave: !draft.title.trimmingCharacters(in: .whitespaces).isEmpty,
                   height: 640,
                   delete: isNew ? nil : { model.perform("Delete Assignment", announce: "Deleted “\(base.title)”") { d in
                       if let i = d.assignments.firstIndex(where: { $0.id == base.id }) { d.assignments[i].deletedAt = Date() } } },
                   save: save) {
            if let current = model.data.assignments.first(where: { $0.id == base.id }), !current.conflicts.isEmpty {
                SwiftUI.Section("Sources disagree") {
                    ForEach(current.conflicts) { conflict in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(conflict.field.label, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm)
                            ForEach(conflict.values.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                                LabeledContent(key == "you" ? "Yours" : key) { Text(value).lineLimit(4) }
                            }
                            HStack {
                                Button("Keep Current") { resolve(conflict.field, nil) }
                                ForEach(SyncSource.allCases.filter { conflict.values[$0.label] != nil }, id: \.self) { source in
                                    Button("Use \(source.label)") { resolve(conflict.field, source) }
                                }
                            }
                        }
                    }
                }
            }
            SwiftUI.Section {
                TextField("Title", text: $draft.title)
                HStack {
                    TextField("Course", text: $draft.courseName)
                    Menu("") {
                        ForEach(model.data.courses) { c in Button(c.name) { draft.courseName = c.name; draft.courseID = c.id } }
                    }
                    .fixedSize()
                }
                TextField("Description", text: $draft.details, axis: .vertical).lineLimit(3...14)
                if base.hasPreviewOnly {
                    Hint("Only a preview of the description has been read. Sync it again from the extension, or open it in Schoology.")
                }
                TextField("Link", text: Binding(get: { draft.url ?? "" }, set: { draft.url = $0.isEmpty ? nil : $0 }))
                if let link = TextNormalize.webURL(draft.url), let url = URL(string: link) {
                    Link(link.contains("schoology.com") ? "Open in Schoology" : "Open assignment", destination: url)
                }
                ForEach(draft.resources, id: \.self) { r in
                    if let link = TextNormalize.webURL(r.url), let url = URL(string: link) { Link(destination: url) { Label(r.title.isEmpty ? r.url : r.title, systemImage: "paperclip") } }
                }
            }
            if let info = base.school { schoology(info) }
            SwiftUI.Section {
                DueFields(date: $draft.dueDate, hasTime: $draft.hasTime)
                PriorityField(priority: $draft.priority)
                EstimateField(minutes: $draft.estimatedMinutes)
                Toggle("Completed", isOn: Binding(get: { draft.isCompleted }, set: { draft.completedAt = $0 ? Date() : nil; draft.completionOrigin = $0 ? .you : nil }))
                Picker("Major assessment", selection: $draft.assessmentOverride) {
                    Text("Follow the category").tag(Bool?.none)
                    Text("Yes").tag(Bool?.some(true))
                    Text("No").tag(Bool?.some(false))
                }
                TextField("Your notes", text: $draft.notes, axis: .vertical).lineLimit(2...8)
            }
            if !isNew {
                SwiftUI.Section("Sync") {
                    LabeledContent("Added from", value: base.origin.label)
                    ForEach(SyncSource.allCases, id: \.self) { s in
                        if let state = base.source(s) { LabeledContent("\(s.label) last checked", value: Format.stamp(state.lastVerified)) }
                    }
                    LabeledContent("Last synchronised", value: Format.stamp(base.lastSyncedAt))
                    ForEach(base.lockedFields.sorted { $0.rawValue < $1.rawValue }, id: \.self) { field in
                        LabeledContent("\(field.label) is protected (you edited it)") {
                            Button("Resume Updates") {
                                model.perform("Resume Updates") { AssignmentActions.unlock(field, for: base.id, in: &$0) }
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
    }

    /// What Schoology's own pages say. Read-only: completion above is yours to decide.
    private func schoology(_ info: SchoologyInfo) -> some View {
        SwiftUI.Section("From Schoology") {
            if let folder = info.folder, !folder.isEmpty { LabeledContent("Folder", value: folder.joined(separator: " › ")) }
            if let category = info.category { LabeledContent("Category", value: category) }
            if let period = info.period { LabeledContent("Grading period", value: period) }
            if let submission = info.submission {
                LabeledContent("Submission") {
                    HStack {
                        Text(submission.label).foregroundStyle(submission == .submitted ? Color.secondary : Theme.warm)
                        if submission.handedIn && !draft.isCompleted { Button("Mark Done") { draft.completedAt = Date(); draft.completionOrigin = .you } }
                    }
                }
            }
            if let grade = info.grade { LabeledContent("Grade", value: grade) }
            if let checked = info.checkedAt { LabeledContent("Assignment page read", value: Format.stamp(checked)) }
        }
    }

    /// Resolving is immediate; reload so the draft matches.
    private func resolve(_ field: AssignmentField, _ source: SyncSource?) {
        model.perform("Resolve Conflict") { AssignmentActions.resolve(field, choosing: source, for: base.id, in: &$0) }
        dismiss()
    }

    private func save() {
        model.perform(isNew ? "Add Assignment" : "Edit Assignment") { data in
            var edited = draft
            if edited.courseName != base.courseName || isNew {
                edited.courseID = edited.courseName.trimmingCharacters(in: .whitespaces).isEmpty
                    ? nil : CourseDirectory.findOrCreate(edited.courseName, in: &data)
            }
            if isNew { data.assignments.append(edited) }
            else { AssignmentActions.saveEdit(edited, base: base, in: &data) }
        }
    }
}

struct EventEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let local: EventItem?
    private let apple: ExternalEvent?
    private let isNew: Bool
    @State private var draft: EventDraft
    @State private var category: EventCategory
    @State private var recurrence: RecurrenceRule.Frequency?
    @State private var weekdays: Set<Int>
    @State private var hasUntil: Bool
    @State private var until: Date
    @State private var scope = EditScope.all
    @State private var occurrence: Date?
    enum EditScope: String, CaseIterable { case this = "This event", following = "This and following events", all = "All events" }
    /// Empty string means a Nexus Desk event.
    @State private var calendarID: String

    init(local: EventItem, isNewLocal: Bool) {
        self.local = local
        apple = nil
        isNew = isNewLocal
        _draft = State(initialValue: EventDraft(title: local.title, start: local.start, end: local.end, allDay: local.allDay,
                                                location: local.location, notes: local.notes))
        _category = State(initialValue: local.category)
        _recurrence = State(initialValue: local.recurrence?.frequency)
        _weekdays = State(initialValue: Set(local.recurrence?.weekdays ?? []))
        _hasUntil = State(initialValue: local.recurrence?.until != nil)
        _until = State(initialValue: local.recurrence?.until ?? Calendar.current.date(byAdding: .month, value: 3, to: local.start) ?? local.start)
        _occurrence = State(initialValue: nil)
        _calendarID = State(initialValue: "")
    }
    init(apple: ExternalEvent) {
        local = nil
        self.apple = apple
        isNew = false
        _draft = State(initialValue: EventDraft(title: apple.title, start: apple.start, end: apple.end, allDay: apple.allDay,
                                                location: apple.location, notes: apple.notes))
        _category = State(initialValue: .personal)
        _recurrence = State(initialValue: nil)
        _weekdays = State(initialValue: [])
        _hasUntil = State(initialValue: false)
        _until = State(initialValue: Date())
        _occurrence = State(initialValue: nil)
        _calendarID = State(initialValue: apple.calendarID)
    }
    init(start: Date) {
        local = nil
        apple = nil
        isNew = true
        let cal = Calendar.current
        let rounded = cal.date(bySetting: .minute, value: 0, of: start) ?? start
        _draft = State(initialValue: EventDraft(start: rounded, end: rounded.addingTimeInterval(3600)))
        _category = State(initialValue: .personal)
        _recurrence = State(initialValue: nil)
        _weekdays = State(initialValue: [])
        _hasUntil = State(initialValue: false)
        _until = State(initialValue: cal.date(byAdding: .month, value: 3, to: rounded) ?? rounded)
        _occurrence = State(initialValue: nil)
        _calendarID = State(initialValue: "")
    }

    private var isRepeating: Bool { local?.recurrence != nil && occurrence != nil }
    private var fromFeed: Bool { local?.source == .ical }
    private var readOnly: Bool { fromFeed || apple?.editable == false }

    var body: some View {
        let writable = model.calendar.calendars().filter { $0.writable && model.data.preferences.selectedCalendarIDs.contains($0.id) }
        SheetFrame(title: isNew ? "New Event" : "Event",
                   canSave: !readOnly && !draft.title.trimmingCharacters(in: .whitespaces).isEmpty && draft.end >= draft.start,
                   height: 560, delete: isNew || apple?.editable == false ? nil : delete, save: save) {
            if fromFeed {
                SwiftUI.Section {
                    Label("From your Schoology feed. It updates automatically and can't be edited here.", systemImage: "lock")
                    Button("This Is Actually an Assignment") {
                        model.perform("Change to Assignment") { FeedImporter.reclassifyAsAssignment(eventID: local!.id, in: &$0) }
                        dismiss()
                    }
                }
            }
            SwiftUI.Section {
                TextField("Title", text: $draft.title)
                Toggle("All day", isOn: $draft.allDay)
                DatePicker("Starts", selection: Binding(get: { draft.start }, set: { new in
                    let duration = draft.end.timeIntervalSince(draft.start)
                    draft.start = new
                    draft.end = new.addingTimeInterval(duration)
                }), displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                DatePicker("Ends", selection: $draft.end, in: draft.start..., displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                TextField("Location", text: $draft.location)
                TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(2...8)
            }
            .disabled(readOnly)
            SwiftUI.Section {
                Picker("Calendar", selection: $calendarID) {
                    if apple == nil { Text("Nexus Desk").tag("") }
                    ForEach(writable) { Text("\($0.title) (\($0.account))").tag($0.id) }
                    if let apple, !writable.contains(where: { $0.id == apple.calendarID }) { Text(apple.calendarName).tag(apple.calendarID) }
                }
                .disabled(!isNew && local != nil)
                if calendarID.isEmpty {
                    Picker("Category", selection: $category) { ForEach(EventCategory.allCases, id: \.self) { Text($0.label) } }
                    if isRepeating {
                        Picker("Change", selection: $scope) { ForEach(EditScope.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    }
                    if !isRepeating || scope != .this {
                        Picker("Repeats", selection: $recurrence) {
                            Text("Never").tag(RecurrenceRule.Frequency?.none)
                            ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Optional($0)) }
                        }
                        if recurrence == .weekly {
                            HStack {
                                Text("On")
                                WeekdayChips(selection: Binding(get: { weekdays.sorted() }, set: { weekdays = Set($0) }))
                            }
                        }
                        if recurrence != nil {
                            Toggle("Stop repeating on a date", isOn: $hasUntil)
                            if hasUntil { DatePicker("Last day", selection: $until, displayedComponents: .date) }
                        }
                    }
                }
                if apple != nil { Hint("For a repeating Apple event, changes apply to this occurrence only.") }
            }
            .disabled(readOnly)
        }
        .onAppear {
            if local?.recurrence != nil, let start = model.occurrenceStart { occurrence = start; scope = .this }
            model.occurrenceStart = nil
        }
    }

    private func save() {
        if !calendarID.isEmpty {
            do { try model.calendar.save(draft, replacing: apple, calendarID: calendarID) }
            catch { model.errorMessage = error.localizedDescription }
            return
        }
        var event = local ?? EventItem(title: "", start: draft.start, end: draft.end)
        var rule = recurrence.map { RecurrenceRule(frequency: $0, interval: local?.recurrence?.interval ?? 1) }
        rule?.weekdays = recurrence == .weekly && !weekdays.isEmpty ? weekdays.sorted() : nil
        rule?.until = recurrence != nil && hasUntil ? Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: until) : nil
        if let local, let occurrence, local.recurrence != nil, scope != .all {
            // Editing part of a repeating series: the series itself keeps its other occurrences.
            let apply: (inout EventItem) -> Void = { e in
                e.title = draft.title; e.start = draft.start; e.end = draft.end; e.allDay = draft.allDay
                e.location = draft.location; e.notes = draft.notes; e.category = category
                e.recurrence = scope == .this ? nil : rule
            }
            model.perform("Edit Event") { data in
                if scope == .this { _ = EventSeries.detach(occurrence, of: local.id, in: &data, edit: apply) }
                else { _ = EventSeries.splitFuture(from: occurrence, of: local.id, in: &data, edit: apply) }
            }
            return
        }
        event.title = draft.title
        event.start = draft.start
        event.end = draft.end
        event.allDay = draft.allDay
        event.location = draft.location
        event.notes = draft.notes
        event.category = category
        event.recurrence = rule
        model.perform(isNew ? "Add Event" : "Edit Event") { data in
            if let i = data.events.firstIndex(where: { $0.id == event.id }) { data.events[i] = event } else { data.events.append(event) }
        }
    }

    private func delete() {
        if let apple {
            do { try model.calendar.delete(apple) } catch { model.errorMessage = error.localizedDescription }
        } else if let local, let occurrence, local.recurrence != nil, scope != .all {
            model.perform("Delete Event", announce: scope == .this ? "Removed this occurrence" : "Ended the series") { d in
                if scope == .this { EventSeries.skip(occurrence, of: local.id, in: &d) }
                else if let i = d.events.firstIndex(where: { $0.id == local.id }) { d.events[i].recurrence?.until = occurrence.addingTimeInterval(-1) }
            }
        } else if let local {
            model.perform("Delete Event", announce: "Deleted “\(local.title)”") { d in
                if let i = d.events.firstIndex(where: { $0.id == local.id }) { d.events[i].deletedAt = Date() }
            }
        }
    }
}

struct ProjectEditor: View {
    @Environment(AppModel.self) private var model
    @State var project: Project
    var isNew: Bool
    static let icons = ["folder.fill", "hammer.fill", "cpu.fill", "airplane", "book.fill", "paintbrush.fill", "music.note",
                        "figure.run", "leaf.fill", "star.fill", "gearshape.2.fill", "chevron.left.forwardslash.chevron.right"]

    var body: some View {
        SheetFrame(title: isNew ? "New Project" : "Edit Project", canSave: !project.name.trimmingCharacters(in: .whitespaces).isEmpty,
                   save: save) {
            TextField("Name", text: $project.name)
            TextField("Description", text: $project.details, axis: .vertical).lineLimit(2...6)
            LabeledContent("Icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30)), count: 6)) {
                    ForEach(Self.icons, id: \.self) { icon in
                        Image(systemName: icon)
                            .frame(width: 28, height: 28)
                            .background(Color(hex: project.colorHex).opacity(project.icon == icon ? 0.25 : 0), in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                            .onTapGesture { project.icon = icon }
                    }
                }
            }
            ColorSwatches(selection: $project.colorHex)
            Toggle("Has a deadline", isOn: Binding(get: { project.deadline != nil }, set: {
                project.deadline = $0 ? DueDate.dateOnly(LocalDate(Date(), zone: .current).adding(days: 14)) : nil
            }))
            if let deadline = project.deadline {
                DateOnlyPicker("Deadline", date: Binding(get: { deadline }, set: { project.deadline = $0 }))
            }
            if !isNew { Toggle("Archived", isOn: $project.archived) }
        }
    }

    private func save() {
        model.perform(isNew ? "Add Project" : "Edit Project") { data in
            if let i = data.projects.firstIndex(where: { $0.id == project.id }) {
                // Notes and milestones are edited on the project page, not here.
                var new = project
                new.notes = data.projects[i].notes
                new.milestones = data.projects[i].milestones
                data.projects[i] = new
            } else {
                data.projects.append(project)
            }
        }
        if isNew { model.selectedProjectID = project.id }
    }
}

struct NoteEditor: View {
    @Environment(AppModel.self) private var model
    @State var note: Note
    var isNew: Bool

    var body: some View {
        SheetFrame(title: isNew ? "New Note" : "Note", canSave: !(note.title + note.body).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   delete: isNew ? nil : { model.perform("Delete Note", announce: "Deleted “\(note.title)”") { d in d.notes.removeAll { $0.id == note.id } } }, save: save) {
            TextField("Title", text: $note.title)
            TextEditor(text: $note.body).frame(minHeight: 260)
            Picker("Project", selection: $note.projectID) {
                Text("None").tag(UUID?.none)
                ForEach(model.data.projects) { Text($0.name).tag(UUID?.some($0.id)) }
            }
        }
    }

    private func save() {
        var saved = note
        if saved.title.isEmpty { saved.title = String(saved.body.split(separator: "\n").first?.prefix(60) ?? "Note") }
        model.perform(isNew ? "Add Note" : "Edit Note") { data in
            if let i = data.notes.firstIndex(where: { $0.id == saved.id }) { data.notes[i] = saved } else { data.notes.append(saved) }
        }
    }
}

struct SessionEditor: View {
    @Environment(AppModel.self) private var model
    var base: WorkSession
    var isNew: Bool
    @State private var draft: WorkSession

    init(base: WorkSession, isNew: Bool) { self.base = base; self.isNew = isNew; _draft = State(initialValue: base) }

    private enum Target: Hashable { case none, assignment(UUID), task(UUID) }
    private var target: Binding<Target> {
        Binding(get: {
            if let a = draft.assignmentID { return .assignment(a) }
            if let t = draft.taskID { return .task(t) }
            return .none
        }, set: { value in
            draft.assignmentID = nil; draft.taskID = nil
            switch value {
            case .assignment(let id): draft.assignmentID = id
            case .task(let id): draft.taskID = id
            case .none: break
            }
        })
    }

    var body: some View {
        SheetFrame(title: isNew ? "New Work Session" : "Work Session", canSave: draft.end > draft.start, height: 520,
                   delete: isNew ? nil : { model.deleteSession(base.id) },
                   save: { model.saveSession(draft, isNew: isNew) }) {
            SwiftUI.Section {
                Picker("Working on", selection: target) {
                    Text("General work time").tag(Target.none)
                    ForEach(model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen }) { Text($0.title).tag(Target.assignment($0.id)) }
                    ForEach(model.data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted }) { Text($0.title).tag(Target.task($0.id)) }
                }
                TextField("Label (optional)", text: $draft.title)
            }
            SwiftUI.Section {
                DatePicker("Starts", selection: $draft.start)
                DatePicker("Ends", selection: $draft.end, in: draft.start...)
                LabeledContent("Planned", value: Workload.hours(draft.plannedMinutes))
                if let due = dueNote { Hint(due) }
            }
            SwiftUI.Section {
                Toggle("Done", isOn: Binding(get: { draft.isCompleted }, set: { draft.completedAt = $0 ? Date() : nil; if !$0 { draft.actualMinutes = nil } }))
                if draft.isCompleted {
                    Stepper(value: Binding(get: { draft.actualMinutes ?? draft.plannedMinutes }, set: { draft.actualMinutes = $0 }), in: 5...600, step: 5) {
                        Text("Time actually spent: \(Workload.hours(draft.actualMinutes ?? draft.plannedMinutes))")
                    }
                }
                TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(2...5)
            }
        }
    }

    /// Reminds, never blocks: a session can be after its deadline if that is what you want.
    private var dueNote: String? {
        let cal = Calendar.current
        let due: (Date?, Bool)? = draft.assignmentID.flatMap { id in model.data.assignments.first { $0.id == id }.map { ($0.dueDate, $0.hasTime) } }
            ?? draft.taskID.flatMap { id in model.data.tasks.first { $0.id == id }.map { ($0.dueDate, $0.hasTime) } }
        guard let due, let deadline = Workload.deadline(due.0, hasTime: due.1, calendar: cal), draft.end > deadline else { return nil }
        return "This ends after the deadline (\(Format.due(due.0 ?? deadline, hasTime: due.1)))."
    }
}
