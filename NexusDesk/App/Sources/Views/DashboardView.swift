import SwiftUI
import NexusCore
import NexusArt

// Home, drawn as the extension's: one sentence, the school day as a thin line, the courses as pictures, and beside them the week's rings and what there is to do.
// A wide window shows it in two columns, a narrow one in one. Every part can be hidden or moved, here or in Studio, and what is hidden is never lost.

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var width: CGFloat = 1000

    /// What stands beside the courses, when there is room for two columns.
    private static let beside: Set<DashboardSection> = [.progress, .priorities, .overdue, .todos, .assignments]

    var body: some View {
        let prefs = model.homePreferences, hidden = DashboardLayout.hidden(prefs)
        let order = DashboardLayout.order(prefs).filter { !hidden.contains($0) && $0 != .classes }
        let todo = order.filter { [.priorities, .overdue, .todos, .assignments].contains($0) }
        let wide = width >= 780 && prefs.dashboardOneColumn != true
        let snap = DaySnapshot.make(model.data, now: model.now, calendar: model.schoolCalendar)
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HomeHead()
                if model.hasTimetable, !hidden.contains(.classes) { DayRibbon(snap: snap).homeMenu(.classes) }
                HomeNotices()
                if wide {
                    HStack(alignment: .top, spacing: 40) {
                        main(order.filter { !Self.beside.contains($0) }).frame(maxWidth: .infinity, alignment: .topLeading)
                        side(order.contains(.progress), todo).frame(width: min(340, width * 0.33))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 30) {
                        side(false, todo); main(order.filter { !Self.beside.contains($0) }); if order.contains(.progress) { ProgressGlance().homeMenu(.progress) }
                    }
                }
                if order.isEmpty, hidden.contains(.classes) { Text("You’ve hidden every part of Home. Studio brings them back.").font(desk.font(14)).foregroundStyle(desk.muted) }
            }
            .pageInset().padding(.top, 20).padding(.bottom, 44)
            .frame(maxWidth: 1320 * DeskFonts.boost).frame(maxWidth: .infinity)
        }
        .background { GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { _, w in width = w } } }
        .background(alignment: .top) {
            // The class that is on tints the top of the page: a colour that means a course, as light and not as a fill.
            RadialGradient(colors: [Color(hex: (snap.current ?? snap.next)?.colorHex ?? "#8E8E93").opacity(desk.isDark ? 0.11 : 0.09), .clear], center: .init(x: 0.3, y: 0), startRadius: 0, endRadius: 520)
                .frame(height: 560).frame(maxWidth: .infinity).ignoresSafeArea().allowsHitTesting(false).animation(.easeInOut(duration: 0.9), value: snap.current?.colorHex)
        }
    }

    private func main(_ parts: [DashboardSection]) -> some View {
        VStack(alignment: .leading, spacing: 30) { ForEach(parts) { HomePart(part: $0).homeMenu($0) } }
    }
    private func side(_ progress: Bool, _ todo: [DashboardSection]) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            if progress { ProgressGlance().homeMenu(.progress) }
            if !todo.isEmpty { TodoColumn(parts: Set(todo)) }
            ActivityLine(now: model.now)
        }
    }
}

// MARK: The head

private struct HomeHead: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        let day = model.date(model.schoolToday)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(desk.font(13, .medium)).foregroundStyle(desk.accentInk)
                    if model.school.isReading { HStack(spacing: 5) { ProgressView().controlSize(.mini); Text("Checking Schoology") }.font(desk.font(12)).foregroundStyle(desk.muted) }
                }
                Text(DayVoice.headline(.init(model.workItems, today: model.schoolToday)))
                    .font(desk.font(27, heading: true)).tracking(desk.tracking * 0.4).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 12)
            if model.gradeCount > 0 { GradeEye(words: false).foregroundStyle(desk.muted).padding(.top, 6) }
            Button { model.openStudio() } label: { Label("Customize", systemImage: "paintbrush.pointed") }.buttonStyle(MainPill()).help("Themes, colors, covers and the parts of this page, tried on right here")
        }
    }
}

