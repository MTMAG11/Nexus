import SwiftUI
import NexusCore
import NexusArt

/// The day in the order the student gave it: the class that is on, then what there is to do, then the courses and the week.
struct TodayScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    /// The page's own width, which Studio beside it takes from: the kind of device says nothing about that.
    @State private var width: CGFloat = 0
    @State private var adding = false
    @State private var place = ScrollPosition()

    var body: some View {
        let sections = WorkList.groups(model.work, now: model.now, calendar: model.calendar), groups = Dictionary(uniqueKeysWithValues: sections.map { ($0.kind, $0.items) })
        let soon = (groups[.week] ?? []) + (groups[.later] ?? []), p = model.homePreferences, parts = HomeBlock.shown(p), gap = 22 * look.gap
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: gap) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(subtitle()).font(.subheadline.weight(.medium)).foregroundStyle(look.accent)
                            .accessibilityLabel(subtitle()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("today-facts")
                        Text(DayVoice.headline(DayVoice.Facts(model.work, today: model.today))).font(look.title(width >= 720 ? .largeTitle : .title1)).fontDesign(nil).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("headline")
                        ConnectionLine()
                    }.padding(.horizontal, 4)
                    ZoneQuestion()
                    if !model.asksForZone { BreakQuestion() }
                    if width >= 720, p.dashboardOneColumn != true {
                        // A tablet has room for both: the day across, under it the courses and, beside them, what there is to do.
                        let left = parts.filter { !$0.isBeside && $0 != .day }, kept = parts.filter(\.isBeside), right = p.homeBlocks == nil ? kept.reversed() : kept
                        if parts.contains(.day) { DayStrip(wide: true) }
                        if left.allSatisfy({ isEmpty($0) }) { ForEach(right) { part($0, sections, groups, soon, wide: false) } }
                        else {
                            HStack(alignment: .top, spacing: 28) {
                                VStack(alignment: .leading, spacing: gap) { ForEach(left) { part($0, sections, groups, soon, wide: true) } }.frame(maxWidth: .infinity)
                                VStack(alignment: .leading, spacing: gap) { ForEach(right) { part($0, sections, groups, soon, wide: false) } }.frame(width: width >= 1040 ? 380 : width >= 820 ? 330 : 300)
                            }
                        }
                    } else { ForEach(parts) { part($0, sections, groups, soon, wide: false) } }
                }
                .padding(.horizontal, width >= 720 ? 28 : 16).padding(.top, 2).padding(.bottom, model.hasSide ? 28 : model.studio == nil ? 28 : 380).frame(maxWidth: 1320).frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // What is tried is seen from the top of the page, also where the panel has just made it narrower.
            .scrollPosition($place).onChange(of: model.studio == nil) { _, closed in if !closed { Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(.snappy) { place.scrollTo(edge: .top) } } } }
            .refreshable { await Task { await model.readSchoology() }.value }      // its own: leaving the page does not stop it
            .screen(look).workDestinations()
            .navigationTitle(model.clock.text(model.today, .dateTime.weekday(.wide))).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The page names the day itself, larger; the bar keeps the name for the way back.
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                if !model.hasSide {
                    ToolbarItem(placement: .topBarLeading) { Button { model.openStudio() } label: { Label("Customize", systemImage: "paintbrush.pointed") }.accessibilityIdentifier("customize") }
                    ToolbarItemGroup(placement: .topBarTrailing) { InboxButton(); Button { model.openSettings() } label: { Image(systemName: "person.crop.circle") }.accessibilityLabel("Account and settings").accessibilityIdentifier("settings"); AddButton { adding = true } }
                }
            }
            .toolbarVisibility(model.hasSide ? .hidden : .automatic, for: .navigationBar)
        }
        .sheet(isPresented: Bindable(model).showsSettings) { SettingsScreen().asksAboutDevices(model, isActive: true).onAppear { model.settingsAreUp = true }.onDisappear { model.settingsAreUp = false }.presentationSizing(.page) }      // an iPad has room for the galleries; a phone looks the same
        .sheet(isPresented: $adding) { AddTaskSheet() }
    }
    private var events: [AgendaItem] { let from = model.today.instant(minute: 0, in: model.schoolZone); return HomeAhead.events(model.data, external: model.otherEvents(from: from, to: model.today.adding(days: 8).instant(minute: 0, in: model.schoolZone), zone: model.schoolZone), today: model.today, now: model.now, calendar: model.calendar) }
    private func isEmpty(_ b: HomeBlock) -> Bool { switch b { case .courses: model.courses.isEmpty; case .events: events.isEmpty; case .projects: HomeAhead.projects(model.data).isEmpty; default: false } }
    @ViewBuilder private func part(_ b: HomeBlock, _ sections: [WorkSection], _ groups: [WorkSection.Kind: [WorkEntry]], _ soon: [WorkEntry], wide: Bool) -> some View {
        switch b {
        case .day: DayStrip()
        case .todo: lists(sections, groups, soon)
        case .courses: if wide { CourseWall() } else { CourseRail() }
        case .progress: WeekProgress()
        case .events: HomeEvents(events: events)
        case .projects: HomeProjects()
        }
    }
    @ViewBuilder private func lists(_ sections: [WorkSection], _ groups: [WorkSection.Kind: [WorkEntry]], _ soon: [WorkEntry]) -> some View {
        let p = model.homePreferences
        if let v = groups[.starred], TodoPart.starred.isShown(p) { WorkPanel(title: "Prioritized", entries: v) }
        if let v = groups[.overdue], TodoPart.overdue.isShown(p) { WorkPanel(title: sections.first { $0.kind == .overdue }?.title ?? "", entries: v, color: look.danger) }
        if let v = groups[.today], TodoPart.near.isShown(p) { WorkPanel(title: "Today", entries: v) }
        if let v = groups[.tomorrow], TodoPart.near.isShown(p) { WorkPanel(title: "Tomorrow", entries: v, saysDay: false) }
        if model.work.isEmpty {
            Panel { EmptyNote(symbol: "tray", title: "Nothing here yet", text: "Add a task, or sign in to Schoology in Settings to see your schoolwork.", action: ("Open Settings", { model.openSettings() })) }
        } else if groups[.starred] == nil, groups[.overdue] == nil, groups[.today] == nil, groups[.tomorrow] == nil {
            Panel { EmptyNote(symbol: "checkmark", title: soon.isEmpty ? "No open work" : "Nothing due today or tomorrow", text: "") }
        }
        if !soon.isEmpty, TodoPart.soon.isShown(p) { WorkPanel(title: "Coming up", entries: Array(soon.prefix(3))) }
        let new = model.newGrades; if !new.isEmpty { NewGrades(all: new) }
    }
    private func subtitle() -> String {
        [model.clock.text(model.today, .dateTime.weekday(.wide)) + ", " + model.clock.text(model.today, .dateTime.month(.wide).day()), model.day.day.label, model.travelling && !model.showsLocalTime ? "school time" : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

extension MobileModel {
    /// What comes next in a course.
    func next(in c: Course) -> WorkEntry? { WorkList.groups(work, courseID: c.id, now: now, calendar: calendar).first { [.starred, .overdue, .today, .tomorrow, .week, .later].contains($0.kind) }?.items.first }
}
/// The courses side by side under the thumb, each as its picture.
private struct CourseRail: View {
    @Environment(MobileModel.self) private var model
    var body: some View {
        if !model.courses.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Courses").padding(.horizontal, 4)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) { ForEach(model.courses) { c in CourseDoor(course: c, height: 96).frame(width: 196) } }.scrollTargetLayout()
                }
                .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, 16, for: .scrollContent).padding(.horizontal, -16).scrollClipDisabled()
            }
        }
    }
}
private struct CourseWall: View {
    @Environment(MobileModel.self) private var model
    var body: some View { if !model.courses.isEmpty { LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 380), spacing: 18)], spacing: 18) { ForEach(model.courses) { CourseDoor(course: $0, height: 120) } } } }
}
private struct CourseDoor: View {
    @Environment(MobileModel.self) private var model
    var course: Course, height: CGFloat
    var body: some View {
        Button { model.tab = .courses; model.courseToOpen = course.id } label: { CourseCard(course: course, next: model.next(in: course), height: height) }
            .buttonStyle(Press()).accessibilityIdentifier("today-course-\(course.name)").contextMenu { Button("Hide Courses from Today", systemImage: "eye.slash") { model.hide(.courses) } }
    }
}
/// A card gives a little under the finger.
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.975 : 1).animation(.snappy(duration: 0.18), value: c.isPressed) } }

