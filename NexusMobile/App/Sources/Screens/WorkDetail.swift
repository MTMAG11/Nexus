import SwiftUI
import NexusCore
import NexusArt

extension View {
    /// Where a row leads, the same from every tab.
    func workDestinations() -> some View {
        navigationDestination(for: WorkEntry.Ref.self) { ref in
            switch ref { case .assignment(let id): AssignmentScreen(id: id).id(id); case .task(let id): TaskScreen(id: id).id(id) }
        }
        .navigationDestination(for: FolderPlace.self) { FolderScreen(place: $0).id($0) }
        .navigationDestination(for: DiscussionPlace.self) { DiscussionScreen(place: $0).id($0) }
        .navigationDestination(for: BookmarksPlace.self) { _ in BookmarksScreen() }
        .navigationDestination(for: PlanPlace.self) { PlanDestination(place: $0) }
    }
}

/// A date and time on the clock being shown, for a deadline that may have no time.
struct DuePicker: View {
    @Environment(MobileModel.self) private var model
    var due: Date?
    var hasTime: Bool
    var mayHaveTime = true
    var write: (Date?, Bool) -> Void
    var body: some View {
        let cal = model.calendar, zone = model.schoolZone
        Toggle("Due date", isOn: Binding { due != nil } set: { write($0 ? DueDate.dateOnly(model.today) : nil, false) }).accessibilityIdentifier("has-date")
        if let due {
            let day = DueDate.day(due, hasTime: hasTime, calendar: cal), minute = hasTime ? WallTime(due, zone: zone).minute : 720
            DatePicker("Day", selection: Binding { day.instant(minute: 720, in: .gmt) } set: { let d = LocalDate($0, zone: .gmt); write(hasTime ? d.instant(minute: minute, in: zone) : DueDate.dateOnly(d), hasTime) }, displayedComponents: .date).environment(\.timeZone, .gmt).accessibilityIdentifier("due-day")
            if mayHaveTime { Toggle("Time", isOn: Binding { hasTime } set: { write(DueDate.setting(hasTime: $0, on: due, hadTime: hasTime, school: cal), $0) }) }
            if hasTime { DatePicker(model.travelling ? "At (school time)" : "At", selection: Binding { day.instant(minute: minute, in: .gmt) } set: { write(day.instant(minute: WallTime($0, zone: .gmt).minute, in: zone), true) }, displayedComponents: .hourAndMinute).environment(\.timeZone, .gmt) }
        }
    }
}

