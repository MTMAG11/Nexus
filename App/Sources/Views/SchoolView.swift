import SwiftUI
import NexusCore

struct SchoolView: View {
    @Environment(AppModel.self) private var model
    @State private var showCompleted = false
    @State private var showEarlier = false
    @State private var editingCourse: Course?

    var body: some View {
        let all = model.data.assignments.filter { $0.deletedAt == nil }
        let courses = model.data.courses.filter { !$0.archived }.sorted { $0.name < $1.name }
        let selected = all.filter { model.selectedCourseID == nil || $0.courseID == model.selectedCourseID }
        let review = selected.filter { !$0.conflicts.isEmpty }
        let open = selected.filter { $0.isOpen && $0.conflicts.isEmpty }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let earlier = selected.filter { $0.isArchived && $0.conflicts.isEmpty }.sorted { ($0.dueDate ?? .distantPast) > ($1.dueDate ?? .distantPast) }
        let done = selected.filter(\.isCompleted).sorted { $0.completedAt! > $1.completedAt! }

        VStack(spacing: 0) {
            PageHeader(title: "School", subtitle: subtitle) {
                if model.hasFeedURL {
                    Button { Task { await model.syncFeed() } } label: {
                        if model.syncingFeed { ProgressView().controlSize(.small) }
                        else { Label("Sync", systemImage: "arrow.clockwise") }
                    }
                    .disabled(model.syncingFeed)
                } else {
                    Button("Connect Schoology") { model.section = .settings }
                }
                Button { model.newAssignment(course: model.course(model.selectedCourseID)) } label: { Label("New Assignment", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            if let error = model.feedError {
                Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 6)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    courseCard(nil, all)
                    ForEach(courses) { course in
                        courseCard(course, all)
                            .contextMenu {
                                Button("Edit Course…") { editingCourse = course }
                            }
                    }
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 8)

            if selected.isEmpty {
                ContentUnavailableView("No assignments yet", systemImage: "graduationcap",
                                       description: Text("Connect your Schoology calendar feed or the browser extension in Settings, or add one by hand."))
            } else {
                List {
                    if !review.isEmpty {
                        SwiftUI.Section("Needs review") { ForEach(review) { AssignmentRow(assignment: $0) } }
                    }
                    SwiftUI.Section("Open (\(open.count))") {
                        if open.isEmpty { Hint("Nothing outstanding.") }
                        ForEach(open) { AssignmentRow(assignment: $0) }
                    }
                    if !earlier.isEmpty {
                        SwiftUI.Section {
                            if showEarlier { ForEach(earlier) { AssignmentRow(assignment: $0) } }
                        } header: {
                            Button("\(showEarlier ? "Hide" : "Show") earlier (\(earlier.count))") { withAnimation { showEarlier.toggle() } }
                                .buttonStyle(.link)
                                .help("Work that was already more than two weeks old when it was first imported.")
                        }
                    }
                    if !done.isEmpty {
                        SwiftUI.Section {
                            if showCompleted { ForEach(done) { AssignmentRow(assignment: $0) } }
                        } header: {
                            Button("\(showCompleted ? "Hide" : "Show") completed (\(done.count))") { withAnimation { showCompleted.toggle() } }
                                .buttonStyle(.link)
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .sheet(item: $editingCourse) { CourseEditor(course: $0).environment(model) }
    }

    private var subtitle: String {
        guard model.hasFeedURL else { return "Schoology calendar not connected" }
        return "Feed last synced \(Format.stamp(SyncHistory.lastSuccess(.ical, in: model.data)))"
    }

    private func courseCard(_ course: Course?, _ all: [Assignment]) -> some View {
        let mine = course.map { c in all.filter { $0.courseID == c.id } } ?? all
        let open = mine.filter(\.isOpen)
        let next = open.compactMap(\.dueDate).filter { $0 >= model.now }.min()
        let color = Color(hex: course?.colorHex ?? "#5B5BD6")
        let selected = model.selectedCourseID == course?.id
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { model.selectedCourseID = course?.id }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(course?.name ?? "All courses").font(.callout.weight(.semibold)).lineLimit(1)
                Text("\(open.count) open" + (next.map { " · next \(Format.day($0))" } ?? "")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(width: 190, alignment: .leading)
            .background(color.opacity(selected ? 0.2 : 0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color.opacity(selected ? 0.8 : 0.15), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}

struct CourseEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var course: Course

    var body: some View {
        Form {
            TextField("Name", text: $course.name)
            ColorSwatches(selection: $course.colorHex)
            Toggle("Hide from course list", isOn: $course.archived)
            Menu("Merge another course into this one") {
                ForEach(model.data.courses.filter { $0.id != course.id }) { other in
                    Button(other.name) { merge(other) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 260)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save(); dismiss() }.disabled(course.name.isEmpty) }
        }
    }

    private func save() {
        model.edit { data in
            guard let i = data.courses.firstIndex(where: { $0.id == course.id }) else { return }
            var new = course
            // The old name stays an alias so later imports still find this course.
            let old = data.courses[i].name
            if old != new.name && !new.aliases.contains(old) { new.aliases.append(old) }
            data.courses[i] = new
            for j in data.assignments.indices where data.assignments[j].courseID == new.id && !data.assignments[j].lockedFields.contains(.courseName) {
                data.assignments[j].courseName = new.name
            }
        }
    }

    private func merge(_ other: Course) {
        model.edit { data in
            guard let i = data.courses.firstIndex(where: { $0.id == course.id }) else { return }
            data.courses[i].aliases += [other.name] + other.aliases
            let name = data.courses[i].name
            for j in data.assignments.indices where data.assignments[j].courseID == other.id {
                data.assignments[j].courseID = course.id
                data.assignments[j].courseName = name
            }
            for j in data.tasks.indices where data.tasks[j].courseID == other.id { data.tasks[j].courseID = course.id }
            data.courses.removeAll { $0.id == other.id }
        }
        dismiss()
    }
}

struct ColorSwatches: View {
    @Binding var selection: String
    var body: some View {
        HStack {
            Text("Color")
            Spacer()
            ForEach(Palette.colors, id: \.self) { hex in
                Circle().fill(Color(hex: hex)).frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(.primary, lineWidth: selection == hex ? 2 : 0))
                    .onTapGesture { selection = hex }
                    .accessibilityLabel("Color \(hex)")
            }
        }
    }
}