/// The one filled button of a page.
struct MainPill: ButtonStyle {
    @Environment(\.desk) private var desk
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration c: Configuration) -> some View {
        let r = desk.style.controlCorner == 0 ? 0 : 99.0, shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        c.label.font(desk.font(13, .semibold)).foregroundStyle(desk.onAccent).lineLimit(1).padding(.horizontal, 14).frame(height: 30)
            .background(shape.fill(desk.accent)).overlay(shape.fill(.white.opacity(hover ? 0.12 : 0))).contentShape(shape)
            .opacity(enabled ? 1 : 0.45).scaleEffect(c.isPressed ? 0.96 : 1).animation(.snappy(duration: 0.15), value: c.isPressed).onHover { hover = $0 }
    }
}

/// A part's title over a thin line, with what can be done with it behind one small button.
struct HomeTitle<Trailing: View>: View {
    @Environment(\.desk) private var desk
    var title: String
    @ViewBuilder var trailing: Trailing
    init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) { self.title = title; self.trailing = trailing() }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(desk.font(15.5, .semibold, heading: true)).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing.buttonStyle(.plain).font(desk.font(12.5)).foregroundStyle(desk.muted)
        }
    }
}

private struct HomeMenu: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var part: DashboardSection
    @State private var hover = false
    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            Menu { items } label: { Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 20).contentShape(Rectangle()) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(desk.muted).opacity(hover ? 1 : 0).offset(x: 26, y: 0).accessibilityLabel("\(part.title) options")
        }
        .contextMenu { items }.onHover { hover = $0 }
    }
    @ViewBuilder private var items: some View {
        Button("Move Up") { move(-1) }; Button("Move Down") { move(1) }
        Button("Hide “\(part.title)”") { model.home(announce: "“\(part.title)” is hidden. Studio brings it back.") { DashboardLayout.setHidden(&$0, part, true) } }
        Divider(); Button("Customize Home…") { model.openStudio(.home) }
    }
    private func move(_ n: Int) { model.home { DashboardLayout.moving(&$0, part, by: n) } }
}
extension View { func homeMenu(_ p: DashboardSection) -> some View { modifier(HomeMenu(part: p)) } }

// MARK: The school day