struct AssignmentScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.openURL) private var openURL
    @State private var editing = false
    @State private var page: SchoolLink?
    @State private var live = PageOnScreen<WorkPage>()
    @State private var handed = PageOnScreen<SubmissionPage>()
    @State private var talk = PageOnScreen<DiscussionPage>()
    @State private var above: CGFloat = 0
    @State private var width: CGFloat = 0
    var id: UUID

    var body: some View {
        if let a = model.data.assignments.first(where: { $0.id == id && $0.deletedAt == nil }), let e = model.entry(.assignment(id)) {
            let course = model.course(a.courseID), wide = width >= 760
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let course { CoverHead(course: course, over: course.nickname ?? course.name, title: a.title, under: dueLine(a, e), above: above, height: 124) {} }
                    Group {
                        // What there is to read, and what belongs to it: beside each other on a tablet, one after the other on a phone.
                        if wide { HStack(alignment: .top, spacing: 28) { VStack(alignment: .leading, spacing: 18) { top(a, e, course); text(a); talks(a) }.frame(maxWidth: .infinity, alignment: .leading); VStack(alignment: .leading, spacing: 18) { belongings(a); notes(a); readAt(a) }.frame(width: 340) } }
                        else { VStack(alignment: .leading, spacing: 18) { top(a, e, course); text(a); belongings(a); notes(a); talks(a); readAt(a) } }
                    }.padding(.horizontal, wide ? 28 : 16).padding(.vertical, 16)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .screen(look).modifier(OverCover(above: $above, name: course == nil ? "" : a.title, height: 124, on: course != nil))
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { withAnimation { model.setStar(e.id, !e.isStarred) } } label: { Image(systemName: e.isStarred ? "star.fill" : "star") }.accessibilityLabel(e.isStarred ? "Remove from Prioritized" : "Prioritize")
                    Button("Edit") { editing = true }.accessibilityIdentifier("edit")
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    if let u = a.url { Button { open(u, title: a.title) } label: { Image(systemName: "arrow.up.right").frame(minWidth: 34, minHeight: 34) }.buttonStyle(.bordered).accessibilityLabel("Open in Schoology").accessibilityIdentifier("open-school") }
                    if !e.isDone { FocusButton(target: .assignment(id)) }
                    DoneButton(done: e.isDone, isAsked: !a.isSettledBySchool && a.archivedAt == nil) { withAnimation(.snappy) { model.setDone(e.id, !e.isDone) } }.layoutPriority(1)
                }
                .frame(maxWidth: 480).frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 8).background(look.ground)
            }
            .sheet(isPresented: $editing) { AssignmentEditor(base: a) }
            .task(id: "\(id) \(model.pages.mayReadGrades)") {
                guard let n = a.schoologyID, let u = a.url, SchoolSession.isSchool(URL(string: u)), !isTalk(a) else { return }
                await live.show("work-\(n)", "assignment", u, model.pages, preview: a.details) { $0.found }
                if let last = live.page?.newest { await handed.show("handed-\(n)", "submission", last, model.pages) { $0.found } }
            }
            .sheet(item: $page) { SchoolPage(link: $0) }
        } else { EmptyNote(symbol: "questionmark", title: "This is no longer here", text: "It was removed on another screen or device.").screen(look) }
    }
    @ViewBuilder private func top(_ a: Assignment, _ e: WorkEntry, _ course: Course?) -> some View {
        if course == nil { VStack(alignment: .leading, spacing: 6) { Text(a.title).font(.title2.weight(look.heading)).accessibilityAddTraits(.isHeader); Text(dueLine(a, e)).font(.subheadline).foregroundStyle(e.isOverdue ? look.danger : look.quiet) }.padding(.horizontal, 4) }
        let standing = standing(a), s = a.school
        let facts = [standing == .missing ? ("Missing", true) : e.isOverdue ? ("Overdue", true) : nil, s?.score.map { ("Score " + (model.gradesHidden ? "•••" : $0), false) }, s?.handInWords.map { ($0, false) }, s?.folder.flatMap { $0.isEmpty ? nil : ($0.joined(separator: " › "), false) }].compactMap { $0 }
        if !facts.isEmpty { ChipRow(facts.map { ($0.0, $0.1 ? look.danger : look.ink) }) }
        if standing == .unknown, let s, s.submission == nil { Text("The due date has passed. Nexus hasn’t seen whether it was handed in.").font(.subheadline).foregroundStyle(look.quiet).padding(.horizontal, 4) }
        if !model.gradesHidden, let said = comment(a) { Panel { Text(said).textSelection(.enabled).padding(.leading, 10).overlay(alignment: .leading) { Rectangle().fill(look.course(course?.colorHex ?? "")).frame(width: 2) }.frame(maxWidth: .infinity, alignment: .leading).accessibilityLabel("Teacher’s comment: \(said)").accessibilityIdentifier("grade-comment") } }
    }
    @ViewBuilder private func text(_ a: Assignment) -> some View {
        // Schoology's lists show only the beginning of a long text. The page itself has the rest; until it is here, it says so.
        let isCut = a.details.hasSuffix("…") || a.details.hasSuffix("..."), whole = live.page?.text ?? "", words = (isCut || a.details.isEmpty) && whole.count >= a.details.count ? whole : a.details
        if !words.isEmpty { Panel { VStack(alignment: .leading, spacing: 10) {
            Text(LinkedText.make(words)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            if words == a.details, isCut, whole != a.details { if live.isLoading { ProgressView() } else if let u = a.url { Button("Read all on Schoology") { open(u, title: a.title) }.font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).frame(minHeight: 32).accessibilityIdentifier("read-all") } }
            else if let n = live.page?.pictures, n > 0, let u = a.url { Button(n == 1 ? "1 picture on Schoology" : "\(n) pictures on Schoology") { open(u, title: a.title) }.font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).frame(minHeight: 32) }
        } } }
        // Until the page is here, nothing below says that there is nothing.
        PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: live.page == nil)
    }
    @ViewBuilder private func belongings(_ a: Assignment) -> some View {
        let known = ResourceLink.tidy(a.resources), files = known + (live.page?.links ?? []).filter { l in !known.contains { $0.url == l.url } }.map { ResourceLink(title: $0.title, url: $0.url) }      // work read before 2026-12-25 still has the double names
        if !files.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Attachments", count: files.count).padding(.horizontal, 4)
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(files, id: \.self) { r in ResourceRow(link: r) { open(r.url, title: r.title) } } } }
            }
        }
        if let p = live.page, !p.mine.isEmpty || !p.submit.isEmpty {
            VStack(alignment: .leading, spacing: 8) { SectionTitle(text: p.mine.isEmpty ? "Hand in" : "Handed in", count: p.mine.isEmpty ? nil : p.mine.count).padding(.horizontal, 4); Panel(padding: 0) { VStack(spacing: 0) {
                ForEach(p.mine, id: \.self) { f in ResourceRow(link: ResourceLink(title: f.title, url: f.url)) { open(f.url, title: a.title) } }
                if !p.submit.isEmpty { Button { open(p.submit, title: a.title) } label: { Label(p.mine.isEmpty ? "Add your work" : "Hand in again", systemImage: "tray.and.arrow.up").foregroundStyle(look.accent).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("hand-in") }
            } } }
        }
        // What the teacher wrote on what was handed in.
        if model.pages.mayReadGrades, !model.gradesHidden, let h = handed.page, !h.items.isEmpty { VStack(alignment: .leading, spacing: 8) { SectionTitle(text: "Feedback").padding(.horizontal, 4); TalkList(items: h.items) { open($0.absoluteString, title: $1) } page: { if let u = live.page?.newest { open(u, title: a.title) } } }.accessibilityElement(children: .contain).accessibilityIdentifier("feedback") }
    }
    @ViewBuilder private func notes(_ a: Assignment) -> some View {
        if !a.notes.isEmpty { VStack(alignment: .leading, spacing: 8) { SectionTitle(text: "My notes").padding(.horizontal, 4); Panel { Text(a.notes).textSelection(.enabled) } } }
    }
    @ViewBuilder private func readAt(_ a: Assignment) -> some View {
        if let at = a.school?.checkedAt { Text("Read \(at.formatted(.relative(presentation: .named)))").font(.footnote).foregroundStyle(look.quiet).padding(.horizontal, 4) }
    }
    @ViewBuilder private func talks(_ a: Assignment) -> some View {
        if let r = live.page?.criteria, !r.isEmpty { RubricPanel(rows: r) { if let u = a.url { open(u, title: a.title) } } }
        if let t = live.page?.talk, !t.isEmpty { VStack(alignment: .leading, spacing: 8) { SectionTitle(text: "Comments", count: t.count).padding(.horizontal, 4); TalkList(items: t, fold: 6) { open($0.absoluteString, title: $1) } page: { if let u = a.url { open(u, title: a.title) } } } }
        if let u = a.url, isTalk(a) { DiscussionBody(url: u, live: talk) { open($0.absoluteString, title: $1) } }
    }
    private func standing(_ a: Assignment) -> Assignment.Standing { a.standing(now: model.now, calendar: model.calendar) }
    /// What the teacher wrote beside the score, from the grade report as it was last read.
    private func comment(_ a: Assignment) -> String? {
        guard model.pages.mayReadGrades, let n = a.schoologyID, !n.isEmpty, let c = model.course(a.courseID)?.sections.first, let r = model.pages.shelf?.read(PageShelf.grades(c), GradePage.self)?.page.course else { return nil }
        let items = r.periods.flatMap { $0.items + $0.categories.flatMap(\.items) }; return items.first { $0.assignmentId == n }?.comment.flatMap { $0.isEmpty ? nil : $0 }
    }
    private func isTalk(_ a: Assignment) -> Bool { a.url?.contains("/discussion/") == true }
    private func dueLine(_ a: Assignment, _ e: WorkEntry) -> String {
        guard let day = e.day else { return e.isMissing ? "No due date · missing" : "No due date" }
        let t = "Due " + model.clock.text(day, .dateTime.weekday(.wide).month(.wide).day()) + (a.hasTime ? " at " + model.clock.time(a.dueDate!) : "")
        return e.isMissing ? t + " · missing" : e.isOverdue ? t + " · overdue" : e.isDone ? t + " · done" : t
    }
    /// Schoology's pages and the school's Google documents open inside Nexus, signed in; everything else goes to the browser.
    private func open(_ url: String, title: String) {
        guard let u = URL(string: url) else { return }
        if model.opensHere(u) { page = model.schoolLink(u, title: title) } else { openURL(u) }
    }
}
/// Short facts side by side, as many lines as they need.
struct ChipRow: View {
    @Environment(\.look) private var look
    var all: [(String, Color)]
    init(_ all: [(String, Color)]) { self.all = all }
    var body: some View { Flow { ForEach(Array(all.enumerated()), id: \.offset) { _, f in Text(f.0).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(f.1).padding(.horizontal, 11).padding(.vertical, 5).background(look.raised, in: Capsule()) } }.padding(.horizontal, 2) }
}
struct ResourceRow: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var link: ResourceLink, action: () -> Void
    var body: some View {
        let host = URL(string: link.url)?.host ?? "", file = SchoolSession.isSchool(URL(string: link.url)), here = model.opensHere(URL(string: link.url))
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: file ? "doc" : "link").foregroundStyle(look.quiet).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) { Text(link.title.isEmpty ? host : link.title).lineLimit(2).multilineTextAlignment(.leading); if !file { Text(host).font(.footnote).foregroundStyle(look.quiet) } }
                Spacer(); Image(systemName: here ? "chevron.right" : "arrow.up.right").font(.footnote).foregroundStyle(look.quiet)
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 50).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityHint(here ? "Opens in Nexus" : "Opens in your browser")
    }
}
struct FocusButton: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var target: FocusTimer.Target
    var body: some View {
        Button { let sheet = model.visit != nil; model.visit = nil; Task { if sheet { try? await Task.sleep(for: .milliseconds(600)) }; model.focusOn(target) } } label: { Image(systemName: "timer").frame(minWidth: 34, minHeight: 34) }.buttonStyle(.bordered).accessibilityLabel("Focus on this").accessibilityIdentifier("focus-on")
    }
}
struct DoneButton: View {
    @Environment(\.look) private var look
    /// `isAsked`: false for work the school has settled already. Ticking it is possible, not the point of the screen.
    var done: Bool, isAsked = true, action: () -> Void
    var body: some View {
        Button(action: action) { Label(done ? "Done" : "Mark done", systemImage: done ? "checkmark.circle.fill" : "circle").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 34).foregroundStyle(done || !isAsked ? look.ink : look.onAccent) }
            .buttonStyle(.borderedProminent).tint(done || !isAsked ? look.raised : look.accent).accessibilityIdentifier("done").sensoryFeedback(.success, trigger: done) { !$0 && $1 }
    }
}

