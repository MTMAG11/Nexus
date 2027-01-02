import SwiftUI
import NexusCore

/// Everything to do, Schoology's and yours, in one list. On an iPad what is touched opens beside it.
struct TasksScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.horizontalSizeClass) private var width
    @State private var shown: WorkEntry.Ref?
    var body: some View {
        if width == .regular {
            HStack(spacing: 0) {
                TaskList().environment(\.openBeside) { shown = $0 }.frame(minWidth: 340, maxWidth: 430)
                Divider().ignoresSafeArea()
                NavigationStack {
                    Group { switch shown { case .assignment(let id)?: AssignmentScreen(id: id); case .task(let id)?: TaskScreen(id: id); case nil: EmptyNote(symbol: "checklist", title: "", text: "Choose something on the left.").frame(maxWidth: .infinity, maxHeight: .infinity).screen(look) } }.workDestinations()
                }
                .id(shown)
            }
        } else { TaskList() }
    }
}
private struct TaskList: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var filter = WorkListFilter.all
    @State private var course: UUID?
    @State private var query = ""
    @State private var page: SchoolLink?
    @State private var adding = false
    @State private var open: Set<WorkSection.Kind> = []
    @State private var scrolled = false
    /// Nil unless several are being chosen.
    @State private var chosen: Set<WorkEntry.Ref>?
    /// Long tails start closed; nothing is hidden without its count.
    private static let tails: Set<WorkSection.Kind> = [.settled, .past]

    var body: some View {
        let groups = WorkList.groups(query.isEmpty ? model.work : model.work + model.filed, filter: filter, courseID: course, query: query, now: model.now, calendar: model.calendar)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        if query.isEmpty { PageHead(name: "Tasks", fact: facts) }
                        Picker("Show", selection: $filter) { ForEach(WorkListFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    }
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16)).listRowSeparator(.hidden)
                ForEach(groups) { g in
                    let closed = Self.tails.contains(g.kind) && !open.contains(g.kind) && query.isEmpty
                    Section {
                        if !closed { ForEach(g.items) { row($0, saysDay: g.kind != .tomorrow).modifier(WorkCard(entry: $0)) } }
                    } header: {
                        if Self.tails.contains(g.kind), query.isEmpty {
                            Button { withAnimation { if closed { open.insert(g.kind) } else { open.remove(g.kind) } } } label: { HStack { SectionTitle(text: g.title, count: g.items.count); Image(systemName: "chevron.down").rotationEffect(.degrees(closed ? 0 : 180)).font(.caption.weight(.semibold)) }.frame(minHeight: 44) }.foregroundStyle(look.quiet)
                        } else { SectionTitle(text: g.title, count: g.items.count, color: g.kind == .overdue ? look.danger : nil) }
                    }
                    .textCase(nil).listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4 * look.gap, leading: 16, bottom: 4 * look.gap, trailing: 16)).listRowSeparator(.hidden)
                }
                if !query.isEmpty { MaterialsFound(query: query) { u, t in if model.opensHere(u) { page = model.schoolLink(u, title: t) } else { UIApplication.shared.open(u) } }.id(query) }
                if !query.isEmpty { AlsoFound(query: query, shown: Set(groups.flatMap { $0.items.map(\.id) })) }
            }
            .listStyle(.grouped).withoutArrow().screen(look).workDestinations()
            .overlay { if groups.isEmpty, query.isEmpty || AlsoFound.results(query, model, []).isEmpty && model.pages.find(query).isEmpty { empty } }
            .animation(.snappy(duration: 0.24), value: groups.map { $0.items.map(\.id) })
            .refreshable { await Task { await model.readSchoology() }.value }      // its own: leaving the page does not stop it
            .searchable(text: $query, prompt: "Search everything")
            .onChange(of: model.query, initial: true) { _, q in if !q.isEmpty { query = q; model.query = "" } }
            .environment(\.chosenWork, chosen == nil ? nil : Binding { chosen ?? [] } set: { chosen = $0 })
            .named(chosen.map { $0.isEmpty ? "Choose" : "\($0.count) chosen" } ?? "Tasks", showsInBar: scrolled || chosen != nil)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 60 } action: { _, now in scrolled = now }
            .overlay(alignment: .bottomTrailing) { if chosen == nil, !model.hasSide { AddButton(small: scrolled, id: "add") { adding = true } } }
            .contentMargins(.bottom, model.hasSide ? 20 : 78, for: .scrollContent)
            .safeAreaInset(edge: .bottom) { if let c = chosen { actions(c) } }
            .toolbar {
                if chosen != nil {
                    ToolbarItem(placement: .topBarLeading) { let all = Set(groups.filter { !Self.tails.contains($0.kind) || open.contains($0.kind) }.flatMap { $0.items.map(\.id) }); Button(chosen == all ? "None" : "All") { chosen = chosen == all ? [] : all } }
                    ToolbarItem(placement: .confirmationAction) { Button("Finish") { withAnimation { chosen = nil } }.accessibilityIdentifier("choose-end") }
                } else {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Choose several", systemImage: "checkmark.square") { withAnimation { chosen = [] } }
                        Picker("Course", selection: $course) { Text("All courses").tag(UUID?.none); ForEach(model.courses) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) } }
                    } label: { Image(systemName: course == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") }
                        .accessibilityLabel(course == nil ? "Filter by course" : "Showing \(model.course(course)?.name ?? "one course")")
                }
                if !model.hasSide { ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: PlanPlace.all) { Image(systemName: "folder") }.accessibilityLabel("Projects and notes").accessibilityIdentifier("projects") } }
                }
            }
        }
        .sheet(isPresented: $adding) { AddTaskSheet(course: course) }
        .sheet(item: $page) { SchoolPage(link: $0) }
    }
    private var facts: String {
        let all = WorkList.groups(model.work, now: model.now, calendar: model.calendar), late = all.first { $0.kind == .overdue }?.items.count ?? 0, due = model.work.filter { $0.day == model.today && !$0.isDone && !$0.isSettled && !$0.isOverdue }.count
        return [due == 0 ? "Nothing due today" : "\(due) due today", late == 0 ? nil : "\(late) overdue"].compactMap { $0 }.joined(separator: " · ")
    }
    private func actions(_ c: Set<WorkEntry.Ref>) -> some View {
        let all = c.compactMap(model.entry), tasks = c.contains { if case .task = $0 { return true }; return false }, undo = !all.isEmpty && all.allSatisfy(\.isDone), starred = !all.isEmpty && all.allSatisfy(\.isStarred)
        func act(_ body: () -> Void) { withAnimation(.snappy) { body(); chosen = nil } }
        return HStack(spacing: 0) {
            Button { act { model.setDone(c, !undo) } } label: { icon(undo ? "Not done" : "Done", undo ? "arrow.uturn.backward" : "checkmark") }.accessibilityIdentifier("several-done")
            Button { act { model.setStar(c, !starred) } } label: { icon(starred ? "Unstar" : "Priority", starred ? "star.slash" : "star") }
            Menu { MoveDays { d in act { model.move(c, to: d) } } } label: { icon("Move", "calendar") }.disabled(!tasks).accessibilityIdentifier("several-move")
            Button { act { model.delete(c) } } label: { icon("Delete", "trash") }.disabled(!tasks)
        }
        .disabled(c.isEmpty).buttonStyle(.plain).foregroundStyle(look.accent).background(look.raised, in: Capsule()).overlay { Capsule().strokeBorder(look.line) }.padding(.horizontal, 16).padding(.bottom, 8)
    }
    private func icon(_ t: String, _ s: String) -> some View { VStack(spacing: 2) { Image(systemName: s).font(.body.weight(.medium)); Text(t).font(.caption2) }.frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle()) }
    @ViewBuilder private func row(_ e: WorkEntry, saysDay: Bool) -> some View {
        if chosen != nil { WorkRow(entry: e, saysDay: saysDay) } else { plain(e, saysDay: saysDay) }
    }
    private func plain(_ e: WorkEntry, saysDay: Bool) -> some View {
        WorkRow(entry: e, saysDay: saysDay)
            .swipeActions(edge: .leading, allowsFullSwipe: true) { Button(e.isDone ? "Not done" : "Done", systemImage: e.isDone ? "arrow.uturn.backward" : "checkmark") { model.setDone(e.id, !e.isDone) }.tint(look.positive) }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if case .task(let id) = e.id { Button("Delete", systemImage: "trash", role: .destructive) { model.deleteTask(id) } }
                if !e.isDone { Button(e.isStarred ? "Unstar" : "Priority", systemImage: e.isStarred ? "star.slash" : "star") { model.setStar(e.id, !e.isStarred) }.tint(look.warning) }
            }
    }
    @ViewBuilder private var empty: some View {
        if !query.isEmpty { ContentUnavailableView.search(text: query) }
        else {
            switch filter {
            case .done: EmptyNote(symbol: "checkmark", title: "Nothing marked done yet", text: "What you finish is kept here, and can be taken back.")
            case .tasks: EmptyNote(symbol: "square.and.pencil", title: "No tasks of your own", text: "Add anything school does not know about.", action: ("Add a task", { adding = true }))
            default: EmptyNote(symbol: "checkmark", title: course == nil ? "Nothing left to do" : "Nothing left in this course", text: model.school.lastRead == nil && model.book.current?.kind == .local ? "Schoology is not connected. You can do that in Settings." : "New work appears here when it is read.")
            }
        }
    }
}

