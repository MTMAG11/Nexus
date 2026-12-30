import SwiftUI
import NexusCore
import NexusArt

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var capture = ""
    @State private var customizing = false
    @Environment(\.desk) private var desk

    /// One section, with a menu to move or hide it right where it is.
    private func sectionView(_ section: DashboardSection, _ cards: (DashboardSection) -> AnyView?) -> some View {
        cards(section).contextMenu {
            Button("Move to Top") { model.edit { DashboardLayout.moveToTop(&$0.preferences, section) } }
            Button("Move Up") { model.edit { DashboardLayout.moving(&$0.preferences, section, by: -1) } }
            Button("Move Down") { model.edit { DashboardLayout.moving(&$0.preferences, section, by: 1) } }
            Divider()
            Button("Hide This Section") { model.edit { DashboardLayout.setHidden(&$0.preferences, section, true) } }
        }
    }

    var body: some View {
        let cal = model.schoolCalendar      // days are the school's, so counts, lists and the Tomorrow panel never disagree
        let now = model.now
        let today = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let weekEnd = cal.date(byAdding: .day, value: 8, to: today)!
        let tasks = model.data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted }
        let work = model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen }
        let priorityTasks = tasks.filter { model.isStarred($0.priorityDay) }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let priorityWork = work.filter { model.isStarred($0.priorityDay) && !$0.isSettledBySchool }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        // Each item is listed once: priorities lead, tomorrow belongs to the rail, and the rest are not repeated.
        let priorityIDs = Set(priorityTasks.map(\.id) + priorityWork.map(\.id))
        let overdueTasks = tasks.filter { $0.isOverdue(now: now, calendar: cal) && !priorityIDs.contains($0.id) }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }       // Missing work may have no date
        let overdueWork = work.filter { $0.isOverdue(now: now, calendar: cal) && !priorityIDs.contains($0.id) }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }       // Missing work may have no date
        let dueTodayRest = tasks.filter { t in t.dueDate.map { Format.dueDate($0, hasTime: t.hasTime) == model.schoolToday } == true && !t.isOverdue(now: now, calendar: cal) && !priorityIDs.contains(t.id) }
        let dueTodayWork = work.filter { a in a.dueDate.map { Format.dueDate($0, hasTime: a.hasTime) == model.schoolToday } == true && !a.isOverdue(now: now, calendar: cal) && !priorityIDs.contains(a.id) }
            .sorted { $0.dueDate! < $1.dueDate! }
        let upcomingWork = work.filter { a in a.dueDate.map { (2..<8).contains(model.schoolToday.days(until: Format.dueDate($0, hasTime: a.hasTime))) } == true && !priorityIDs.contains(a.id) }
            .sorted { $0.dueDate! < $1.dueDate! }
        let schedule = model.visibleAgenda(from: today, to: tomorrow).filter { !$0.isDeadline && $0.category != .school && $0.category != .workSessions }
        let classesToday = model.visibleAgenda(from: today, to: tomorrow).filter { $0.category == .school }.count
        let upcomingEvents = model.agenda(from: tomorrow, to: weekEnd).filter { i in      // a week of ordinary classes hid the one event in it
            if case .classBlock = i.kind { return false }; return !i.isDeadline }
        let deadlines = model.agenda(from: today, to: cal.date(byAdding: .day, value: 30, to: today)!).filter {
            switch $0.kind {
            case .projectDeadline, .milestone: return !$0.completed
            default: return false
            }
        }
        let projects = model.data.projects.filter { !$0.archived }
        let assessments = work.filter { a in
            a.isAssessment
                && a.dueDate.map { DueDate.start($0, hasTime: a.hasTime, calendar: cal) }.map { $0 >= weekEnd && $0 < cal.date(byAdding: .day, value: 30, to: today)! } == true
        }.sorted { $0.dueDate! < $1.dueDate! }

        // Sections with nothing to show are left out altogether; the page is only what there is.
        let cards: (DashboardSection) -> AnyView? = { section in
            switch section {
            case .overdue:
                guard !overdueTasks.isEmpty || !overdueWork.isEmpty else { return nil }
                return AnyView(FeedSection(title: Assignment.lateTitle(missing: overdueWork.filter(\.isReportedMissing).count, overdue: overdueTasks.count + overdueWork.filter { !$0.isReportedMissing }.count), count: overdueTasks.count + overdueWork.count, tint: .red) {
                    ForEach(overdueWork.prefix(5)) { AssignmentRow(assignment: $0) }
                    ForEach(overdueTasks.prefix(5)) { TaskRow(task: $0) }
                    HStack(spacing: 16) {
                        if overdueWork.count > 5 {
                            Button("Review all \(overdueWork.count) overdue") { model.section = .inbox }
                        }
                        if overdueTasks.count > 5 { Button("Show all tasks") { model.section = .tasks } }
                    }
                    .buttonStyle(.link).font(desk.font(12.5)).padding(.leading, 8)
                })
            case .classes, .progress:      // the line at the top, and the ring beside the lists
                return nil
            case .priorities:
                guard !priorityTasks.isEmpty || !priorityWork.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Prioritized", count: priorityTasks.count + priorityWork.count, tint: Theme.warm) {
                    ForEach(priorityWork) { AssignmentRow(assignment: $0) }
                    ForEach(priorityTasks) { TaskRow(task: $0) }
                })
            case .todos:
                guard !dueTodayRest.isEmpty || !dueTodayWork.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Due today", count: dueTodayRest.count + dueTodayWork.count) {
                    ForEach(dueTodayWork) { AssignmentRow(assignment: $0) }
                    ForEach(dueTodayRest.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }) { TaskRow(task: $0) }
                })
            case .assignments:
                guard !upcomingWork.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Later this week", count: upcomingWork.count) {
                    ForEach(upcomingWork.prefix(7)) { AssignmentRow(assignment: $0) }
                    if upcomingWork.count > 7 { Button("Show all") { model.section = .tasks }.buttonStyle(.link).font(desk.font(12.5)).padding(.leading, 8) }
                })
            case .events:
                guard !schedule.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Today’s events", count: schedule.count) {
                    ForEach(schedule) { AgendaRow(item: $0) }
                })
            case .comingUp:
                guard !upcomingEvents.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Coming up", count: upcomingEvents.count) {
                    ForEach(upcomingEvents.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                })
            case .assessments:
                guard !assessments.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Assessments ahead", count: assessments.count, tint: Theme.warm) {
                    ForEach(assessments.prefix(5)) { AssignmentRow(assignment: $0) }
                })
            case .deadlines:
                guard !deadlines.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Deadlines", tint: Theme.rose) {
                    ForEach(deadlines.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                })
            case .projects:
                guard !projects.isEmpty else { return nil }
                return AnyView(FeedSection(title: "Projects") {
                    ForEach(projects.prefix(5)) { p in
                        let fraction = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
                        HStack {
                            Image(systemName: p.icon).foregroundStyle(Color(hex: p.colorHex)).frame(width: 20)
                            Text(p.name).lineLimit(1)
                            Spacer()
                            ProgressView(value: fraction ?? 0).tint(Color(hex: p.colorHex)).frame(width: 110)
                            Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
                                .deskFont(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                        }
                        .hoverRow()
                        .rowAction { model.selectedProjectID = p.id; model.section = .projects }
                    }
                })
            }
        }

        let snap = DaySnapshot.make(model.data, now: now, calendar: cal)
        let heroShown = model.hasTimetable && !DashboardLayout.hidden(model.data.preferences).contains(.classes)
        let heroBlock = snap.current ?? snap.next
        let ambient = Color(hex: heroBlock?.colorHex ?? "#8E8E93")
        let shown = DashboardLayout.visible(model.data.preferences) { $0 != .classes && $0 != .progress && cards($0) != nil }
        let laterHero = TodayHero.showsLater(snap)

        let feed = VStack(alignment: .leading, spacing: 34) {
            VStack(alignment: .leading, spacing: 34) {
                if heroShown { TodayHero(snap: snap) }
                inlineCapture
            }
            .modifier(WindowPanel(on: desk.style.panel == .window))
            if hasNotices(now: now) { notices(now: now) }
            ForEach(shown) { sectionView($0, cards) }
            if shown.isEmpty {
                if DashboardLayout.visible(model.data.preferences, hasContent: { _ in true }).isEmpty {
                    Text("Every section is hidden. Customize brings them back.").font(desk.font(14)).foregroundStyle(desk.muted)
                } else {
                    ClearDay(next: work.filter { (Workload.deadline($0.dueDate, hasTime: $0.hasTime, calendar: cal) ?? .distantPast) > now }.min { $0.dueDate! < $1.dueDate! })
                }
            }
        }
        let rail = VStack(alignment: .leading, spacing: 18) {
            if !DashboardLayout.hidden(model.data.preferences).contains(.progress) { ProgressGlance().contextMenu { Button("Hide Progress") { model.edit { DashboardLayout.setHidden(&$0.preferences, .progress, true) } } } }
            TomorrowGlance(workOnly: laterHero).deskSurface(padding: 14)
            WeekStrip().deskSurface(padding: 12)
            CoursesGlance()
            ActivityLine(now: now)
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            // The school's day, the same one the week strip and the Day Line call today.
                            let shownDay = model.date(model.schoolToday)
                            Text(shownDay.formatted(.dateTime.weekday(.wide))).font(desk.font(26, heading: true)).tracking(desk.tracking * 0.4)
                            Text(shownDay.formatted(.dateTime.month(.wide).day())).font(desk.font(26, .regular)).foregroundStyle(desk.muted)
                        }
                        let line = summary(model.workCounts, schedule.count, classesToday)
                        if !line.isEmpty { Text(line).font(desk.font(13)).foregroundStyle(desk.muted) }
                    }
                    Spacer()
                    Button { customizing = true } label: { Image(systemName: "slider.horizontal.3").deskFont(size: 13, weight: .medium).frame(width: 34, height: 30) }
                        .buttonStyle(.plain)
                        .deskGlass(Capsule(), interactive: true)
                        .help("Choose which sections show and in what order")
                        .popover(isPresented: $customizing, arrowEdge: .bottom) { DashboardCustomizer() }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 44) {
                        feed.frame(minWidth: 520)
                        rail.frame(width: 330)
                    }
                    .frame(minWidth: 900)
                    VStack(alignment: .leading, spacing: 26) { feed; rail }
                }
            }
            .padding(.horizontal, 44).padding(.top, 22).padding(.bottom, 40)
            .frame(maxWidth: 1360 * DeskFonts.boost)
            .frame(maxWidth: .infinity)
        }
        .background(alignment: .top) {
            // The class that is on tints the top of the page: course colour meaning a course, as a glow, not a fill.
            RadialGradient(colors: [ambient.opacity(desk.isDark ? 0.085 : 0.06), .clear], center: .init(x: 0.25, y: 0), startRadius: 0, endRadius: 460)
                .frame(height: 560).frame(maxWidth: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.9), value: heroBlock?.colorHex)
        }
    }

    /// Adding something is a line of the page, like any other: quiet until you use it.
    private var inlineCapture: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "plus").deskFont(size: 12, weight: .medium).foregroundStyle(desk.muted).frame(width: 20)
                TextField("Add a task or assignment", text: $capture)
                    .textFieldStyle(.plain).font(desk.font(14))
                    .onSubmit { model.capture(capture); capture = "" }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(desk.border.opacity(0.7)).frame(height: 1) }
            if !capture.isEmpty { CapturePreview(text: capture) }
        }
    }

    /// An empty stack would still take a gap of its own.
    private func hasNotices(now: Date) -> Bool {
        let w = Attention.warnings(model.data, feedConnected: model.hasFeedURL, now: now)
        return SchoolDays.question(model.data, today: model.schoolToday, zone: model.schoolZone) != nil || w.feed != nil || model.suggestedTimeZone != nil || w.needsTimeZone > 0 || w.needsReview > 0
    }
    /// Anything the app needs said: only when there is something.
    @ViewBuilder private func notices(now: Date) -> some View {
        let warnings = Attention.warnings(model.data, feedConnected: model.hasFeedURL, now: now)
        VStack(alignment: .leading, spacing: 8) {
            if let problem = warnings.feed {
                notice(problem + " New or changed assignments may be missing.", "wifi.exclamationmark", "Check Settings") { model.section = .settings }
            }
            if let zone = model.suggestedTimeZone {
                notice("Schoology’s times match \(TimeZone(identifier: zone)?.localizedName(for: .generic, locale: .current) ?? zone). Use that as your school’s time zone?",
                       "globe", "Use \(ZoneBook.find(zone)?.city ?? zone)") { model.setSchoolTimeZone(zone) }
            } else if warnings.needsTimeZone > 0 {
                notice("Set your school’s time zone to get the time of \(warnings.needsTimeZone) deadline\(warnings.needsTimeZone == 1 ? "" : "s").",
                       "globe", "Set Time Zone") { model.section = .settings }
            }
            if let u = SchoolDays.question(model.data, today: model.schoolToday, zone: model.schoolZone) {
                HStack(spacing: 10) {
                    Image(systemName: "moon.zzz").foregroundStyle(desk.accent)
                    Text("Is school out for \(u.name.lowercased())?"); Spacer()
                    Button("No") { model.edit { SchoolDays.refuse(u, in: &$0) } }
                    Button("Yes…") { model.timetableSheet = .days(SchoolDayDraft(name: u.name, from: u.start, to: u.end)) }
                }
                .padding(12).background(desk.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
            }
            if warnings.needsReview > 0 {
                notice("\(warnings.needsReview) assignment\(warnings.needsReview == 1 ? " has" : "s have") conflicting information.",
                       "exclamationmark.triangle.fill", "Review") { model.selectedCourseID = nil; model.section = .school }
            }
        }
    }

    private func notice(_ text: String, _ icon: String, _ button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.warm)
            Text(text)
            Spacer()
            Button(button, action: action)
        }
        .padding(12)
        .background(Theme.warm.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    private func greeting(_ now: Date) -> String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private func summary(_ counts: WorkCounts, _ events: Int, _ classes: Int) -> String {
        var parts: [String] = []
        if classes > 0 { parts.append("\(classes) class\(classes == 1 ? "" : "es")") }
        if counts.overdue > 0 { parts.append("\(counts.overdue) overdue") }
        if counts.dueToday > 0 { parts.append("\(counts.dueToday) due today") }
        if events > 0 { parts.append("\(events) event\(events == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")   // nothing to count: the page says so once, in its own clear-day panel
    }
}


/// Today's classes as they stand: what is on now, what is next, and the rest of the day.
private struct TodayTimetable: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.hasTimetable {
            let today = model.resolved(model.schoolToday)
            Card(title: "Today's classes", tint: Theme.moss) {
                HStack {
                    if let label = today.label { Text(label).deskFont(.callout, weight: .semibold) }
                    if let name = today.exceptionName, today.state != .school { Text(name).foregroundStyle(.secondary) }
                    Spacer()
                    Button("Open Schedule") { model.goToSchoolToday(); model.section = .schedule }.buttonStyle(.link)
                }
                if today.state == .school { NowAndNext(); ScheduleDay(day: model.schoolToday, compact: true) }
                else { Hint(today.state == .closed ? "No school today." : "No classes today.") }
            }
        }
    }
}


