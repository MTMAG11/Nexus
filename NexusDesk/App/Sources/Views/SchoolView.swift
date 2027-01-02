import SwiftUI
import NexusCore

struct SchoolView: View {
    @Environment(AppModel.self) private var model
    @State private var selection = Set<UUID>()
    @State private var query = ""
    @State private var editingCourse: Course?
    @State private var assessmentsOnly = false

    var body: some View {
        @Bindable var model = model
        let all = model.data.assignments.filter { $0.deletedAt == nil }
        let filter = model.assignmentFilter
        let groups = AssignmentGroup.make(all, filter: filter, courseID: model.selectedCourseID, query: query,
                                          assessmentsOnly: assessmentsOnly, now: model.now, calendar: model.schoolCalendar)
        let handedIn = Set(all.filter { $0.awaitingYourTick && (model.selectedCourseID == nil || $0.courseID == model.selectedCourseID) }.map(\.id))
        // Only what is on screen can be acted on.
        let selected = selection.intersection(groups.flatMap { $0.items.map(\.id) })

        VStack(spacing: 0) {
            if model.selectedCourseID == nil {
            PageHeader(title: "Courses", subtitle: subtitle) {
                TextField("Filter", text: $query).textFieldStyle(.roundedBorder).frame(minWidth: 80, idealWidth: 160, maxWidth: 160)
                if model.hasFeedURL {
                    Button { Task { await model.syncFeed(announce: true) } } label: {
                        if model.syncingFeed { ProgressView().controlSize(.small) }
                        else { Label("Sync", systemImage: "arrow.clockwise") }
                    }
                    .disabled(model.syncingFeed)
                } else {
                    if !model.school.isIn { Button("Sign in to Schoology") { model.school.isSigningIn = true } }
                }
                newAssignment
            }
            }
            if let error = model.feedError {
                Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 6)
            }
            if model.selectedCourseID == nil {
                CoursesOverview { editingCourse = $0 }
            } else {
            if let course = model.course(model.selectedCourseID) {
                if model.school.hasPages, !(model.school.tab == "work" && model.school.path.isEmpty) { CourseWorkspace(course: course) { editingCourse = course } }
                else {
                    CourseHeader(course: course) { editingCourse = course }.padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 16)
                    if model.school.hasPages { CourseTabs(course: course).padding(.horizontal, 28).padding(.bottom, 12) } else { SchoolDoor().padding(.horizontal, 28).padding(.bottom, 10) }
                }
            }
            if !model.school.hasPages || model.school.tab == "work" && model.school.path.isEmpty {
            HStack {
                Picker("Show", selection: $model.assignmentFilter) {
                    ForEach(AssignmentFilter.allCases, id: \.self) { f in
                        let count = all.filter { f.includes($0, now: model.now) && (model.selectedCourseID == nil || $0.courseID == model.selectedCourseID) }.count
                        Text("\(f.rawValue) \(count)").tag(f)
                    }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Toggle("Assessments only", isOn: $assessmentsOnly).toggleStyle(.checkbox)
                Spacer()
                if filter == .open && !handedIn.isEmpty {
                    Button("Mark \(handedIn.count) Handed In as Done") { model.bulk(.complete, handedIn) }
                        .help("Marks everything Schoology shows as handed in as done. ⌘Z undoes.")
                }
                TextField("Filter", text: $query).textFieldStyle(.roundedBorder).frame(minWidth: 80, idealWidth: 140, maxWidth: 140)
                newAssignment
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 8)
            if let course = model.course(model.selectedCourseID), let scanned = course.lastScannedAt {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Course pages synced \(Format.stamp(scanned))\(course.scanComplete == false ? " · incomplete" : "")")
                    ForEach(course.scanWarnings ?? [], id: \.self) { Text($0).foregroundStyle(Theme.warm) }
                }
                .deskFont(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.bottom, 4)
            }

            if groups.isEmpty {
                empty(filter, hasAny: !all.isEmpty)
            } else {
                List(selection: $selection) {
                    ForEach(groups) { group in
                        SwiftUI.Section {
                            ForEach(group.items) { AssignmentRow(assignment: $0, selectable: true).tag($0.id) }
                        } header: {
                            HStack(spacing: 6) {
                                Text(group.title).deskFont(.subheadline, weight: .semibold)
                                    .foregroundStyle(group.kind == .overdue ? Color.red : .primary)
                                Text("\(group.items.count)").foregroundStyle(.secondary).monospacedDigit()
                            }
                            .textCase(nil)
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .contextMenu(forSelectionType: UUID.self) { ids in
                    AssignmentMenu(ids: ids)
                } primaryAction: { ids in
                    if ids.count == 1, let a = all.first(where: { $0.id == ids.first }) { if model.school.hasPages { model.school.path = [.work(a.id)] } else { model.editor = .assignment(a, isNew: false) } }
                }
                .onDeleteCommand { if !selected.isEmpty { model.bulk(.delete, selected) } }
            }
            if selected.count > 1 { selectionBar(selected) }
            }
            }
        }
        .onChange(of: model.assignmentFilter) { selection = [] }
        .onChange(of: model.selectedCourseID) { old, new in if old != nil, new != nil, old != new, !model.school.path.isEmpty, !model.school.belongs(new) { model.school.path = [] } }
        .sheet(item: $editingCourse) { CourseEditor(course: $0).environment(model) }
    }

    private var newAssignment: some View {
        Button { model.newAssignment(course: model.course(model.selectedCourseID)) } label: { Label("New Assignment", systemImage: "plus").fixedSize() }.buttonStyle(.borderedProminent)
    }

    private var subtitle: String {
        if model.school.isReading { return "Reading Schoology…" }
        if let p = model.school.problem { return p.title }
        if let last = model.school.lastRead { return "Schoology read \(last.formatted(.relative(presentation: .named)))" }
        guard model.hasFeedURL else { return "Not signed in to Schoology on this Mac" }
        return "Feed last synced \(Format.stamp(SyncHistory.lastSuccess(.ical, in: model.data)))"
    }

    private func empty(_ filter: AssignmentFilter, hasAny: Bool) -> some View {
        let message = emptyMessage(filter, hasAny: hasAny)
        return ContentUnavailableView(message.title, systemImage: message.icon, description: Text(message.text))
    }

    private func emptyMessage(_ filter: AssignmentFilter, hasAny: Bool) -> (title: String, icon: String, text: String) {
        if !hasAny {
            return ("No assignments yet", "graduationcap",
                    "Connect your Schoology calendar feed or the browser extension in Settings, or add one by hand.")
        }
        if !query.isEmpty { return ("No matches", "magnifyingglass", "Nothing here matches “\(query)”.") }
        if assessmentsOnly { return ("No assessments here", "star.square", "Work is listed as an assessment by its grading category, or when you mark it as one.") }
        switch filter {
        case .open: return ("Nothing outstanding", "checkmark.seal", "New work appears here as it syncs.")
        case .overdue: return ("Nothing overdue", "checkmark.seal", "You’re caught up.")
        case .earlier: return ("No earlier work", "clock.arrow.circlepath", "Old work from before you started tracking it is kept here.")
        case .completed: return ("Nothing completed yet", "checkmark.circle", "Finished assignments are listed here.")
        }
    }

    private func selectionBar(_ ids: Set<UUID>) -> some View {
        HStack(spacing: 10) {
            Text("\(ids.count) selected").fontWeight(.medium).monospacedDigit()
            Spacer()
            Button("Mark Done") { model.bulk(.complete, ids) }.buttonStyle(.borderedProminent)
            CourseMenu(ids: ids).fixedSize()
            Menu("More") { AssignmentMenu(ids: ids) }.fixedSize()
            Button("Clear") { selection = [] }.buttonStyle(.borderless)
        }
        .padding(10)
        .background(.bar)
    }

    private func courseCard(_ course: Course?, _ all: [Assignment]) -> some View {
        let mine = course.map { c in all.filter { $0.courseID == c.id } } ?? all
        let open = mine.filter(\.isOpen)
        let next = open.filter { (Workload.deadline($0.dueDate, hasTime: $0.hasTime, calendar: model.schoolCalendar) ?? .distantPast) > model.now }
            .min { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let selected = model.selectedCourseID == course?.id
        return Button {
            model.selectedCourseID = course?.id
        } label: {
            HStack(spacing: 6) {
                if let course { Circle().fill(Color(hex: course.colorHex)).frame(width: 7, height: 7) }
                Text(course.map { model.courseLabel($0) } ?? "All courses").fontWeight(selected ? .semibold : .regular).lineLimit(1)
                Text("\(open.count)").foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background((course.map { Color(hex: $0.colorHex) } ?? Theme.accent).opacity(selected ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help((course?.name ?? "All courses") + (next.flatMap { a in a.dueDate.map { " · next due \(Format.dueDay($0, hasTime: a.hasTime))" } } ?? ""))
    }
}

/// Moving assignments to a course. The calendar feed doesn't name courses, so this is often needed.
struct CourseMenu: View {
    @Environment(AppModel.self) private var model
    var ids: Set<UUID>

    var body: some View {
        Menu("Set Course") {
            ForEach(model.data.courses.filter { !$0.archived }.sorted { $0.name < $1.name }) { course in
                Button(course.name) { model.bulk(.course(course.name), ids) }
            }
            Divider()
            Button("New Course…") { model.newCourseFor = ids }
            Button("No Course") { model.bulk(.course(""), ids) }
        }
    }
}

/// The actions for one assignment or a selection of them.
struct AssignmentMenu: View {
    @Environment(AppModel.self) private var model
    var ids: Set<UUID>

    var body: some View {
        let chosen = model.data.assignments.filter { ids.contains($0.id) }
        let isPriority = !chosen.isEmpty && chosen.allSatisfy { model.isStarred($0.priorityDay) }
        if let one = chosen.first {
            if chosen.count == 1 {
                Button("Open") { model.editor = .assignment(one, isNew: false) }
                if !one.isCompleted { Button("Focus on This") { model.focusOn(.assignment(one.id)) } }
                Divider()
            }
            if chosen.contains(where: { !$0.isCompleted }) { Button("Mark Done") { model.bulk(.complete, ids) } }
            if chosen.contains(where: \.isCompleted) { Button("Mark Not Done") { model.bulk(.reopen, ids) } }
            if chosen.contains(where: \.isArchived) { Button("Move to Open") { model.bulk(.reopen, ids) } }
            if chosen.allSatisfy({ $0.isOverdue(now: model.now, calendar: model.schoolCalendar) }) {
                Button("Move to Earlier") { model.bulk(.moveToEarlier, ids) }
            }
            Button(isPriority ? "Remove from Prioritized" : "Prioritize") { model.star(ids, !isPriority) }
            CourseMenu(ids: ids)
            if chosen.count == 1 {
                if one.icalUID != nil && one.source(.browserExtension) == nil {
                    Button("This Is an Event, Not an Assignment") {
                        model.perform("Change to Event") { FeedImporter.reclassifyAsEvent(assignmentID: one.id, in: &$0) }
                    }
                }
                Menu("Merge a Duplicate Into This") {
                    ForEach(model.data.assignments.filter { $0.id != one.id && $0.deletedAt == nil }
                        .sorted { abs(($0.dueDate ?? .distantFuture).timeIntervalSince(one.dueDate ?? model.now))
                            < abs(($1.dueDate ?? .distantFuture).timeIntervalSince(one.dueDate ?? model.now)) }
                        .prefix(12)) { other in
                        Button("\(other.title)\(other.dueDate.map { " — " + Format.dueDay($0, hasTime: other.hasTime) } ?? "")") {
                            model.perform("Merge Assignments") { AssignmentActions.merge(other.id, into: one.id, in: &$0) }
                        }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.bulk(.delete, ids) }
        }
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
        model.perform("Edit Course") { data in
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
        model.perform("Merge Courses") { data in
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