/// The day as a thin line: every class in its own colour and as wide as it is long, with a pin where now is. Pressing one opens the course.
struct DayRibbon: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var snap: DaySnapshot
    @State private var over: String?

    /// Whether the line has moved on to a later day: school is over for today, or there is none.
    static func showsLater(_ s: DaySnapshot) -> Bool { s.current == nil && !s.nextIsToday }

    var body: some View {
        let later = Self.showsLater(snap), day = later ? (snap.next.map { model.resolved($0.date) } ?? snap.day) : snap.day
        let blocks = day.blocks.filter { $0.block.kind != .passing }
        if !blocks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HomeTitle(title(day, later)) { Button("Calendar") { model.section = .calendar }; Button("Schedule") { model.scheduleDate = model.date(day.date); model.section = .schedule } }
                words(later, day).font(desk.font(13.5)).lineLimit(1)
                GeometryReader { g in line(blocks, later, g.size.width) }.frame(height: 52)
            }
        }
    }

    private func title(_ d: ResolvedDay, _ later: Bool) -> String {
        guard later else { return "Today’s schedule" }
        let first = d.blocks.first?.start ?? model.now
        return (LocalDate(first, zone: model.schoolZone) == model.schoolToday.adding(days: 1) ? "Tomorrow" : Format.day(first)) + (d.label.map { " · " + $0 } ?? "")
    }
    private func words(_ later: Bool, _ d: ResolvedDay) -> Text {
        func quiet(_ s: String) -> Text { Text(s).foregroundStyle(desk.muted) }
        func at(_ b: ResolvedBlock) -> String { [b.title + " at " + model.schoolTime(b.start), b.room].filter { !$0.isEmpty }.joined(separator: ", ") }
        if let c = snap.current {
            let left = snap.minutesLeft ?? 1, rest = [c.room, snap.next.flatMap { snap.nextIsToday ? "Next: " + at($0) : nil } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
            return Text(c.title).fontWeight(.medium) + Text("   \(left < 60 ? "\(left) min left" : String(format: "%d:%02d left", left / 60, left % 60))").fontWeight(.medium).foregroundStyle(desk.accentInk) + quiet("   " + rest)
        }
        guard let n = snap.next else { return quiet("That’s the day.") }
        if later {
            let why = snap.day.state == .closed ? (snap.day.exceptionName ?? "No school today") + ". " : snap.day.state == .school ? "School’s out. " : "No classes today. "
            return quiet(why + "First: " + at(n))
        }
        let m = max(0, Int(ceil(n.start.timeIntervalSince(model.now) / 60)))
        return Text(n.title).fontWeight(.medium) + quiet("   in " + (m < 60 ? "\(m) min" : String(format: "%d:%02d", m / 60, m % 60)) + "   " + [n.room, model.schoolTime(n.start)].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    private func line(_ blocks: [ResolvedBlock], _ later: Bool, _ width: CGFloat) -> some View {
        let gap: CGFloat = 7, total = blocks.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }, room = width - gap * CGFloat(blocks.count - 1)
        // Nobody gets less than what a name needs to begin; the long ones give it.
        let least = min(58, room / CGFloat(blocks.count)), raw = blocks.map { max(least, room * CGFloat($0.end.timeIntervalSince($0.start) / max(1, total))) }, sum = raw.reduce(0, +)
        return HStack(alignment: .top, spacing: gap) {
            ForEach(Array(blocks.enumerated()), id: \.element.id) { i, b in
                let w = raw[i] * room / sum, on = !later && b.id == snap.current?.id, past = !later && b.end <= model.now, part = on ? CGFloat(model.now.timeIntervalSince(b.start) / b.end.timeIntervalSince(b.start)) : 0
                let color = b.isClass ? Color(hex: b.colorHex) : desk.muted.opacity(0.4)
                Button { if let id = b.schoolClass?.courseID, model.course(id) != nil { model.selectedCourseID = id; model.section = .school } else { model.scheduleDate = model.date(b.date); model.section = .schedule } } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        ZStack(alignment: .leading) {
                            bar.fill(color.opacity(past ? 0.35 : on ? 0.35 : 1)).frame(height: over == b.id ? 7 : 5)
                            if on {
                                bar.fill(color).frame(width: max(5, w * part), height: 5)
                                Circle().fill(color).frame(width: 17, height: 17).overlay(Circle().strokeBorder(desk.bg, lineWidth: 2.5)).offset(x: min(w - 17, max(0, w * part - 8)))
                            }
                        }.frame(height: 9)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.title).font(desk.font(12.5, on ? .semibold : .regular)).foregroundStyle(past ? desk.muted : desk.text)
                            Text(model.schoolTime(b.start)).font(desk.font(11.5)).monospacedDigit().foregroundStyle(desk.muted)
                        }.lineLimit(1).frame(width: w, alignment: .leading)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).frame(width: w, alignment: .leading).onHover { over = $0 ? b.id : nil }.help("\(b.title), \(model.schoolTime(b.start))–\(model.schoolTime(b.end))" + (b.room.isEmpty ? "" : ", \(b.room)"))
                .accessibilityLabel("\(b.title), \(model.schoolTime(b.start)) to \(model.schoolTime(b.end))\(on ? ", now" : "")")
            }
        }.animation(.snappy(duration: 0.15), value: over)
    }
    private var bar: RoundedRectangle { RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 3, style: .continuous) }
}

// MARK: The parts beside the courses

