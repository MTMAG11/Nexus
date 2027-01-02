import SwiftUI
import NexusCore
import NexusArt

struct TodayScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    /// The page's own width, which Studio beside it takes from: the kind of device says nothing about that.
    @State private var width: CGFloat = 0
    @State private var adding = false

    var body: some View {
        let sections = WorkList.groups(model.work, now: model.now, calendar: model.calendar), groups = Dictionary(uniqueKeysWithValues: sections.map { ($0.kind, $0.items) })
        let soon = (groups[.week] ?? []) + (groups[.later] ?? [])
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(subtitle()).font(.subheadline.weight(.medium)).foregroundStyle(look.accent)
                            .accessibilityLabel(subtitle()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("today-facts")
                        Text(DayVoice.headline(DayVoice.Facts(model.work, today: model.today))).font(look.title(.largeTitle)).fontDesign(nil).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("headline")
                        ConnectionLine()
                    }.padding(.horizontal, 4)
                    ZoneQuestion()
                    if !model.asksForZone { BreakQuestion() }
                    if width >= 720 {
                        // A tablet has room for both: where the day is and the courses at the left, what there is to do at the right.
                        HStack(alignment: .top, spacing: 28) {
                            VStack(alignment: .leading, spacing: 24) { day; if shows(.courses) { CourseWall() } }.frame(maxWidth: .infinity)
                            VStack(alignment: .leading, spacing: 24) { WeekProgress(); lists(sections, groups, soon) }.frame(width: 340)
                        }
                    } else { day; if shows(.courses) { CourseRail() }; lists(sections, groups, soon); WeekProgress() }
                }
                .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, model.studio == nil ? 12 : 380).frame(maxWidth: 1180).frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .refreshable { await Task { await model.readSchoology() }.value }      // its own: leaving the page does not stop it
            .screen(look).workDestinations()
            .navigationTitle(model.clock.text(model.today, .dateTime.weekday(.wide))).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The page names the day itself, larger; the bar keeps the name for the way back.
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                ToolbarItem(placement: .topBarLeading) { Button { model.openStudio() } label: { Label("Customize", systemImage: "paintbrush.pointed") }.accessibilityIdentifier("customize") }
                ToolbarItemGroup(placement: .topBarTrailing) { InboxButton(); Button { model.openSettings() } label: { Image(systemName: "person.crop.circle") }.accessibilityLabel("Account and settings").accessibilityIdentifier("settings") } }
            .safeAreaInset(edge: .bottom) { if model.studio == nil { AddBar { adding = true } } }
        }
        .sheet(isPresented: Bindable(model).showsSettings) { SettingsScreen().asksAboutDevices(model, isActive: true).onAppear { model.settingsAreUp = true }.onDisappear { model.settingsAreUp = false }.presentationSizing(.page) }      // an iPad has room for the galleries; a phone looks the same
        .sheet(isPresented: $adding) { AddTaskSheet() }
    }
    @ViewBuilder private func lists(_ sections: [WorkSection], _ groups: [WorkSection.Kind: [WorkEntry]], _ soon: [WorkEntry]) -> some View {
        if let v = groups[.starred] { WorkPanel(title: "Prioritized", entries: v) }
        if let v = groups[.overdue] { WorkPanel(title: sections.first { $0.kind == .overdue }?.title ?? "", entries: v, color: look.danger) }
        if let v = groups[.today] { WorkPanel(title: "Due today", entries: v) }
        if let v = groups[.tomorrow] { WorkPanel(title: "Tomorrow", entries: v, saysDay: false) }
        if model.work.isEmpty {
            Panel { EmptyNote(symbol: "tray", title: "Nothing here yet", text: "Add a task below, or sign in to Schoology in Settings to see your schoolwork.", action: ("Open Settings", { model.openSettings() })) }
        } else if groups[.starred] == nil, groups[.overdue] == nil, groups[.today] == nil, groups[.tomorrow] == nil {
            Panel { EmptyNote(symbol: "checkmark", title: soon.isEmpty ? "No open work" : "Nothing due today or tomorrow", text: "") }
        }
        if !soon.isEmpty, shows(.comingUp) { WorkPanel(title: "Coming up", entries: Array(soon.prefix(3))) }
        let new = model.newGrades; if !new.isEmpty { NewGrades(all: new) }
    }
    private func subtitle() -> String {
        [model.clock.text(model.today, .dateTime.weekday(.wide)) + ", " + model.clock.text(model.today, .dateTime.month(.wide).day()), model.day.day.label, model.travelling && !model.showsLocalTime ? "school time" : nil].compactMap { $0 }.joined(separator: " · ")
    }
    private func shows(_ p: DashboardSection) -> Bool { !DashboardLayout.hidden(model.homePreferences).contains(p) }
    @ViewBuilder private var day: some View { if shows(.classes) { DayLineView() } }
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
                    LazyHStack(alignment: .top, spacing: 12) { ForEach(model.courses) { c in CourseDoor(course: c, height: 112).frame(width: 236) } }.scrollTargetLayout()
                }
                .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, 16, for: .scrollContent).padding(.horizontal, -16).scrollClipDisabled()
            }
        }
    }
}
private struct CourseWall: View {
    @Environment(MobileModel.self) private var model
    var body: some View { if !model.courses.isEmpty { LazyVGrid(columns: [GridItem(.adaptive(minimum: 186, maximum: 420), spacing: 18)], spacing: 18) { ForEach(model.courses) { CourseDoor(course: $0, height: 124) } } } }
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

/// The week's work as rings. Held, it can be put away; Settings brings it back.
private struct WeekProgress: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let p = WorkProgress.week(model.data, today: model.today, now: model.now, calendar: model.calendar, firstWeekday: Calendar.current.firstWeekday)
        if p.total > 0, !DashboardLayout.hidden(model.homePreferences).contains(.progress) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "This week").padding(.horizontal, 4)
                Panel {
                    let l = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 20))
                    l {
                        ProgressRings(p, size: 132) { color($0) }
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(p.rings.prefix(8)) { r in
                                Button { if let c = r.course { model.courseToOpen = c; model.tab = .courses } else { model.tab = .tasks } } label: {
                                    HStack(spacing: 8) { Circle().fill(color(r)).frame(width: 8, height: 8); Text(r.name).lineLimit(1); Spacer(minLength: 4); Text("\(r.done)/\(r.total)").monospacedDigit().foregroundStyle(look.quiet) }.font(.subheadline).frame(minHeight: 30).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityLabel("\(r.name), \(r.done) of \(r.total) done")
                            }
                        }
                    }
                }
                .contextMenu { Button("Hide from Today", systemImage: "eye.slash") { model.hide(.progress) } }
            }
            .accessibilityIdentifier("week-progress")
        }
    }
    private func color(_ r: WorkProgress.Ring) -> Color { r.course == nil ? look.accent : look.course(r.colorHex) }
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

