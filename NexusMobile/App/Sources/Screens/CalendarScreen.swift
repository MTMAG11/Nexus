import SwiftUI
import NexusCore

struct CalendarScreen: View {
    @Environment(\.openURL) private var openURL
    enum Mode: String, CaseIterable { case day = "Day", month = "Month", list = "List" }
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var day: LocalDate?
    @State private var mode = Mode(rawValue: UserDefaults.standard.string(forKey: "calendarMode") ?? "") ?? .day
    @State private var draft: EventDraft?
    @State private var off: SchoolDayDraft?
    @State private var asking: Question?
    @State private var apple: AppleEventPage.Shown?
    @State private var choosing = false
    @State private var afterSheet: (() -> Void)?
    @State private var path = NavigationPath()
    @Environment(\.verticalSizeClass) private var tall
    struct Question { var title: String; var run: (RepeatScope) -> Void }

    private var weekStart: Int { Calendar.current.firstWeekday == 2 ? 2 : 1 }
    private var shown: LocalDate { day ?? model.clock.today }
    private var picked: Binding<LocalDate> { Binding { shown } set: { day = $0 } }

    private func items(_ days: [LocalDate]) -> [AgendaItem] {
        let z = model.clock.zone; var cal = Calendar.current; cal.timeZone = z
        // A color means a course. A task that belongs to none is gray, not the shared code's blue, which would read as someone's class.
        let from = days[0].instant(minute: 0, in: z), to = days[days.count - 1].adding(days: 1).instant(minute: 0, in: z)
        return Agenda.items(model.data, external: model.otherEvents(from: from, to: to, zone: z), from: from, to: to, calendar: cal).map { i in
            var i = i; if i.colorHex == AgendaItem.plain || i.colorHex == "#5B5BD6" { i.colorHex = "#8B8D98" }; return i
        }
    }
    private func isClass(_ i: AgendaItem) -> Bool { if case .classBlock = i.kind { return true }; return false }