private struct HomePart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var part: DashboardSection
    var body: some View {
        let cal = model.schoolCalendar, today = cal.startOfDay(for: model.now), tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let ahead = { (n: Int) -> Date in cal.date(byAdding: .day, value: n, to: today)! }
        switch part {
        case .courses: CourseWall()
        case .events:
            let l = model.visibleAgenda(from: today, to: tomorrow).filter { !$0.isDeadline && $0.category != .school && $0.category != .workSessions }
            if !l.isEmpty { list("Today’s events") { ForEach(l) { AgendaRow(item: $0) } } }
        case .comingUp:
            // A week of ordinary classes hid the one event in it.
            let l = model.agenda(from: tomorrow, to: ahead(8)).filter { i in if case .classBlock = i.kind { return false }; return !i.isDeadline }
            list("Coming up") { WeekStrip().padding(8); ForEach(l.prefix(5)) { AgendaRow(item: $0, showDay: true) } }
        case .assessments:
            let l = model.data.assignments.filter { a in a.deletedAt == nil && a.isOpen && a.isAssessment && a.dueDate.map { DueDate.start($0, hasTime: a.hasTime, calendar: cal) }.map { $0 >= ahead(8) && $0 < ahead(30) } == true }.sorted { $0.dueDate! < $1.dueDate! }
            if !l.isEmpty { list("Assessments ahead") { ForEach(l.prefix(5)) { AssignmentRow(assignment: $0) } } }
        case .deadlines:
            let l = model.agenda(from: today, to: ahead(30)).filter { switch $0.kind { case .projectDeadline, .milestone: !$0.completed; default: false } }
            if !l.isEmpty { list("Deadlines") { ForEach(l.prefix(5)) { AgendaRow(item: $0, showDay: true) } } }
        case .projects:
            let l = model.data.projects.filter { !$0.archived }
            if !l.isEmpty {
                list("Projects") {
                    ForEach(l.prefix(5)) { p in
                        let f = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
                        HStack(spacing: 10) {
                            Image(systemName: p.icon).foregroundStyle(Color(hex: p.colorHex)).frame(width: 20)
                            Text(p.name).lineLimit(1); Spacer()
                            ProgressView(value: f ?? 0).tint(Color(hex: p.colorHex)).frame(width: 110)
                            Text(f.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "–").font(desk.font(12)).monospacedDigit().foregroundStyle(desk.muted).frame(width: 38, alignment: .trailing)
                        }.font(desk.font(13.5)).hoverRow().rowAction { model.selectedProjectID = p.id; model.section = .projects }
                    }
                }
            }
        default: EmptyView()
        }
    }
    private func list<V: View>(_ title: String, @ViewBuilder _ rows: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) { HomeTitle(title); VStack(spacing: 2) { rows() }.deskSurface(padding: 8) }
    }
}

/// The courses, as large as their pictures deserve.
private struct CourseWall: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        let l = model.sidebarCourses
        if l.isEmpty {
            DeskEmpty(icon: "books.vertical", title: "Your courses go here", detail: "Sign in to Schoology and every course gets its own picture, color and list of work.", action: "Sign In to Schoology") { model.school.isSigningIn = true }.deskSurface(padding: 8)
        } else { LazyVGrid(columns: CourseCard.columns(desk), spacing: 22) { ForEach(l) { CourseCard(course: $0) } } }
    }
}

// MARK: To do