/// A line of text that understands dates, with what it understood shown before anything is saved.
struct AddTaskSheet: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State var text = ""
    @State var course: UUID?
    /// Chosen by hand, so what is typed no longer decides it.
    @State private var chose = false
    var project: UUID?
    @FocusState private var typing: Bool
    /// One height, so nothing jumps when the keyboard comes up under it.
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 220

    var body: some View {
        let read = QuickCaptureParser.parse(text, now: model.now, calendar: model.calendar), about = chose || course != nil ? course : QuickCaptureParser.course(of: read, in: model.data)?.id
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Print poem friday 4pm !high", text: $text, axis: .vertical).font(.title3).focused($typing).submitLabel(.done).lineLimit(1...3).accessibilityLabel("New task").accessibilityIdentifier("new-task")
                    .onChange(of: text) { if text.contains("\n") { text = text.replacingOccurrences(of: "\n", with: ""); add() } }
                ScrollView(.horizontal) { HStack(spacing: 8) {
                    if let due = read.due { chip("calendar", model.clock.text(DueDate.day(due, hasTime: read.hasTime, calendar: model.calendar), .dateTime.weekday(.abbreviated).month().day()) + (read.hasTime ? ", " + model.clock.time(due) : "")) }
                    if let r = read.repeats { chip("repeat", r.words) }
                    if read.priority != .none { chip("flag", read.priority.label) }
                    Menu { Picker("Course", selection: Binding { about } set: { course = $0; chose = true }) { Text("No course").tag(UUID?.none); ForEach(model.courses) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) } } } label: { chip("book.closed", model.course(about).map { $0.nickname ?? $0.name } ?? "Course") }.accessibilityLabel("Course")
                }
                }.scrollIndicators(.hidden).scrollClipDisabled().accessibilityIdentifier("understood")
                if text.isEmpty { Text("A day, a time, “every Monday”, a course and !high are understood.").font(.footnote).foregroundStyle(look.quiet) }
                Spacer()
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(look.ground.ignoresSafeArea()).foregroundStyle(look.ink)
            .navigationTitle("New task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: add).disabled(read.title.isEmpty).accessibilityIdentifier("add-now") }
            }
        }
        .presentationDetents([.height(min(height, 460))]).onAppear { typing = true }
    }
    private func chip(_ symbol: String, _ t: String) -> some View { Label(t, systemImage: symbol).font(.footnote.weight(.medium)).lineLimit(1).padding(.horizontal, 10).frame(minHeight: 32).background(look.raised, in: Capsule()).foregroundStyle(look.ink) }
    private func add() {
        guard !QuickCaptureParser.parse(text, now: model.now, calendar: model.calendar).title.isEmpty else { return }
        withAnimation(.snappy) { _ = model.change("Added") { d in
            guard let id = QuickCaptureParser.add(self.text, to: &d, now: self.model.now, calendar: self.model.calendar) else { return }
            if self.chose || self.course != nil, let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].courseID = self.course }
            if let p = self.project, let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].projectID = p }
        } }
        dismiss()
    }
}