/// The week's work as the student wants it drawn. Held, it can be drawn otherwise or put away; so it can in Studio.
private struct WeekProgress: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let p = WorkProgress.week(model.data, today: model.today, now: model.now, calendar: model.calendar, firstWeekday: Calendar.current.firstWeekday), kind = ProgressLook.of(model.homePreferences)
        if p.total > 0 {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "This week").padding(.horizontal, 4)
                Panel {
                    if kind == .rings {
                        let l = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 20))
                        l {
                            ProgressFigure(p, kind: .rings, size: 124, text: .subheadline, quiet: look.quiet) { color($0) }
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(p.rings.prefix(8)) { r in
                                    Button { if let c = r.course { model.courseToOpen = c; model.tab = .courses } else { model.tab = .tasks } } label: {
                                        HStack(spacing: 8) { Circle().fill(color(r)).frame(width: 8, height: 8); Text(r.name).lineLimit(1); Spacer(minLength: 4); Text("\(r.done)/\(r.total)").monospacedDigit().foregroundStyle(look.quiet) }.font(.subheadline).frame(minHeight: 28).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityLabel("\(r.name), \(r.done) of \(r.total) done")
                                }
                            }
                        }
                    } else { ProgressFigure(p, kind: kind, size: 124, text: .subheadline, quiet: look.quiet) { color($0) } }
                }
                .contextMenu {
                    Picker("Shown as", selection: Binding { kind } set: { k in model.arrange { $0.progressKind = k == .rings ? nil : k.rawValue } }) { ForEach(ProgressLook.allCases) { Text($0.title).tag($0) } }
                    Button("Hide from Today", systemImage: "eye.slash") { model.hide(.progress) }
                }
            }
            .accessibilityIdentifier("week-progress")
        }
    }
    private func color(_ r: WorkProgress.Ring) -> Color { r.course == nil ? look.accent : look.course(r.colorHex) }
}