/// Everything that is owed, as cards in the colour of their course. Ticking one is all there is to finishing it here, and the message says that nothing was sent to Schoology.
struct TodoColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var parts: Set<DashboardSection>
    @State private var done = false
    @State private var shut: Set<String> = []
    @State private var capture = ""
    @FocusState private var typing: Bool

    private func part(_ k: WorkSection.Kind) -> DashboardSection? { switch k { case .starred: .priorities; case .overdue: .overdue; case .today, .tomorrow: .todos; case .week: .assignments; default: nil } }
    var body: some View {
        let sections = WorkList.groups(model.workItems, filter: done ? .done : .all, now: model.now, calendar: model.schoolCalendar).filter { s in done ? true : part(s.kind).map(parts.contains) == true && !s.items.isEmpty }
        VStack(alignment: .leading, spacing: 12) {
            HomeTitle("To-do list") { Button("All tasks") { model.section = .tasks } }
            Divider().overlay(desk.border)
            HStack(spacing: 4) { tab("checklist", "To do", !done) { done = false }; tab("checkmark", "Done", done) { done = true } }
                .padding(4).background(desk.surface2, in: RoundedRectangle(cornerRadius: min(12, desk.style.controlCorner + 3), style: .continuous))
            if !done { add }
            ForEach(sections) { s in
                let open = !shut.contains(s.kind.rawValue)
                Button { withAnimation(.snappy(duration: 0.2)) { if open { shut.insert(s.kind.rawValue) } else { shut.remove(s.kind.rawValue) } } } label: {
                    HStack { Text(s.title).font(desk.font(12, .semibold)).foregroundStyle(s.kind == .overdue ? desk.danger : desk.text); Text("\(s.items.count)").font(desk.font(12)).foregroundStyle(desk.muted); Spacer(); Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 0 : -90)).foregroundStyle(desk.muted) }.contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.top, 4).accessibilityLabel("\(s.title), \(s.items.count)").accessibilityHint(open ? "Folds it" : "Opens it")
                if open { ForEach(s.items.prefix(done ? 12 : 8)) { TodoCard(item: $0).transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 0.96)))) }; if s.items.count > (done ? 12 : 8) { Button("\(s.items.count - (done ? 12 : 8)) more") { model.section = .tasks }.buttonStyle(.plain).font(desk.font(12.5)).foregroundStyle(desk.accentInk) } }
            }
            if sections.isEmpty { nothing }
        // A window gives its first field the keyboard; here that would be a cursor nobody asked for.
        }.task { try? await Task.sleep(for: .milliseconds(50)); typing = false }.animation(.snappy(duration: 0.25), value: sections.map { $0.items.map(\.id) })
    }
    private func tab(_ icon: String, _ name: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 12.5, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 28).foregroundStyle(on ? desk.text : desk.muted).background(on ? desk.surface : .clear, in: RoundedRectangle(cornerRadius: min(9, desk.style.controlCorner), style: .continuous)).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
    private var add: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(typing ? desk.accent : desk.muted)
                TextField("Add a task", text: $capture, prompt: Text("Add a task, like “essay Friday”")).textFieldStyle(.plain).font(desk.font(13.5)).focused($typing).onSubmit { guard !capture.trimmingCharacters(in: .whitespaces).isEmpty else { return }; model.capture(capture); capture = "" }
            }
            .padding(.horizontal, 12).frame(height: 38).overlay(RoundedRectangle(cornerRadius: min(10, desk.style.controlCorner + 2), style: .continuous).strokeBorder(typing ? desk.accent : desk.border, style: StrokeStyle(lineWidth: 1, dash: typing ? [] : [5, 4])))
            if !capture.isEmpty { CapturePreview(text: capture) }
        }
    }
    @ViewBuilder private var nothing: some View {
        if done { Text("Nothing ticked off yet.").font(desk.font(13)).foregroundStyle(desk.muted).padding(.vertical, 8) }
        else {
            let next = model.workItems.filter { !$0.isDone && !$0.isSettled && !$0.isOverdue && $0.due != nil }.min { $0.due! < $1.due! }
            VStack(alignment: .leading, spacing: 4) {
                Text("Nothing to do right now").font(desk.font(14, .semibold))
                Text(next.map { "Next is \($0.title), \(Format.due($0.due!, hasTime: $0.hasTime))." } ?? "New work shows up here on its own.").font(desk.font(13)).foregroundStyle(desk.muted).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading).deskSurface(padding: 16)
        }
    }
}

