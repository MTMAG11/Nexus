import SwiftUI
import NexusCore

/// A block being drawn on the timeline: where it is and how long, before it becomes anything.
struct QuickBlock: Equatable {
    var day: LocalDate
    var startMinute: Int
    var endMinute: Int
}

/// The small form that opens beside a block drawn on the timeline: an event or a to-do.
struct QuickAddForm: View {
    @Environment(AppModel.self) private var model
    var block: QuickBlock
    var zone: TimeZone
    var close: () -> Void

    enum Kind: String, CaseIterable, Identifiable { case event = "Event", todo = "To-do"; var id: String { rawValue } }
    @State private var kind = Kind.event
    @State private var title = ""
    @State private var start: Date
    @State private var end: Date
    @State private var location = ""
    @State private var notes = ""
    @State private var assignmentID: UUID?
    @FocusState private var titleFocused: Bool

    init(block: QuickBlock, zone: TimeZone, close: @escaping () -> Void) {
        self.block = block; self.zone = zone; self.close = close
        _start = State(initialValue: block.day.instant(minute: block.startMinute, in: zone))
        _end = State(initialValue: block.day.instant(minute: block.endMinute, in: zone))
    }

    private var openAssignments: [Assignment] {
        model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen }
            .sorted { ($0.dueDate ?? .distantFuture, $0.title) < ($1.dueDate ?? .distantFuture, $1.title) }
    }
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty && end > start }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $kind) { ForEach(Kind.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden()
            TextField(kind == .event ? "Event title" : "What needs doing?", text: $title)
                .textFieldStyle(.roundedBorder).deskFont(.title3)
                .focused($titleFocused)
                .onSubmit { if canSave { save() } }
            HStack {
                DatePicker("", selection: $start, displayedComponents: [.date, .hourAndMinute]).labelsHidden()
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                DatePicker("", selection: $end, displayedComponents: [.hourAndMinute]).labelsHidden()
            }
            .environment(\.timeZone, zone)
            if end <= start { Text("The end has to be after the start.").deskFont(.caption).foregroundStyle(.red) }
            if kind == .event {
                TextField("Location", text: $location).textFieldStyle(.roundedBorder)
            } else {
                Picker("For assignment", selection: $assignmentID) {
                    Text("Not linked").tag(UUID?.none)
                    ForEach(openAssignments) { a in
                        Text(a.title + (a.dueDate.map { " · due " + Format.due($0, hasTime: a.hasTime) } ?? "")).tag(UUID?.some(a.id))
                    }
                }
                if assignmentID != nil {
                    Text("Linking only connects them. Finishing this to-do does not mark the assignment done.")
                        .deskFont(.caption).foregroundStyle(.secondary)
                }
            }
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(1...3).textFieldStyle(.roundedBorder)
            HStack {
                if kind == .todo { Text("Appears on the Dashboard.").deskFont(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Add") { save() }.keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }
        .padding(16)
        .frame(width: 340)
        .onAppear { titleFocused = true }
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .event:
            var e = EventItem(title: name, start: start, end: end)
            e.location = location; e.notes = notes
            model.perform("Add Event", announce: "Added “\(name)”") { $0.events.append(e) }
        case .todo:
            var t = TaskItem(title: name, dueDate: start, hasTime: true)
            t.blockEnd = end; t.notes = notes
            if let id = assignmentID, let a = model.data.assignments.first(where: { $0.id == id }) {
                t.assignmentID = id; t.courseID = a.courseID
            }
            model.perform("Add To-do", announce: "Added “\(name)”") { $0.tasks.append(t) }
        }
        close()
    }
}