/// The student's own events of the coming week.
private struct HomeEvents: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var events: [AgendaItem]
    var body: some View {
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Events").padding(.horizontal, 4)
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(events.prefix(5)) { e in
                    Button { model.tab = .calendar } label: {
                        HStack(spacing: 11) {
                            Capsule().fill(e.colorHex == AgendaItem.plain ? look.accent : look.course(e.colorHex)).frame(width: 4, height: 32)
                            VStack(alignment: .leading, spacing: 1) { Text(e.title).lineLimit(1); Text([when(e), e.subtitle].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(look.quiet).lineLimit(1) }
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 14).frame(minHeight: 50).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("home-event")
                } } }
            }.contextMenu { Button("Hide from Today", systemImage: "eye.slash") { model.arrange { HomeBlock.events.show(false, in: &$0) } } }
        }
    }
    private func when(_ e: AgendaItem) -> String {
        let d = max(model.today, LocalDate(e.start, zone: model.schoolZone)), n = model.today.days(until: d), day = n == 0 ? "Today" : n == 1 ? "Tomorrow" : model.clock.text(d, .dateTime.weekday(.wide))
        return e.allDay ? day : day + " " + model.clock.time(e.start)
    }
}
/// Bigger things and how far they are.
private struct HomeProjects: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let all = HomeAhead.projects(model.data)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Projects").padding(.horizontal, 4)
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(all.prefix(5)) { p in
                    let f = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
                    NavigationLink(value: PlanPlace.project(p.id)) {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack { Text(p.name).lineLimit(1); Spacer(minLength: 8); Text(f.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "").font(.footnote).monospacedDigit().foregroundStyle(look.quiet) }
                            GeometryReader { g in Capsule().fill(look.line); Capsule().fill(look.course(p.colorHex)).frame(width: g.size.width * (f ?? 0)) }.frame(height: 5)
                        }.padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 50).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("home-project")
                } } }
            }.contextMenu { Button("Hide from Today", systemImage: "eye.slash") { model.arrange { HomeBlock.projects.show(false, in: &$0) } } }
        }
    }
}