/// What you may change about schoolwork: your own copy, never Schoology's.
private struct AssignmentEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var base: Assignment      // as it was when this opened, whatever arrives meanwhile
    @State private var a: Assignment
    init(base: Assignment) { _base = State(initialValue: base); _a = State(initialValue: base) }
    var body: some View {
        NavigationStack {
            Form {
                Section { DuePicker(due: a.dueDate, hasTime: a.hasTime) { a.dueDate = $0; a.hasTime = $1 } } footer: { Text("This changes your copy only. A date you set here is kept when Schoology is read again.") }
                Section { Picker("Priority", selection: $a.priority) { ForEach(Priority.allCases, id: \.self) { Text($0.label).tag($0) } } }
                Section("My notes") { TextField("Notes", text: $a.notes, axis: .vertical).lineLimit(3...10) }
            }
            .formScreen(look).navigationTitle("Edit").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { model.change("Saved") { AssignmentActions.saveEdit(a, base: base, in: &$0) }; dismiss() }.disabled(a == base).accessibilityIdentifier("save") }
            }
        }
    }
}

/// A task of your own: every field here, saved as one change.
struct TaskScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TaskItem?
    @State private var opened: TaskItem?      // as it was when the first thing was changed, whatever arrives meanwhile
    var id: UUID
    var body: some View {
        if let base = model.data.tasks.first(where: { $0.id == id && $0.deletedAt == nil }), let e = model.entry(.task(id)) {
            let was = opened ?? base, t = Binding { draft ?? base } set: { if draft == nil { opened = base }; draft = $0 }
            Form {
                Section {
                    TextField("Title", text: t.title, axis: .vertical).font(.title3.weight(look.heading)).accessibilityIdentifier("task-title")
                    TextField("Notes", text: t.notes, axis: .vertical).lineLimit(1...8)
                }
                Section { DuePicker(due: t.wrappedValue.dueDate, hasTime: t.wrappedValue.hasTime) { d, h in var x = t.wrappedValue; x.dueDate = d; x.hasTime = h; if d == nil { x.recurrence = nil }; if !h { x.blockEnd = nil }; t.wrappedValue = x }
                    if t.wrappedValue.dueDate != nil { Picker("Repeats", selection: Binding { t.wrappedValue.recurrence?.frequency } set: { f in t.wrappedValue.recurrence = f.map { RecurrenceRule(frequency: $0) } }) { Text("Never").tag(RecurrenceRule.Frequency?.none); ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { Text($0 == .weekdays ? "Monday to Friday" : $0.rawValue.capitalized).tag(RecurrenceRule.Frequency?.some($0)) } } }
                }
                Section {
                    Picker("Priority", selection: t.priority) { ForEach(Priority.allCases, id: \.self) { Text($0.label).tag($0) } }
                    Picker("Course", selection: t.courseID) { Text("None").tag(UUID?.none); ForEach(model.courses) { Text($0.nickname ?? $0.name).tag(UUID?.some($0.id)) } }
                    let projects = model.data.projects.filter { !$0.archived || $0.id == t.wrappedValue.projectID }
                    if !projects.isEmpty { Picker("Project", selection: t.projectID) { Text("None").tag(UUID?.none); ForEach(projects) { Text($0.name).tag(UUID?.some($0.id)) } } }
                }
                Section { Button("Delete task", role: .destructive) { model.deleteTask(id); dismiss() } }
            }
            .formScreen(look).navigationTitle("Task").navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden(draft != nil && draft != was)
            .toolbar {
                if let d = draft, d != was {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { draft = nil; opened = nil } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { model.change("Saved") { TaskActions.saveEdit(d, base: was, in: &$0) }; draft = nil; opened = nil }.disabled(d.title.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("save") }
                }
            }
            .safeAreaInset(edge: .bottom) { if draft == nil || draft == was { HStack(spacing: 10) { if !e.isDone { FocusButton(target: .task(id)) }; DoneButton(done: e.isDone) { withAnimation(.snappy) { model.setDone(.task(id), !e.isDone) } } }.frame(maxWidth: 480).frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 8).background(look.ground) } }
        } else { EmptyNote(symbol: "trash", title: "Deleted", text: "This task is gone.").screen(look) }
    }
}