struct TodoCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var item: WorkEntry
    @State private var hover = false
    var body: some View {
        let course = model.course(item.courseID), color = course.map { Color(hex: $0.colorHex) } ?? desk.accent, shape = RoundedRectangle(cornerRadius: min(10, desk.cardRadius), style: .continuous)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(course.map(model.courseLabel) ?? "My tasks").font(desk.font(11.5, .medium)).foregroundStyle(course.map { desk.ink($0.colorHex) } ?? desk.accentInk).lineLimit(1)
                Text(item.title).font(desk.font(13.5, .medium)).strikethrough(item.isDone).foregroundStyle(item.isDone ? desk.muted : desk.text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let d = item.due { Text((item.isMissing ? "Missing · " : "") + "Due " + lower(Format.due(d, hasTime: item.hasTime))).font(desk.font(12)).foregroundStyle(item.isOverdue && !item.isDone ? desk.danger : desk.muted) }
            }
            Spacer(minLength: 0)
            VStack(spacing: 5) {
                CheckButton(done: item.isDone, color: color, label: item.title) { tick() }
                if !item.isDone { PrioritizeButton(on: item.isStarred, title: item.title) { star() }.opacity(hover || item.isStarred ? 1 : 0.55) }
            }
        }
        .padding(.leading, 17).padding(.trailing, 10).padding(.vertical, 10)
        .background(desk.surface.opacity(desk.style.fillOpacity), in: shape).overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 5) }.clipShape(shape)
        .overlay(shape.strokeBorder(hover ? color.opacity(0.7) : desk.border, lineWidth: max(0.75, desk.style.line)))
        .shadow(color: .black.opacity(hover ? 0.10 : 0), radius: 8, y: 3).onHover { hover = $0 }.animation(.easeOut(duration: 0.12), value: hover)
        .rowAction(item.title) { open() }
        .contextMenu { switch item.id { case .assignment(let id): AssignmentMenu(ids: [id]); case .task(let id): Button("Open") { open() }; if !item.isDone { Button("Focus on This") { model.focusOn(.task(id)) } } } }
    }
    private func lower(_ s: String) -> String { for w in ["Today", "Tomorrow", "Yesterday"] where s.hasPrefix(w) { return w.lowercased() + s.dropFirst(w.count) }; return s }
    private func tick() { switch item.id { case .assignment(let id): model.toggleAssignment(id); case .task(let id): model.toggleTask(id) } }
    private func star() { switch item.id { case .assignment(let id): model.star([id], !item.isStarred); case .task(let id): model.star(task: id, !item.isStarred) } }
    private func open() { switch item.id { case .assignment(let id): if let a = model.data.assignments.first(where: { $0.id == id }) { if model.school.hasPages { model.school.show(id) } else { model.editor = .assignment(a, isNew: false) } }; case .task(let id): if let t = model.data.tasks.first(where: { $0.id == id }) { model.editor = .task(t, isNew: false) } } }
}

// MARK: The week's rings