/// Scores that have just come in, each leading to its course's grades.
private struct NewGrades: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var all: [(course: Course, change: CourseGrade.Change)]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "New grades", count: all.count).padding(.horizontal, 4)
            Panel(padding: 0) { VStack(spacing: 0) { ForEach(Array(all.prefix(4).enumerated()), id: \.offset) { i, g in
                Button { model.openGrades(g.course.id) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) { Text(g.change.n).lineLimit(2).multilineTextAlignment(.leading); HStack(spacing: 6) { Circle().fill(look.course(g.course.colorHex)).frame(width: 8, height: 8); Text(g.course.nickname ?? g.course.name).lineLimit(1) }.font(.footnote).foregroundStyle(look.quiet) }
                        Spacer(minLength: 6)
                        Text(model.gradesHidden ? "•••" : g.change.from.isEmpty ? g.change.to : "\(g.change.from) → \(g.change.to)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("new-grade")
                if i < min(4, all.count) - 1 { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 14) }
            } } }
        }
    }
}

/// Today's classes in little height: the one that is on, or the next, on its picture with the minutes it has; what follows in a row to slide; the whole day when asked.
struct DayStrip: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    /// The picture and the row side by side.
    var wide = false
    @State private var showsAll = false
    private struct Stop: Identifiable { var id: String; var start: Date; var end: Date; var title: String; var place: String; var color: String; var course: UUID?; var quiet: Bool; var isEvent = false; var block: UUID? = nil }

    private var stops: [Stop] {
        // What to have ready when walking in: work of that class still open and due today.
        let due = Dictionary(grouping: model.work.filter { $0.day == model.today && !$0.isDone && !$0.isSettled && $0.courseID != nil }) { $0.courseID }.mapValues(\.count)
        let blocks = model.day.day.blocks.filter { $0.block.kind != .passing }.map { b in
            Stop(id: b.id, start: b.start, end: b.end, title: model.course(b.schoolClass?.courseID)?.nickname ?? b.title, place: [b.room, b.schoolClass?.courseID.flatMap { due[$0] }.map { "\($0) due today" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), color: b.colorHex, course: b.schoolClass?.courseID, quiet: !b.isClass, block: b.block.id) }
        let from = model.today.instant(minute: 0, in: model.schoolZone), to = model.today.adding(days: 1).instant(minute: 0, in: model.schoolZone)
        // A task of one's own stands in the list below, with its time; here it would be there twice.
        let own = Agenda.items(model.data, external: model.otherEvents(from: from, to: to, zone: model.schoolZone), from: from, to: to, calendar: model.calendar).filter { i in switch i.kind { case .classBlock, .task: false; default: !i.allDay && !i.isDeadline } }
            .map { Stop(id: $0.id, start: $0.start, end: $0.end, title: $0.title, place: $0.subtitle, color: $0.colorHex, course: nil, quiet: false, isEvent: true) }
        return (blocks + own).sorted { ($0.start, $0.title) < ($1.start, $1.title) }
    }
    private var allDay: [AgendaItem] {
        let from = model.today.instant(minute: 0, in: model.schoolZone), to = model.today.adding(days: 1).instant(minute: 0, in: model.schoolZone)
        return Agenda.items(model.data, external: model.otherEvents(from: from, to: to, zone: model.schoolZone), from: from, to: from.addingTimeInterval(3600), calendar: model.calendar).filter { $0.allDay && !$0.isDeadline }
    }
    var body: some View {
        let all = stops, closed = model.day.day.state == .closed, ahead = all.filter { $0.end > model.now && !(closed && $0.block != nil) }, days = allDay
        let lead = ahead.first { $0.start <= model.now && !$0.quiet } ?? ahead.first { !$0.quiet }, rest = ahead.filter { $0.id != lead?.id }, big = type.isAccessibilitySize
        // A weekend has no classes to show, and the question of a Sunday evening is when Monday begins.
        if !all.isEmpty || model.day.day.state != .none || !days.isEmpty || nextSchool != nil {
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    let across = wide && lead != nil && !big
                    (across ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))) {
                        if closed { line("No school today", model.day.day.exceptionName ?? nextSchool) }
                        else if lead == nil, !all.isEmpty { line("Nothing more today", nextSchool) }
                        else if all.isEmpty, let nextSchool { line("No classes today", nextSchool) }
                        if let lead {
                            StopCard(title: lead.title, place: lead.place, color: lead.color, course: model.course(lead.course), start: lead.start, end: lead.end, tall: across) { go(lead) }
                                .frame(maxWidth: across ? 340 : .infinity).contextMenu { cancel(lead) }
                        }
                        if !showsAll, !(rest.isEmpty && days.isEmpty && all.count <= 1) {
                            if big { ForEach(rest.prefix(2)) { row($0, past: false, next: false) }; more(all.count) }
                            else {
                                HStack(spacing: 0) {
                                    ScrollView(.horizontal) {
                                        HStack(spacing: 0) {
                                            ForEach(days) { d in chip("All day", d.title, d.colorHex) }
                                            ForEach(rest) { s in Button { go(s) } label: { chip(when(s, first: s.id == rest.first?.id), s.title, s.quiet ? nil : s.color, across ? s.place : "") }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel([s.title, s.place, model.clock.time(s.start)].filter { !$0.isEmpty }.joined(separator: ", ")).contextMenu { cancel(s) } }
                                            if rest.isEmpty, days.isEmpty { Text("Nothing after this").font(.footnote).foregroundStyle(look.quiet).padding(.horizontal, 14) }
                                        }.padding(.leading, across ? 6 : 0)
                                    }.scrollIndicators(.hidden)
                                    more(all.count)
                                }.frame(minHeight: 54)
                            }
                        }
                    }
                    if showsAll {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(days) { i in HStack(spacing: 8) { Circle().fill(Color(hex: i.colorHex)).frame(width: 8, height: 8); Text(i.title); Spacer(); Text("All day").foregroundStyle(look.quiet) }.font(.subheadline).padding(.horizontal, 14).padding(.top, 12).accessibilityElement(children: .combine) }
                            ForEach(all) { s in row(s, past: s.end <= model.now, next: s.id == rest.first?.id) }
                            Button { withAnimation(.snappy(duration: 0.24)) { showsAll = false } } label: { Label("Show less", systemImage: "chevron.up").font(.footnote.weight(.medium)).foregroundStyle(look.quiet).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("less-day")
                        }.padding(.top, 6).fixedSize(horizontal: false, vertical: true)      // the line through the rows would take all the height there is
                    }
                }
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("day-line")
        }
    }
    private func go(_ s: Stop) { if let c = s.course { model.tab = .courses; model.courseToOpen = c } else if s.isEvent { model.tab = .calendar } }
    private func when(_ s: Stop, first: Bool) -> String {
        if s.start <= model.now { return "Now" }
        let m = Int(ceil(s.start.timeIntervalSince(model.now) / 60)); return first && m <= 60 ? "in \(m) min" : model.clock.time(s.start)
    }
    private func more(_ n: Int) -> some View {
        Button { withAnimation(.snappy(duration: 0.24)) { showsAll = true } } label: { Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(look.quiet).frame(width: 46, height: 54).contentShape(Rectangle()) }
            .buttonStyle(.plain).overlay(alignment: .leading) { Rectangle().fill(look.line).frame(width: 0.5, height: 26) }.accessibilityLabel("The whole day").accessibilityIdentifier("whole-day")
    }
    private func chip(_ time: String, _ title: String, _ color: String?, _ place: String = "") -> some View {
        HStack(spacing: 9) {
            Capsule().fill(color.map { look.course($0) } ?? look.line).frame(width: 3, height: place.isEmpty ? 30 : 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(time).font(.caption).monospacedDigit().foregroundStyle(look.quiet)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(color == nil ? look.quiet : look.ink)
                if !place.isEmpty { Text(place).font(.caption).foregroundStyle(look.quiet) }
            }.lineLimit(1)
        }.padding(.leading, 14).padding(.trailing, 4).frame(minHeight: 54).contentShape(Rectangle())
    }
    @ViewBuilder private func cancel(_ s: Stop) -> some View {
        if let b = s.block { Button("Cancelled today", systemImage: "xmark.circle") { let d = model.today, z = model.schoolZone; model.change("Cancelled: \(s.title)") { SchoolDays.cancel([b], on: d, in: &$0, zone: z) } } }
    }
    private var nextSchool: String? {
        guard let n = model.day.next, !model.day.nextIsToday else { return nil }
        return "Next: \(n.title), \(n.date == model.today.adding(days: 1) ? "tomorrow" : model.clock.text(n.date, model.today.days(until: n.date) < 7 ? .dateTime.weekday(.wide) : .dateTime.weekday(.abbreviated).month(.abbreviated).day())) at \(model.clock.time(n.start))"
    }
    private func line(_ title: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); if let text { Text(text).font(.subheadline).foregroundStyle(look.quiet) } }.padding(14).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func row(_ s: Stop, past: Bool, next: Bool) -> some View {
        let minutes = Int(ceil(s.start.timeIntervalSince(model.now) / 60)), now = s.start <= model.now && !past
        let big = type.isAccessibilitySize, soon = now ? "Now" : next && minutes <= 90 ? "in \(minutes) min" : nil
        return Button { go(s) } label: {
            HStack(spacing: 10) {
                if !big { Text(model.clock.time(s.start)).font(.footnote).monospacedDigit().foregroundStyle(look.quiet).lineLimit(1).minimumScaleFactor(0.7).frame(width: 66, alignment: .trailing) }
                ZStack { Rectangle().fill(look.line).frame(width: 2); Circle().fill(s.quiet || past ? look.panel : look.course(s.color)).overlay { Circle().strokeBorder(s.quiet ? look.line : look.course(s.color), lineWidth: 2) }.frame(width: 11, height: 11) }.frame(width: 14)
                VStack(alignment: .leading, spacing: 1) {
                    if big { Text([model.clock.time(s.start), soon].compactMap { $0 }.joined(separator: ", ")).font(.footnote).monospacedDigit().foregroundStyle(look.quiet) }
                    Text(s.title).font(s.quiet ? .subheadline : .body).foregroundStyle(s.quiet || past ? look.quiet : look.ink).lineLimit(big ? 3 : 2)
                    if !s.place.isEmpty, !past { Text(s.place).font(.footnote).foregroundStyle(look.quiet) }
                }
                Spacer(minLength: 4)
                if !big, let soon { Text(soon).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(now ? look.quiet : look.ink) }
            }
            .padding(.trailing, 14).padding(.leading, 6).frame(minHeight: s.quiet ? 34 : 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
        .contextMenu { if !past { cancel(s) } }
    }
}

/// The class you are in, or the next one, on its picture, with the one large number that matters.
private struct StopCard: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    var title: String, place: String, color: String, course: Course?, start: Date, end: Date, tall: Bool, open: () -> Void
    var body: some View {
        let now = start <= model.now, left = max(1, Int(ceil((now ? end : start).timeIntervalSince(model.now) / 60))), part = min(1, max(0, model.now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start)))), counts = now || left <= 90
        Button(action: open) {
            let words = VStack(alignment: .leading, spacing: 1) {
                Text(now ? "Now · until \(model.clock.time(end))" : "Next · \(model.clock.time(start))").font(.footnote.weight(.medium))
                Text(title).font(look.title(.title3)).fontDesign(nil).lineLimit(type.isAccessibilitySize ? 3 : 1)
                if !place.isEmpty { Text(place).font(.footnote).opacity(0.92).lineLimit(type.isAccessibilitySize ? 3 : 1) }
            }
            let number = HStack(alignment: .firstTextBaseline, spacing: 4) { Text("\(left)").font(look.title(.largeTitle, weight: 300)).fontDesign(nil).monospacedDigit().contentTransition(.numericText(countsDown: true)); Text(now ? "min left" : "min to go").font(.footnote) }
            Group { if type.isAccessibilitySize { VStack(alignment: .leading) { words; if counts { number } }.frame(maxWidth: .infinity, alignment: .leading) } else { HStack(alignment: .bottom) { words; Spacer(minLength: 8); if counts { number.fixedSize() } } } }
                .foregroundStyle(.white).padding(.horizontal, 14).padding(.top, 14).padding(.bottom, now ? 13 : 11).frame(minHeight: tall ? 112 : 98, alignment: .bottom)
                .background {
                    ZStack { if let course { CourseArt(course: course, mayMove: true) } else if let a = ArtLibrary.find(ArtItem.id(Worlds.pictures(Worlds.familyOf(look.spec)).first ?? "")) { ArtPicture(a) } else { Color(hex: color) }; LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .black.opacity(0.5), location: 0.35), .init(color: .black.opacity(0.66), location: 1)], startPoint: .top, endPoint: .bottom) }.clipped()
                }
                .overlay(alignment: .bottom) { if now { GeometryReader { g in Rectangle().fill(.white.opacity(0.3)); Rectangle().fill(.white).frame(width: g.size.width * part) }.frame(height: 3) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityIdentifier(now ? "now" : "next-class")
        .accessibilityLabel([now ? "Now: \(title)" : "Next: \(title)", place, now ? "\(left) minutes left" : counts ? "in \(left) minutes" : "at \(model.clock.time(start))"].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}
