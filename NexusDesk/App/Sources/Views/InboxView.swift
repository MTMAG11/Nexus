import SwiftUI
import NexusCore

/// Needs attention: what is late and what has not been placed yet, in one complete view. Today only points here.
struct InboxView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var capture = ""

    /// Open tasks that haven't been given a date, project or course yet.
    static func inbox(_ data: AppData) -> [TaskItem] {
        data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted && $0.dueDate == nil && $0.projectID == nil && $0.courseID == nil }
            .sorted { $0.createdAt > $1.createdAt }
    }

    static func overdueAssignments(_ data: AppData, now: Date, calendar: Calendar = .current) -> [Assignment] {
        data.assignments.filter { $0.deletedAt == nil && $0.isOverdue(now: now, calendar: calendar) }.sorted { ($0.dueDate ?? .distantPast) < ($1.dueDate ?? .distantPast) }
    }

    static func overdueTasks(_ data: AppData, now: Date, calendar: Calendar = .current) -> [TaskItem] {
        data.tasks.filter { $0.deletedAt == nil && $0.isOverdue(now: now, calendar: calendar) }.sorted { ($0.dueDate ?? .distantPast) < ($1.dueDate ?? .distantPast) }
    }

    /// The number shown beside the sidebar entry.
    static func count(_ data: AppData, now: Date, calendar: Calendar = .current) -> Int {
        overdueAssignments(data, now: now, calendar: calendar).count + overdueTasks(data, now: now, calendar: calendar).count + inbox(data).count
    }

    /// "2 overdue · 3 not placed": what the count in the sidebar is made of, so the page does not repeat it as a bare number.
    static func summary(late: Int, unplaced: Int) -> String {
        [late > 0 ? "\(late) overdue" : nil, unplaced > 0 ? "\(unplaced) not placed" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        let late = Self.overdueAssignments(model.data, now: model.now, calendar: model.schoolCalendar)
        let lateTasks = Self.overdueTasks(model.data, now: model.now, calendar: model.schoolCalendar)
        let items = Self.inbox(model.data)
        let notes = model.data.notes.sorted { $0.modifiedAt > $1.modifiedAt }
        let nothing = late.isEmpty && lateTasks.isEmpty && items.isEmpty
        VStack(spacing: 0) {
            PageHeader(title: "Needs attention", subtitle: nothing ? "" : Self.summary(late: late.count + lateTasks.count, unplaced: items.count)) {
                Button { model.editor = .note(Note(title: ""), isNew: true) } label: { Label("New Note", systemImage: "square.and.pencil") }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 9) {
                            Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(desk.muted)
                            TextField("Capture something", text: $capture, prompt: Text("Capture something, and give it a place later")).textFieldStyle(.plain).font(desk.font(14))
                        }.padding(.horizontal, 14).frame(height: 42).overlay(RoundedRectangle(cornerRadius: min(12, desk.style.controlCorner + 3), style: .continuous).strokeBorder(desk.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                            .onSubmit { model.capture(capture); capture = "" }
                        CapturePreview(text: capture)
                    }
                    if nothing {
                        DeskEmpty(icon: "checkmark.circle", title: "Nothing needs you", detail: "Nothing is late and everything you captured has a place.")
                    }
                    if !late.isEmpty || !lateTasks.isEmpty {
                        Card(title: Assignment.lateTitle(missing: late.filter(\.isReportedMissing).count, overdue: lateTasks.count + late.filter { !$0.isReportedMissing }.count), count: late.count + lateTasks.count) {
                            ForEach(late) { AssignmentRow(assignment: $0) }
                            ForEach(lateTasks) { TaskRow(task: $0) }
                        }
                    }
                    if !items.isEmpty {
                        Card(title: "Not placed yet", count: items.count) {
                            ForEach(items) { TaskRow(task: $0) }
                        }
                    }
                    if !notes.isEmpty {
                        Card(title: "Notes", count: notes.count) {
                            ForEach(notes) { note in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(note.title.isEmpty ? "Untitled" : note.title).lineLimit(1)
                                    if !note.body.isEmpty { Text(note.body).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(2) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .hoverRow()
                                .rowAction { model.editor = .note(note, isNew: false) }
                            }
                        }
                    }
                }
                .pageInset().padding(.bottom, 32)
            }
        }
    }
}