/// One line within the thumb's reach that opens the keyboard.
struct AddBar: View {
    @Environment(\.look) private var look
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Image(systemName: "plus").foregroundStyle(look.accent); Text("Add a task").foregroundStyle(look.quiet); Spacer() }
                .padding(.horizontal, 16).frame(minHeight: 48).background(look.raised, in: Capsule()).overlay { Capsule().strokeBorder(look.line) }.contentShape(Capsule())
        }
        .buttonStyle(.plain).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8).accessibilityIdentifier("add-task")
        // Rows fade out under it instead of showing between it and the tab bar.
        .background { LinearGradient(stops: [.init(color: look.ground.opacity(0), location: 0), .init(color: look.ground, location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
    }
}

/// The Day Line, standing up: today from top to bottom in course colours, opened at now.
struct DayLineView: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @State private var showsEarlier = false
    private struct Stop: Identifiable { var id: String; var start: Date; var end: Date; var title: String; var place: String; var color: String; var course: UUID?; var quiet: Bool; var isEvent = false; var block: UUID? = nil }

    private var stops: [Stop] {
        // What to have ready when walking in: work of that class still open and due today.
        let due = Dictionary(grouping: model.work.filter { $0.day == model.today && !$0.isDone && !$0.isSettled && $0.courseID != nil }) { $0.courseID }.mapValues(\.count)
        let blocks = model.day.day.blocks.filter { $0.block.kind != .passing }.map { b in
            Stop(id: b.id, start: b.start, end: b.end, title: model.course(b.schoolClass?.courseID)?.nickname ?? b.title, place: [b.room, b.schoolClass?.courseID.flatMap { due[$0] }.map { "\($0) due today" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), color: b.colorHex, course: b.schoolClass?.courseID, quiet: !b.isClass, block: b.block.id) }
        let from = model.today.instant(minute: 0, in: model.schoolZone), to = model.today.adding(days: 1).instant(minute: 0, in: model.schoolZone)
        let own = Agenda.items(model.data, external: model.otherEvents(from: from, to: to, zone: model.schoolZone), from: from, to: to, calendar: model.calendar).filter { i in if case .classBlock = i.kind { return false }; return !i.allDay && !i.isDeadline }
            .map { Stop(id: $0.id, start: $0.start, end: $0.end, title: $0.title, place: $0.subtitle, color: $0.colorHex, course: nil, quiet: false, isEvent: true) }
        return (blocks + own).sorted { ($0.start, $0.title) < ($1.start, $1.title) }
    }
    private var allDay: [AgendaItem] {
        let from = model.today.instant(minute: 0, in: model.schoolZone)
        let to = model.today.adding(days: 1).instant(minute: 0, in: model.schoolZone)
        return Agenda.items(model.data, external: model.otherEvents(from: from, to: to, zone: model.schoolZone), from: from, to: from.addingTimeInterval(3600), calendar: model.calendar).filter { $0.allDay && !$0.isDeadline }
    }
    var body: some View {
        let all = stops, earlier = all.filter { $0.end <= model.now }, ahead = all.filter { $0.end > model.now }, firstNext = ahead.first { $0.start > model.now }
        let shown = showsEarlier ? all : ahead, leads = allDay.isEmpty && model.day.day.state != .closed && shown.first.map { $0.start <= model.now && $0.end > model.now && !$0.quiet } == true
        // A weekend has no classes to show, and the question of a Sunday evening is when Monday begins.
        if !all.isEmpty || model.day.day.state != .none || !allDay.isEmpty || nextSchool != nil {
            VStack(alignment: .leading, spacing: 0) {
            // Above the card, so that the class you are in opens it, picture first.
            if !earlier.isEmpty {
                Button { withAnimation(.snappy(duration: 0.24)) { showsEarlier.toggle() } } label: {
                    HStack(spacing: 6) { Image(systemName: "chevron.down").rotationEffect(.degrees(showsEarlier ? 180 : 0)).font(.caption2.weight(.semibold)); Text(showsEarlier ? "Hide earlier" : "\(earlier.count) earlier") ; Spacer() }
                        .font(.footnote).foregroundStyle(look.quiet).padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("earlier")
            }
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(allDay) { i in HStack(spacing: 8) { Circle().fill(Color(hex: i.colorHex)).frame(width: 8, height: 8); Text(i.title); Spacer(); Text("All day").foregroundStyle(look.quiet) }.font(.subheadline).padding(.horizontal, 14).padding(.top, 12).accessibilityElement(children: .combine) }
                    if model.day.day.state == .closed { line("No school today", model.day.day.exceptionName ?? nextSchool) }
                    else if ahead.isEmpty, !all.isEmpty { line("Nothing more today", nextSchool) }
                    else if all.isEmpty, let nextSchool { line("No classes today", nextSchool) }
                    ForEach(shown) { s in
                        if s.start <= model.now, s.end > model.now, !s.quiet { NowStop(title: s.title, place: s.place, color: s.color, course: model.course(s.course), start: s.start, end: s.end).contextMenu { cancel(s) } }
                        else { row(s, past: s.end <= model.now, next: s.id == firstNext?.id) }
                    }
                }
                .padding(.top, leads ? 0 : 6).padding(.bottom, 6)
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("day-line")
            }
            .fixedSize(horizontal: false, vertical: true)      // the line through the rows would take all the height of the column beside it
        }
    }
    @ViewBuilder private func cancel(_ s: Stop) -> some View {
        if let b = s.block { Button("Cancelled today", systemImage: "xmark.circle") { let d = model.today, z = model.schoolZone; model.change("Cancelled: \(s.title)") { SchoolDays.cancel([b], on: d, in: &$0, zone: z) } } }
    }
    private var nextSchool: String? {
        guard let n = model.day.next, !model.day.nextIsToday else { return nil }
        return "Next: \(n.title), \(n.date == model.today.adding(days: 1) ? "tomorrow" : model.clock.text(n.date, model.today.days(until: n.date) < 7 ? .dateTime.weekday(.wide) : .dateTime.weekday(.abbreviated).month(.abbreviated).day())) at \(model.clock.time(n.start))"
    }
    private func line(_ title: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); if let text { Text(text).font(.subheadline).foregroundStyle(look.quiet) } }.padding(14).accessibilityElement(children: .combine)
    }
    private func row(_ s: Stop, past: Bool, next: Bool) -> some View {
        let minutes = Int(ceil(s.start.timeIntervalSince(model.now) / 60)), now = s.start <= model.now && !past
        let big = type.isAccessibilitySize, soon = now ? "Now" : next && minutes <= 90 ? "in \(minutes) min" : nil
        return Button { if let c = s.course { model.tab = .courses; model.courseToOpen = c } else if s.isEvent { model.tab = .calendar } } label: {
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

/// The class you are in: its picture, and the one large number that matters.
private struct NowStop: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    var title: String, place: String, color: String, course: Course?, start: Date, end: Date
    var body: some View {
        let left = max(1, Int(ceil(end.timeIntervalSince(model.now) / 60))), part = min(1, max(0, model.now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start))))
        Button { if let course { model.tab = .courses; model.courseToOpen = course.id } } label: {
            VStack(spacing: 0) {
                if let course { CourseArt(course: course, mayMove: true).frame(height: 112).clipped() }
                let words = VStack(alignment: .leading, spacing: 2) { Text(title).font(look.title(.title3)).fontDesign(nil); Text([place, "until " + model.clock.time(end)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(look.quiet) }
                let number = HStack(alignment: .firstTextBaseline, spacing: 4) { Text("\(left)").font(look.title(.largeTitle, weight: 300)).fontDesign(nil).monospacedDigit().contentTransition(.numericText(countsDown: true)); Text("min left").font(.footnote).foregroundStyle(look.quiet) }
                Group { if type.isAccessibilitySize { VStack(alignment: .leading) { words; number }.frame(maxWidth: .infinity, alignment: .leading) } else { HStack { words; Spacer(minLength: 8); number.fixedSize() } } }.padding(.horizontal, 14).padding(.vertical, 8)
                GeometryReader { g in Rectangle().fill(look.line); Rectangle().fill(look.course(color)).frame(width: g.size.width * part) }.frame(height: 3)
            }
            .background(look.course(color).opacity(0.10)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.bottom, 4)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel("Now: \(title), \(place), \(left) minutes left").accessibilityIdentifier("now")
    }
}