/// The week's work as rings, one for each course, with the week before and after an arrow away. Pointing at a ring's name says whose it is.
struct ProgressGlance: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var offset = 0
    @State private var names = false
    var body: some View {
        let p = WorkProgress.week(model.data, today: model.schoolToday, now: model.now, calendar: model.schoolCalendar, offset: offset)
        VStack(alignment: .leading, spacing: 12) {
            HomeTitle("Progress") {
                arrow("chevron.left", "Week before") { offset -= 1 }.disabled(offset < -25)
                Button { offset = 0 } label: { Text(days(p)).monospacedDigit() }.disabled(offset == 0).help(offset == 0 ? "This week" : "Back to this week")
                arrow("chevron.right", "Week after") { offset += 1 }.disabled(offset > 25)
            }
            Divider().overlay(desk.border)
            if p.total == 0 { Text(offset < 0 ? "Nothing was due that week." : "Nothing is due \(offset == 0 ? "this" : "that") week.").font(desk.font(13)).foregroundStyle(desk.muted).frame(maxWidth: .infinity, minHeight: 90) }
            else {
                let kind = ProgressLook.of(model.homePreferences)
                Button { if kind == .bars { model.section = .tasks } else { withAnimation(.snappy(duration: 0.25)) { names.toggle() } } } label: { ProgressFigure(p, kind: kind, size: 176, text: desk.font(12.5), quiet: desk.muted) { color($0) }.frame(maxWidth: .infinity).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(names ? "Hide the courses" : "Show which ring is which").padding(.vertical, 6)
                if names, kind != .bars {
                    VStack(spacing: 2) {
                        ForEach(p.rings) { r in
                            HStack(spacing: 8) { Circle().fill(color(r)).frame(width: 8, height: 8); Text(r.name).lineLimit(1); Spacer(minLength: 4); Text("\(r.done)/\(r.total)").monospacedDigit().foregroundStyle(desk.muted) }
                                .font(desk.font(12.5)).hoverRow().rowAction { if let c = r.course { model.selectedCourseID = c; model.section = .school } else { model.section = .tasks } }
                        }
                    }.transition(.opacity)
                }
            }
        }
    }
    private func color(_ r: WorkProgress.Ring) -> Color { r.course == nil ? desk.accent : Color(hex: r.colorHex) }
    private func days(_ p: WorkProgress) -> String { let f = { (d: LocalDate) in model.date(d).formatted(.dateTime.month(.abbreviated).day()) }; return "\(f(p.from)) – \(f(p.to))" }
    private func arrow(_ symbol: String, _ name: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).frame(width: 20, height: 20).contentShape(Rectangle()) }.accessibilityLabel(name).help(name) }
}

// MARK: What needs saying

/// Only when there is something.
private struct HomeNotices: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        let w = Attention.warnings(model.data, feedConnected: model.hasFeedURL, now: model.now), out = SchoolDays.question(model.data, today: model.schoolToday, zone: model.schoolZone)
        if w.feed != nil || model.suggestedTimeZone != nil || w.needsTimeZone > 0 || w.needsReview > 0 || out != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let p = w.feed { line(p + " New or changed assignments may be missing.", "wifi.exclamationmark", "Check Settings") { model.section = .settings } }
                if let z = model.suggestedTimeZone {
                    line("Schoology’s times match \(TimeZone(identifier: z)?.localizedName(for: .generic, locale: .current) ?? z). Is that your school’s time zone?", "globe", "Use \(ZoneBook.find(z)?.city ?? z)") { model.setSchoolTimeZone(z) }
                } else if w.needsTimeZone > 0 { line("Set your school’s time zone to get the time of \(w.needsTimeZone) deadline\(w.needsTimeZone == 1 ? "" : "s").", "globe", "Set Time Zone") { model.section = .settings } }
                if let u = out {
                    row("Is school out for \(u.name.lowercased())?", "moon.zzz") { Button("No") { model.edit { SchoolDays.refuse(u, in: &$0) } }; Button("Yes…") { model.timetableSheet = .days(SchoolDayDraft(name: u.name, from: u.start, to: u.end)) } }
                }
                if w.needsReview > 0 { line("\(w.needsReview) assignment\(w.needsReview == 1 ? " has" : "s have") conflicting information.", "exclamationmark.triangle", "Review") { model.selectedCourseID = nil; model.section = .school } }
            }
        }
    }
    private func line(_ t: String, _ icon: String, _ button: String, _ go: @escaping () -> Void) -> some View { row(t, icon) { Button(button, action: go) } }
    private func row<B: View>(_ t: String, _ icon: String, @ViewBuilder _ b: () -> B) -> some View {
        HStack(spacing: 10) { Image(systemName: icon).foregroundStyle(desk.accent); Text(t).font(desk.font(13)); Spacer(); b() }.padding(.horizontal, 14).padding(.vertical, 10).background(desk.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: min(12, desk.cardRadius), style: .continuous))
    }
}