    var body: some View {
        GeometryReader { geo in
            // One day in the hand; the week when there is room for its columns.
            let wide = geo.size.width >= 600
            NavigationStack(path: $path) {
                Group {
                    switch mode {
                    case .day: dayView(wide: wide)
                    case .month: MonthView(day: picked, weekStart: weekStart, items: items, open: open) { draft = EventDraft(on: shown, clock: model.clock) }
                    case .list: listView
                    }
                }
                .screen(look).workDestinations()
                .navigationTitle(model.clock.text(shown, mode == .month ? .dateTime.month(.wide).year() : .dateTime.month(.wide).day())).navigationBarTitleDisplayMode(.inline)
                .toolbar { if model.hasSide, mode != .month { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } } }.toolbar { bar }
                .safeAreaInset(edge: .top, spacing: 0) {
                    let modes = Picker("View", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0 == .day && wide ? "Week" : $0.rawValue).tag($0) } }.pickerStyle(.segmented).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    // A tablet has room for the page's own name beside its choices.
                    if model.hasSide { HStack(alignment: .bottom, spacing: 20) { PageHead(name: model.clock.text(shown, mode == .month ? .dateTime.month(.wide).year() : .dateTime.month(.wide).day()), fact: model.clock.text(shown, .dateTime.weekday(.wide))); modes.frame(maxWidth: 320) }.padding(.horizontal, 20).padding(.bottom, 10).background(look.ground) }
                    else { modes.padding(.horizontal, 16).padding(.vertical, 6).background(look.ground) }
                }
                .onChange(of: model.showDay, initial: true) { if let d = model.showDay { day = d; mode = .day; path = NavigationPath(); model.showDay = nil } }
                .onChange(of: mode) { UserDefaults.standard.set(mode.rawValue, forKey: "calendarMode") }
            }
        }
        .sheet(item: $off) { SchoolDayEditor(draft: $0) }
        .sheet(item: $apple) { a in AppleEventPage(event: a.event) { apple = nil }.ignoresSafeArea() }
        .sheet(isPresented: $choosing) { NavigationStack { AppleCalendarScreen().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosing = false } } } } }
        .sheet(item: $draft, onDismiss: { let next = afterSheet; afterSheet = nil; next?() }) { d in
            EventEditor(draft: d) { e in afterSheet = { save(e, was: d) } } delete: { e in afterSheet = { delete(e) } }
        }
        .confirmationDialog(asking?.title ?? "", isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, titleVisibility: .visible) {
            ForEach(RepeatScope.allCases, id: \.self) { s in Button(s.label) { asking?.run(s); asking = nil } }
        }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            if shown != model.clock.today { Button("Today") { withAnimation { day = nil } } }
            if model.travelling {
                Menu { Picker("Clock", selection: Bindable(model).showsLocalTime) { Text("School time").tag(false); Text("Local time").tag(true) } } label: { Label(model.showsLocalTime ? "Local time" : "School time", systemImage: "globe").labelStyle(.titleAndIcon).font(.footnote) }.accessibilityIdentifier("clock")
            }
        }
        if mode == .month {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 0) {
                    Button { month(-1) } label: { Image(systemName: "chevron.left").font(.footnote.weight(.semibold)).frame(width: 40, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Previous month").accessibilityIdentifier("month-back")
                    Text(model.clock.text(shown, .dateTime.month(.wide).year())).font(.headline).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    Button { month(1) } label: { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).frame(width: 40, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Next month").accessibilityIdentifier("month-on")
                }
                .buttonStyle(.plain).foregroundStyle(look.accent).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu { Button("New event", systemImage: "calendar.badge.plus") { draft = EventDraft(on: shown, clock: model.clock) }; Button("Break or day off", systemImage: "moon.zzz") { off = SchoolDayDraft(on: shown) }; Button("Apple Calendar", systemImage: "calendar") { choosing = true } } label: { Image(systemName: "plus.circle.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(look.onAccent, look.accent) } primaryAction: { draft = EventDraft(on: shown, clock: model.clock) }
                .accessibilityLabel("New event").accessibilityIdentifier("new-event")
        }
    }

    private func month(_ by: Int) { withAnimation(.snappy(duration: 0.18)) { day = LocalDate(year: shown.year, month: shown.month, day: 1).adding(months: by) } }

    // MARK: Day

    private func dayView(wide: Bool) -> some View {
        let days = wide ? CalendarDays.week(shown, weekStart: weekStart) : [shown], all = items(days), top = all.filter { $0.allDay || $0.isDeadline }
        let week = CalendarDays.week(shown, weekStart: weekStart), marks = model.clock.byDay(items(week).filter { !isClass($0) }, within: week)
        // With room for it, each day of the week carries its own deadlines above its own hours, so the dots have nothing to add.
        let columns = wide && tall != .compact
        return VStack(spacing: 0) {
            WeekStrip(day: picked, clock: model.clock, weekStart: weekStart) { d in columns ? [] : (marks[d] ?? []).map(\.colorHex) }.padding(.leading, wide ? HoursView.gutter : 8).padding(.trailing, wide ? 0 : 8)
            if !wide, let name = SchoolDays.closed([shown], in: model.data, zone: model.schoolZone)[shown], !top.contains(where: { $0.title == name }) { Label("No school · " + name, systemImage: "moon.zzz").font(.footnote.weight(.medium)).foregroundStyle(look.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 7).accessibilityIdentifier("closed-day") }
            if columns { AboveWeek(days: days, items: model.clock.byDay(top, within: days), off: SchoolDays.closed(days, in: model.data, zone: model.schoolZone), open: open) } else if !top.isEmpty { AboveHours(items: top, open: open, saysDay: wide) }
            Rectangle().fill(look.line).frame(height: 0.5)
            HoursView(days: days, items: all, clock: model.clock, movable: movable, walls: walls, open: open, place: place) { a, b in draft = EventDraft(start: a, end: b) }.id(days).background(look.panel)
        }
    }

    // MARK: List

    private var listView: some View {
        let days = (0..<42).map { shown.adding(days: $0) }, all = items(days).filter { !isClass($0) }
        let by = model.clock.byDay(all, within: days), filled = days.filter { by[$0] != nil }
        return List {
            ForEach(filled, id: \.self) { d in
                Section {
                    ForEach(by[d] ?? []) { AgendaRow(item: $0, open: open) }
                } header: { SectionTitle(text: d == model.clock.today ? "Today" : model.clock.text(d, .dateTime.weekday(.wide).month().day())) }
                    .textCase(nil).listRowBackground(look.panel).listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14)).listRowSeparatorTint(look.line)
            }
        }
        .listStyle(.insetGrouped)
        .overlay { if filled.isEmpty { EmptyNote(symbol: "calendar", title: "Nothing in the next six weeks", text: "Deadlines and your own events appear here.", action: ("New event", { draft = EventDraft(on: shown, clock: model.clock) })) } }
    }

    // MARK: What a touch means

    private func movable(_ i: AgendaItem) -> Bool { if case .event(let id) = i.kind { return model.data.events.first { $0.id == id }.map(EventSeries.isMovable) ?? false }; return false }
    private func walls(_ i: AgendaItem) -> (start: WallTime, end: WallTime) { (WallTime(i.start, zone: model.clock.zone), WallTime(i.end, zone: model.clock.zone)) }
    /// Events are written on the school's clock, whichever one is showing.
    private func written(_ t: WallTime) -> WallTime { model.clock.zone == model.schoolZone ? t : WallTime(t.instant(in: model.clock.zone), zone: model.schoolZone) }
    private func open(_ i: AgendaItem) {
        switch i.kind {
        case .assignment(let id): path.append(WorkEntry.Ref.assignment(id))
        case .task(let id): path.append(WorkEntry.Ref.task(id))
        case .classBlock: if let c = i.courseID { model.tab = .courses; model.courseToOpen = c }
        case .event(let id):
            guard let e = model.data.events.first(where: { $0.id == id }) else { return }
            let w = i.occurrence.flatMap { o in e.wall.map { (start: o, end: o.adding(minutes: $0.end.total - $0.start.total)) } } ?? walls(i)
            // The editor shows the clock on screen; an all-day event has only dates.
            let shown = e.allDay || model.clock.zone == model.schoolZone ? w : walls(i)
            draft = EventDraft(event: id, occurrence: i.occurrence, title: e.title, place: e.location, notes: e.notes, category: e.category, allDay: e.allDay, start: shown.start, end: shown.end, rule: e.recurrence, until: e.wall?.until, readOnly: !EventSeries.isMovable(e))
        case .appleEvent(let id): if let u = model.google.page(id, near: i.start) { openURL(u) } else if let e = model.apple.event(id, start: i.start) { apple = .init(event: e) }
        default: break
        }
    }
    private func place(_ i: AgendaItem, _ start: WallTime, _ end: WallTime) {
        guard case .event(let id) = i.kind else { return }
        let a = written(start), b = written(end)
        scoped(id, title: "Move “\(i.title)”") { s in model.change("Moved to \(model.clock.time(start.instant(in: model.clock.zone)))") { d in EventSeries.change(id, occurrence: i.occurrence, scope: s, in: &d) { $0.wall?.start = a; $0.wall?.end = b } } }
    }
    private func delete(_ e: EventDraft) {
        guard let id = e.event else { return }
        scoped(id, title: "Delete “\(e.title)”") { s in model.change("Deleted \(e.title)") { EventSeries.delete(id, occurrence: e.occurrence, scope: s, in: &$0) } }
    }
    private func scoped(_ id: UUID, title: String, _ run: @escaping (RepeatScope) -> Void) {
        if model.data.events.first(where: { $0.id == id })?.recurrence == nil { run(.all) } else { asking = Question(title: title, run: run) }
    }
    /// `was`: the event as the editor opened it. What was not changed there is not written, so what arrived meanwhile stays.
    private func save(_ e: EventDraft, was: EventDraft) {
        let a = e.allDay ? WallTime(e.start.day) : written(e.start), b = e.allDay ? WallTime(max(e.start.day, e.end.day)) : written(max(e.start, e.end))
        func fill(_ x: inout EventItem) {
            let new = e.event == nil
            if new || e.title != was.title { x.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            if new || e.place != was.place { x.location = e.place }
            if new || e.notes != was.notes { x.notes = e.notes }
            if new || e.category != was.category { x.category = e.category }
            if new || e.allDay != was.allDay { x.allDay = e.allDay }
            if new || e.rule != was.rule { x.recurrence = e.rule }
            if x.wall == nil { x.wall = EventWall(start: a, end: b) } else if e.start != was.start || e.end != was.end || e.allDay != was.allDay { x.wall?.start = a; x.wall?.end = b }
            if new || e.rule != was.rule || e.until != was.until { x.wall?.until = e.rule == nil ? nil : e.until }
        }
        if let id = e.event { scoped(id, title: "Change “\(e.title)”") { s in model.change("Saved") { d in EventSeries.change(id, occurrence: e.occurrence, scope: s, in: &d, edit: fill) } } }
        else { model.change("Added \(e.title)") { d in var x = EventItem(title: e.title, start: self.model.now, end: self.model.now); fill(&x); d.events.append(x) } }
    }
}

struct EventDraft: Identifiable {
    let id = UUID()
    var event: UUID?, occurrence: WallTime?, title = "", place = "", notes = "", category = EventCategory.personal, allDay = false, start: WallTime, end: WallTime, rule: RecurrenceRule?, until: LocalDate?, readOnly = false
    init(event: UUID? = nil, occurrence: WallTime? = nil, title: String = "", place: String = "", notes: String = "", category: EventCategory = .personal, allDay: Bool = false, start: WallTime, end: WallTime, rule: RecurrenceRule? = nil, until: LocalDate? = nil, readOnly: Bool = false) {
        self.event = event; self.occurrence = occurrence; self.title = title; self.place = place; self.notes = notes; self.category = category; self.allDay = allDay; self.start = start; self.end = end; self.rule = rule; self.until = until; self.readOnly = readOnly
    }
    /// The next whole hour today; the end of school on another day.
    init(on day: LocalDate, clock: CalendarClock) {
        let hour = day == clock.today ? min(22, WallTime(clock.now, zone: clock.zone).minute / 60 + 1) : 15
        self.init(start: WallTime(day, minute: hour * 60), end: WallTime(day, minute: hour * 60 + 60))
    }
}

/// Days with something only at the top of the day: deadlines and all-day events.
private struct AboveHours: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var items: [AgendaItem], open: (AgendaItem) -> Void
    /// A whole week is on screen, so each says its day.
    var saysDay = false
    @Environment(\.verticalSizeClass) private var tall
    @State private var all = false
    var body: some View {
        // On its side the phone has room for the hours or for a list, not both.
        let few = tall == .compact ? 0 : 3
        VStack(spacing: 3) {
            ForEach(all ? items : Array(items.prefix(few))) { i in
                Button { open(i) } label: {
                    HStack(spacing: 8) {
                        Mark(item: i); Text(i.title).lineLimit(1).strikethrough(i.completed); Spacer(minLength: 6)
                        Text([saysDay ? model.clock.text(model.clock.days(i).lowerBound, .dateTime.weekday(.abbreviated)) : nil, i.allDay ? (i.isDeadline ? "due" : "all day") : model.clock.time(i.start)].compactMap { $0 }.joined(separator: " ").capitalizedFirst).foregroundStyle(look.quiet).lineLimit(1).fixedSize()
                    }
                    .font(.footnote).padding(.horizontal, 10).frame(minHeight: 32).background(Color(hex: i.colorHex).opacity(0.12), in: RoundedRectangle(cornerRadius: min(7, look.corner))).contentShape(Rectangle())
                }
                .buttonStyle(.plain).dynamicTypeSize(...DynamicTypeSize.accessibility2).accessibilityElement(children: .combine).accessibilityIdentifier("top-\(i.title)").carried(i)
            }
            if items.count > few { Button { withAnimation(.snappy) { all.toggle() } } label: { Text(all ? "Show less" : few == 0 ? "\(items.count) due or all day" : "\(items.count - few) more").font(.footnote.weight(.medium)).foregroundStyle(look.accent).frame(minWidth: 120, minHeight: 36).contentShape(Rectangle()) }.buttonStyle(.plain) }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
    }
}
/// The same for a week with room: what each day holds, over that day's hours.
private struct AboveWeek: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var days: [LocalDate], items: [LocalDate: [AgendaItem]], off: [LocalDate: String], open: (AgendaItem) -> Void
    @State private var all = false
    private let few = 4
    var body: some View {
        let hidden = days.map { max(0, (items[$0]?.count ?? 0) - few) }.max() ?? 0
        VStack(spacing: 2) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(days, id: \.self) { d in
                    let mine = items[d] ?? []
                    VStack(spacing: 2) {
                        if let name = off[d], !mine.contains(where: { $0.title == name }) { Text(name).font(.caption2.weight(.medium)).foregroundStyle(look.quiet).lineLimit(1).frame(maxWidth: .infinity, minHeight: 22, alignment: .leading).padding(.horizontal, 6) }
                        ForEach(all ? mine : Array(mine.prefix(few))) { chip($0) }
                    }
                    .frame(maxWidth: .infinity, alignment: .top).padding(.horizontal, 2)
                }
            }
            if hidden > 0 { Button { withAnimation(.snappy) { all.toggle() } } label: { Text(all ? "Show less" : "Show all").font(.footnote.weight(.medium)).foregroundStyle(look.accent).frame(minWidth: 120, minHeight: 32).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("week-all") }
        }
        .padding(.leading, HoursView.gutter).padding(.vertical, 4).dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
    private func chip(_ i: AgendaItem) -> some View {
        Button { open(i) } label: {
            HStack(spacing: 5) { Mark(item: i).scaleEffect(0.8); Text(i.title).lineLimit(1).strikethrough(i.completed).foregroundStyle(i.completed ? look.quiet : look.ink); Spacer(minLength: 0) }
                .font(.caption).padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: 28).background(Color(hex: i.colorHex).opacity(0.12), in: RoundedRectangle(cornerRadius: min(6, look.corner))).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityLabel(i.title + ", " + (i.allDay ? (i.isDeadline ? "due" : "all day") : model.clock.time(i.start))).accessibilityIdentifier("top-\(i.title)").carried(i)
    }
}
/// Hollow for a deadline, filled for something that takes time.
struct Mark: View {
    @Environment(\.look) private var look
    var item: AgendaItem
    var body: some View { Circle().fill(item.isDeadline ? .clear : look.course(item.colorHex)).overlay { Circle().strokeBorder(look.course(item.colorHex), lineWidth: 2) }.frame(width: 10, height: 10).accessibilityHidden(true) }
}
struct AgendaRow: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var item: AgendaItem, open: (AgendaItem) -> Void
    var body: some View {
        Button { open(item) } label: {
            HStack(spacing: 12) {
                Mark(item: item)
                VStack(alignment: .leading, spacing: 1) { Text(item.title).strikethrough(item.completed).foregroundStyle(item.completed ? look.quiet : look.ink); Text(item.subtitle).font(.footnote).foregroundStyle(look.quiet) }
                Spacer(minLength: 8)
                Text(item.allDay ? (item.isDeadline ? "" : "All day") : (item.isDeadline ? "Due " : "") + model.clock.time(item.start)).font(.footnote).monospacedDigit().foregroundStyle(look.quiet)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("agenda-\(item.title)").carried(item)
    }
}

/// A month, and the chosen day beneath it.
private struct MonthView: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Binding var day: LocalDate
    var weekStart: Int, items: ([LocalDate]) -> [AgendaItem], open: (AgendaItem) -> Void, add: () -> Void
    var body: some View {
        let days = CalendarDays.month(day, weekStart: weekStart), all = items(days).filter { if case .classBlock = $0.kind { return false }; return true }
        let by = model.clock.byDay(all, within: days), mine = by[day] ?? [], off = SchoolDays.closed(days, in: model.data, zone: model.schoolZone)
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 2) {
                    HStack(spacing: 0) { ForEach(days.prefix(7), id: \.self) { Text(model.clock.text($0, .dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(look.quiet).frame(maxWidth: .infinity) } }.accessibilityHidden(true)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) { ForEach(days, id: \.self) { cell($0, by[$0] ?? [], off: off[$0]) } }
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: day == model.clock.today ? "Today" : model.clock.text(day, .dateTime.weekday(.wide).month().day())).padding(.horizontal, 4)
                    if let name = off[day] { Label(name, systemImage: "moon.zzz").font(.subheadline).foregroundStyle(look.quiet).padding(.horizontal, 4).accessibilityIdentifier("closed-day") }
                    Panel(padding: 0) {
                        if mine.isEmpty { Button(action: add) { HStack { Text("Nothing this day").foregroundStyle(look.quiet); Spacer(); Text("Add an event") }.font(.subheadline).padding(.horizontal, 14).frame(minHeight: 48) } }
                        else { VStack(spacing: 0) { ForEach(mine) { i in AgendaRow(item: i, open: open).padding(.horizontal, 14).padding(.vertical, 3); if i.id != mine.last?.id { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 36) } } }.padding(.vertical, 3) }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .contentShape(Rectangle())   // the whole page turns the month, not only the grid
            // Before the rows: a swipe across one must not open it. Up and down still scrolls.
            .highPriorityGesture(DragGesture(minimumDistance: 30).onEnded { v in
                if abs(v.translation.width) > abs(v.translation.height) { withAnimation(.snappy(duration: 0.18)) { day = LocalDate(year: day.year, month: day.month, day: 1).adding(months: v.translation.width < 0 ? 1 : -1) } }
            })
        }
    }
    private func cell(_ d: LocalDate, _ on: [AgendaItem], off: String?) -> some View {
        let chosen = d == day, today = d == model.clock.today, inside = d.month == day.month
        return Button { withAnimation(.snappy(duration: 0.12)) { day = d } } label: {
            VStack(spacing: 3) {
                Text("\(d.day)").font(.callout.weight(chosen || today ? .bold : .regular)).monospacedDigit().foregroundStyle(chosen ? look.onAccent : today ? look.accent : inside ? look.ink : look.quiet.opacity(0.7))
                    .frame(width: 32, height: 32).background(chosen ? look.accent : .clear, in: Circle())
                HStack(spacing: 2) { ForEach(Array(on.prefix(3).enumerated()), id: \.offset) { Mark(item: $0.element).scaleEffect(0.6).frame(width: 6, height: 6) } }.frame(height: 7).opacity(inside ? 1 : 0.5)
            }
            .frame(maxWidth: .infinity, minHeight: 48).background { if off != nil { look.accent.opacity(inside ? 0.13 : 0.06) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(model.clock.text(d, .dateTime.weekday(.wide).month(.wide).day()) + (off.map { ", " + $0 } ?? "") + (on.isEmpty ? "" : ", \(on.count) \(on.count == 1 ? "item" : "items")")).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier("month-\(d)").takesTasks(on: d, round: 8)
    }
}

struct EventEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State var draft: EventDraft
    var save: (EventDraft) -> Void, delete: (EventDraft) -> Void
    @FocusState private var naming: Bool

    /// The pickers show the written time itself, so no zone can move it.
    private func bind(_ k: WritableKeyPath<EventDraft, WallTime>) -> Binding<Date> {
        Binding { draft[keyPath: k].instant(in: .gmt) } set: { new in
            let t = WallTime(new, zone: .gmt), length = draft.end.total - draft.start.total
            draft[keyPath: k] = t
            if k == \.start { draft.end = t.adding(minutes: max(0, length)) } else if draft.end < draft.start { draft.start = t }
        }
    }
    private var repeats: Binding<RecurrenceRule.Frequency?> {
        Binding { draft.rule?.frequency } set: { f in draft.rule = f.map { var r = draft.rule ?? RecurrenceRule(frequency: $0); if r.frequency != $0 { r = RecurrenceRule(frequency: $0) }; return r }; if f == nil { draft.until = nil } }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title).focused($naming).accessibilityIdentifier("event-title")
                    TextField("Place", text: $draft.place)
                }
                Section {
                    Toggle("All day", isOn: $draft.allDay)
                    DatePicker("Starts", selection: bind(\.start), displayedComponents: draft.allDay ? .date : [.date, .hourAndMinute])
                    DatePicker("Ends", selection: bind(\.end), displayedComponents: draft.allDay ? .date : [.date, .hourAndMinute])
                } footer: { if model.travelling, !draft.allDay { Text(model.showsLocalTime ? "In your local time." : "In the school’s time.") } }
                Section {
                    Picker("Repeats", selection: repeats) { Text("Never").tag(RecurrenceRule.Frequency?.none); ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { Text($0 == .weekdays ? "Monday to Friday" : $0.rawValue.capitalized).tag(RecurrenceRule.Frequency?.some($0)) } }
                    if draft.rule != nil {
                        Toggle("Ends", isOn: Binding { draft.until != nil } set: { draft.until = $0 ? draft.start.day.adding(days: 90) : nil })
                        if let u = draft.until { DatePicker("Last day", selection: Binding { u.instant(minute: 720, in: .gmt) } set: { draft.until = LocalDate($0, zone: .gmt) }, displayedComponents: .date) }
                    }
                    Picker("Kind", selection: $draft.category) { ForEach(EventCategory.allCases, id: \.self) { Text($0.label).tag($0) } }
                }
                Section { TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(2...6) }
                if draft.event != nil, !draft.readOnly { Section { Button("Delete event", role: .destructive) { let d = draft; delete(d); dismiss() }.accessibilityIdentifier("delete-event") } }
            }
            .disabled(draft.readOnly).environment(\.timeZone, .gmt).formScreen(look)
            .navigationTitle(draft.event == nil ? "New event" : draft.readOnly ? "Event" : "Edit event").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(draft.readOnly ? "Close" : "Cancel") { dismiss() } }
                if !draft.readOnly { ToolbarItem(placement: .confirmationAction) { Button("Save") { save(draft); dismiss() }.disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("save-event") } }
            }
            .safeAreaInset(edge: .top) { if draft.readOnly { Text("This event comes from your school calendar and is changed there.").font(.footnote).foregroundStyle(look.quiet).padding(8) } }
        }
        .onAppear { if draft.event == nil { naming = true } }
    }
}

private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