/// What Today shows when nothing is due: a finished state, not a blank page. It says so, and what is next.
struct ClearDay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var next: Assignment?
    var body: some View {
        VStack(spacing: 14) {
            if let course = model.course(next?.courseID) {
                // The next course's own picture, moving: a clear day is a good moment to look at it.
                CoverView(course: course)
                    .frame(width: 260, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .bottomTrailing) { Image(systemName: "checkmark.seal.fill").foregroundStyle(.white).padding(8).shadow(radius: 3) }
            } else {
                Image(systemName: "checkmark.seal").deskFont(size: 38, weight: .light).foregroundStyle(desk.accent.opacity(0.85))
            }
            Text("You're clear for today").font(desk.font(20, heading: true))
            if let next, let due = next.dueDate {
                VStack(spacing: 6) {
                    Text("Next up").font(desk.font(11, .semibold)).textCase(.uppercase).tracking(0.8).foregroundStyle(desk.muted)
                    Text(next.title).font(desk.font(15, .semibold)).multilineTextAlignment(.center).lineLimit(2)
                    HStack(spacing: 6) {
                        if !next.courseName.isEmpty { Circle().fill(Color(hex: model.course(next.courseID)?.colorHex ?? "#8E8E93")).frame(width: 8, height: 8); Text(next.courseName) }
                        Text("·").foregroundStyle(desk.muted)
                        Text(Format.due(due, hasTime: next.hasTime))
                    }
                    .font(desk.font(13)).foregroundStyle(desk.muted)
                }
                .padding(.top, 2)
                Button("See everything coming up") { model.section = .tasks }.buttonStyle(.bordered).controlSize(.large).padding(.top, 4)
            } else {
                Text("Nothing is due soon. Add something above, or enjoy the time.").font(desk.font(13)).foregroundStyle(desk.muted).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .deskSurface(padding: 36)
    }
}

/// The week's work as rings, one for each course, with the week before and after an arrow away.
struct ProgressGlance: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var offset = 0
    var body: some View {
        let p = WorkProgress.week(model.data, today: model.schoolToday, now: model.now, calendar: model.schoolCalendar, offset: offset)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                SectionTitle("Progress"); Spacer()
                arrow("chevron.left", "Week before") { offset -= 1 }.disabled(offset < -25)
                Button { offset = 0 } label: { Text(days(p)).font(desk.font(12)).monospacedDigit().foregroundStyle(desk.muted) }.buttonStyle(.plain).disabled(offset == 0).help(offset == 0 ? "This week" : "Back to this week")
                arrow("chevron.right", "Week after") { offset += 1 }.disabled(offset > 25)
            }
            if p.total == 0 { Text(offset < 0 ? "Nothing was due." : "Nothing is due.").font(desk.font(13)).foregroundStyle(desk.muted) }
            else {
                HStack(spacing: 18) {
                    ProgressRings(p, size: 132) { color($0) }.help(p.words)
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(p.rings.prefix(7)) { r in
                            HStack(spacing: 7) {
                                Circle().fill(color(r)).frame(width: 7, height: 7)
                                Text(r.name).lineLimit(1); Spacer(minLength: 4)
                                Text("\(r.done)/\(r.total)").monospacedDigit().foregroundStyle(desk.muted)
                            }
                            .font(desk.font(12)).contentShape(Rectangle())
                            .onTapGesture { if let c = r.course { model.selectedCourseID = c; model.section = .school } else { model.section = .tasks } }
                            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                        }
                    }
                }
            }
        }
        .deskSurface(padding: 14)
    }
    private func color(_ r: WorkProgress.Ring) -> Color { r.course == nil ? desk.accent : Color(hex: r.colorHex) }
    private func days(_ p: WorkProgress) -> String { let f = { (d: LocalDate) in model.date(d).formatted(.dateTime.month(.abbreviated).day()) }; return "\(f(p.from)) – \(f(p.to))" }
    private func arrow(_ symbol: String, _ name: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(desk.muted).accessibilityLabel(name) }
}
