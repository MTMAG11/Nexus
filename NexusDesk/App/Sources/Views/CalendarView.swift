import SwiftUI
import NexusCore

struct CalendarView: View {
    @Environment(AppModel.self) private var model
    private var cal: Calendar { .current }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PageHeader(title: title, subtitle: model.zoneNote.map { _ in "Times are on your Mac's clock. Class times follow the school's clock, so they read differently here and in Schedule." } ?? "") {
                Picker("View", selection: $model.calendarMode) { ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                HStack(spacing: 2) {
                    Button { move(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut("[", modifiers: .command)
                    Button("Today") { model.calendarDate = Date() }.keyboardShortcut("t", modifiers: .command).fixedSize()
                    Button { move(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut("]", modifiers: .command)
                }
                DatePicker("Go to", selection: $model.calendarDate, displayedComponents: .date).labelsHidden().fixedSize()
                CategoryFilter()
                Button { model.showPlanning = true } label: { Label("Planning", systemImage: "chart.bar.xaxis").labelStyle(.iconOnly) }.help("Estimates, work sessions and workload. Optional.")
                Button { model.editor = .newEvent(model.calendarDate) } label: { Label("New Event", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
            }
            switch model.calendarMode {
            case .day: TimeGrid(days: [cal.startOfDay(for: model.calendarDate)])
            case .week: TimeGrid(days: weekDays)
            case .month: MonthGrid()
            case .agenda: AgendaList()
            }
        }
    }

    private var weekDays: [Date] {
        let start = cal.dateInterval(of: .weekOfYear, for: model.calendarDate)!.start
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: start)! }
    }

    private var title: String {
        switch model.calendarMode {
        case .day: return model.calendarDate.formatted(.dateTime.weekday(.wide).month(.wide).day())
        case .week:
            let days = weekDays
            return "\(days[0].formatted(.dateTime.month().day())) – \(days[6].formatted(.dateTime.month().day().year()))"
        case .month: return model.calendarDate.formatted(.dateTime.month(.wide).year())
        case .agenda:
            let end = cal.date(byAdding: .day, value: 20, to: model.calendarDate)!
            return "\(model.calendarDate.formatted(.dateTime.month().day())) – \(end.formatted(.dateTime.month().day().year()))"
        }
    }

    private func move(_ direction: Int) {
        let unit: Calendar.Component = model.calendarMode == .day || model.calendarMode == .agenda ? .day : model.calendarMode == .week ? .weekOfYear : .month
        let step = model.calendarMode == .agenda ? 21 : 1
        model.calendarDate = cal.date(byAdding: unit, value: direction * step, to: model.calendarDate)!
    }
}

private struct ItemChip: View {
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    var showTime = false

    var body: some View {
        let color = Color(hex: item.colorHex)
        HStack(spacing: 3) {
            if let icon = item.icon { Image(systemName: icon).deskFont(size: 9) }
            Text(item.title).strikethrough(item.completed).lineLimit(1)
            if showTime && !item.allDay { Text(Format.time(item.start)).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 0)
        }
        .deskFont(.caption)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        // Events are filled; deadlines are outlined so the two are easy to tell apart.
        .background(color.opacity(item.isDeadline ? 0.06 : 0.22), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(item.isDeadline ? 0.8 : 0), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .opacity(item.completed ? 0.5 : 1)
        .contentShape(Rectangle())
        .onTapGesture { model.open(item) }
        .modifier(MovableChip(item: item))
        .help("\(item.title) — \(item.subtitle)")
    }
}

/// Your own events can be dragged to another day in the month; deadlines, feed and Apple Calendar items cannot.
private struct MovableChip: ViewModifier {
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    func body(content: Content) -> some View {
        if model.isMovable(item) { content.draggable(item.id) } else { content }
    }
}

private struct TimeGrid: View {
    @Environment(AppModel.self) private var model
    var days: [Date]
    private let hourHeight: CGFloat = 48
    private let gutter: CGFloat = 54
    @State private var dragging: (id: String, translation: CGSize)?
    private var cal: Calendar { .current }

    /// Deadlines and all-day items sit in the top strip; timed events go on the grid.
    private func isBanner(_ item: AgendaItem) -> Bool { item.allDay || item.isDeadline }

    var body: some View {
        let end = cal.date(byAdding: .day, value: 1, to: days.last!)!
        let items = model.visibleAgenda(from: days.first!, to: end)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: gutter, height: 1)
                ForEach(days, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                            .font(.callout.weight(cal.isDateInToday(day) ? .bold : .regular))
                            .foregroundStyle(cal.isDateInToday(day) ? Theme.accent : .primary)
                            .frame(maxWidth: .infinity)
                            .onTapGesture { model.calendarDate = day; model.calendarMode = .day }
                        let banners = items.filter { isBanner($0) && covers($0, day) }
                        ForEach(banners.prefix(days.count == 1 ? 20 : 4)) { ItemChip(item: $0, showTime: true) }
                        if days.count > 1 && banners.count > 4 {
                            Button("+\(banners.count - 4) more") { model.calendarDate = day; model.calendarMode = .day }
                                .buttonStyle(.link).deskFont(.caption)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 2)
                }
            }
            .padding(.bottom, 6)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(cal.date(bySettingHour: hour, minute: 0, second: 0, of: days[0])!.formatted(.dateTime.hour()))
                                    .deskFont(.caption2).foregroundStyle(.secondary)
                                    .frame(width: gutter - 6, height: hourHeight, alignment: .topTrailing)
                                    .padding(.trailing, 6)
                                    .id(hour)
                            }
                        }
                        ForEach(days, id: \.self) { day in
                            column(day, items.filter { (!isBanner($0) || ($0.isDeadline && !$0.allDay)) && covers($0, day) })
                        }
                    }
                }
                .onAppear { proxy.scrollTo(7, anchor: .top) }
            }
        }
    }

    private func covers(_ item: AgendaItem, _ day: Date) -> Bool {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        return item.start < next && (item.end > day || item.start >= day)
    }

    /// Splits overlapping events into side-by-side lanes, with the same rule Schedule uses.
    private func lanes(_ items: [AgendaItem], on day: Date) -> [(AgendaItem, Int, Int)] {
        let zone = cal.timeZone
        let placed = DayTimeline.place(items.map { TimelineEntry(id: $0.id, start: $0.start, end: $0.end) },
                                       on: LocalDate(day, zone: zone), zone: zone, minimumMinutes: 30)
        return placed.compactMap { p in items.first { $0.id == p.id }.map { ($0, p.lane, p.laneCount) } }
    }

    private func column(_ day: Date, _ items: [AgendaItem]) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { hour in
                        Rectangle().fill(Color.clear).frame(height: hourHeight)
                            .overlay(alignment: .top) { Divider().opacity(0.6) }
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                model.editor = .newEvent(cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!)
                            }
                    }
                }
                ForEach(lanes(items, on: day), id: \.0.id) { item, lane, count in
                    let due = item.isDeadline
                    let top = min(max(0, item.start.timeIntervalSince(day) / 3600) * hourHeight, due ? hourHeight * 24 - 26 : .infinity)
                    let bottom = due ? top + 26 : min(24, item.end.timeIntervalSince(day) / 3600) * hourHeight
                    let width = geo.size.width / CGFloat(count)
                    let color = Color(hex: item.colorHex)
                    Group {
                        if due {
                            // An assignment: drawn at the minute it is due, its top edge on that time, outlined like the deadline chips above.
                            HStack(spacing: 4) {
                                Image(systemName: item.completed ? "checkmark.circle.fill" : "flag.fill").deskFont(size: 9)
                                Text(item.title).deskFont(.caption, weight: .semibold).strikethrough(item.completed).lineLimit(1)
                                Text(Format.time(item.start)).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title).deskFont(.caption, weight: .semibold)
                                Text(Format.time(item.start)).deskFont(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(4)
                    .frame(width: width - 3, height: due ? 26 : max(22, bottom - top - 1), alignment: .topLeading)
                    .background(color.opacity(due ? 0.10 : 0.22), in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        if due { RoundedRectangle(cornerRadius: 6).strokeBorder(color.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
                    }
                    .overlay(alignment: due ? .top : .leading) {
                        if due { Rectangle().fill(color).frame(height: 2) } else { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3) }
                    }
                    .opacity(item.completed ? 0.55 : 1)
                    .clipped()
                    .contentShape(Rectangle())
                    .onTapGesture { model.open(item) }
                    .offset(x: CGFloat(lane) * width + 1 + (dragging?.id == item.id ? dragging!.translation.width : 0), y: top + (dragging?.id == item.id ? dragging!.translation.height : 0))
                    .zIndex(dragging?.id == item.id ? 1 : 0)
                    .opacity(dragging?.id == item.id ? 0.7 : 1)
                    .gesture(model.isMovable(item) ? DragGesture(minimumDistance: 8)
                        .onChanged { dragging = (item.id, $0.translation) }
                        .onEnded { value in
                            dragging = nil
                            // Snap to 15 minutes; a drag across columns changes the day.
                            let minutes = Int((value.translation.height / hourHeight * 60 / 15).rounded()) * 15
                            let days = Int((value.translation.width / max(1, geo.size.width)).rounded())
                            model.moveEvent(item, days: days, minutes: minutes)
                        } : nil)
                }
                if cal.isDateInToday(day) {
                    Rectangle().fill(.red).frame(height: 1.5)
                        .offset(y: model.now.timeIntervalSince(day) / 3600 * hourHeight)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hourHeight * 24)
        .overlay(alignment: .leading) { Divider() }
    }
}

private struct MonthGrid: View {
    @Environment(AppModel.self) private var model
    private var cal: Calendar { .current }

    var body: some View {
        let month = cal.dateInterval(of: .month, for: model.calendarDate)!
        let start = cal.dateInterval(of: .weekOfYear, for: month.start)!.start
        let lastWeek = cal.dateInterval(of: .weekOfYear, for: month.end.addingTimeInterval(-1))!.end
        let count = cal.dateComponents([.day], from: start, to: lastWeek).day!
        let days = (0..<count).map { cal.date(byAdding: .day, value: $0, to: start)! }
        let items = model.visibleAgenda(from: start, to: lastWeek)

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { d in
                    Text(d.formatted(.dateTime.weekday(.abbreviated))).deskFont(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)
            GeometryReader { geo in
                let weeks = count / 7
                let height = geo.size.height / CGFloat(weeks)
                let visible = max(1, Int((height - 30) / 20))
                VStack(spacing: 0) {
                    ForEach(0..<weeks, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(days[(week * 7)..<(week * 7 + 7)], id: \.self) { day in
                                cell(day, items, inMonth: month.contains(day), visible: visible)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: height)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private func cell(_ day: Date, _ items: [AgendaItem], inMonth: Bool, visible: Int) -> some View {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        let mine = items.filter { $0.start < next && ($0.end > day || $0.start >= day) }
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(cal.component(.day, from: day))")
                .font(.callout.weight(cal.isDateInToday(day) ? .bold : .regular))
                .foregroundStyle(cal.isDateInToday(day) ? .white : inMonth ? .primary : .secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(cal.isDateInToday(day) ? Theme.accent : .clear))
            ForEach(mine.prefix(mine.count > visible ? visible - 1 : visible)) { ItemChip(item: $0) }
            if mine.count > visible {
                Text("+\(mine.count - max(0, visible - 1)) more").deskFont(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(inMonth ? Color.clear : Color.primary.opacity(0.025))
        .overlay(Rectangle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .contentShape(Rectangle())
        .clipped()
        .onTapGesture(count: 2) { model.editor = .newEvent(cal.date(bySettingHour: 9, minute: 0, second: 0, of: day)!) }
        .onTapGesture { model.calendarDate = day; model.calendarMode = .day }
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let item = items.first(where: { $0.id == id }) else { return false }
            let delta = cal.dateComponents([.day], from: cal.startOfDay(for: item.start), to: day).day ?? 0
            guard delta != 0 else { return false }
            model.moveEvent(item, days: delta, minutes: 0)
            return true
        }
    }
}


/// The next three weeks as a list, day by day: what is on, when, and what is due.
private struct AgendaList: View {
    @Environment(AppModel.self) private var model
    private var cal: Calendar { .current }

    var body: some View {
        let first = cal.startOfDay(for: model.calendarDate)
        let last = cal.date(byAdding: .day, value: 21, to: first)!
        let items = model.visibleAgenda(from: first, to: last)
        let days = (0..<21).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
        let busy = days.filter { day in items.contains { covers($0, day) } }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if busy.isEmpty {
                    ContentUnavailableView("Nothing planned", systemImage: "calendar", description: Text("Add an event with New Event, or import your school schedule."))
                        .padding(.top, 40)
                }
                ForEach(busy, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(cal.isDateInToday(day) ? "Today" : cal.isDateInTomorrow(day) ? "Tomorrow" : day.formatted(.dateTime.weekday(.wide)))
                                .deskFont(.headline).foregroundStyle(cal.isDateInToday(day) ? Theme.accent : .primary)
                            Text(day.formatted(.dateTime.month().day())).foregroundStyle(.secondary)
                        }
                        ForEach(items.filter { covers($0, day) }.sorted(by: order)) { item in
                            HStack(spacing: 10) {
                                Text(item.allDay ? "All day" : item.isDeadline ? "Due" : "\(Format.time(item.start))–\(Format.time(item.end))")
                                    .deskFont(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 96, alignment: .leading)
                                ItemChip(item: item)
                            }
                        }
                    }
                    Divider()
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private func covers(_ item: AgendaItem, _ day: Date) -> Bool {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        return item.start < next && (item.end > day || item.start >= day)
    }
    /// All-day and deadlines first, then by time.
    private func order(_ a: AgendaItem, _ b: AgendaItem) -> Bool {
        let ra = a.allDay || a.isDeadline ? 0 : 1, rb = b.allDay || b.isDeadline ? 0 : 1
        return ra != rb ? ra < rb : a.start < b.start
    }
}
