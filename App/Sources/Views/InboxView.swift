import SwiftUI
import NexusCore

struct InboxView: View {
    @Environment(AppModel.self) private var model
    @State private var capture = ""

    /// Open tasks that haven't been given a date, project or course yet.
    static func inbox(_ data: AppData) -> [TaskItem] {
        data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted && $0.dueDate == nil && $0.projectID == nil && $0.courseID == nil }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        let items = Self.inbox(model.data)
        let notes = model.data.notes.sorted { $0.modifiedAt > $1.modifiedAt }
        VStack(spacing: 0) {
            PageHeader(title: "Inbox", subtitle: "Capture now, organise later") {
                Button { model.editor = .note(Note(title: ""), isNew: true) } label: { Label("New Note", systemImage: "square.and.pencil") }
            }
            VStack(alignment: .leading, spacing: 4) {
                TextField("What's on your mind?  Press Return to capture", text: $capture)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .onSubmit { model.capture(capture); capture = "" }
                CapturePreview(text: capture)
            }
            .padding(.horizontal, 24)
            List {
                SwiftUI.Section("Unsorted tasks (\(items.count))") {
                    if items.isEmpty { Hint("Inbox zero. Anything captured without a date or project lands here.") }
                    ForEach(items) { TaskRow(task: $0) }
                }
                SwiftUI.Section("Notes (\(notes.count))") {
                    if notes.isEmpty { Hint("Notes you write appear here.") }
                    ForEach(notes) { note in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.title).lineLimit(1)
                            Text(note.body.isEmpty ? "No text" : note.body).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hoverRow()
                        .onTapGesture { model.editor = .note(note, isNew: false) }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }
}
