import SwiftUI
import NexusCore

/// An event being drawn on the hours: where it is, before it becomes anything.
struct DrawnEvent: Equatable {
    var start: WallTime
    var end: WallTime
    /// The pointer is up and its details are being filled in.
    var open = false
}

/// The hours of one or more days. Positions come from the clock (`DayTimeline`), never from elapsed time, so a day the clocks change on
/// is drawn like any other; what a drag means comes from `CalendarDrag`, which the extension and a phone share.
struct TimeGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var days: [LocalDate]
    @Binding var drawn: DrawnEvent?
    static let gutter: CGFloat = 54
    private let hour: CGFloat = 48
    private let space = "calendar-hours"

    private struct Drag: Equatable { var item: AgendaItem; var start: WallTime; var end: WallTime }
    @State private var drag: Drag?
    /// Escape was pressed: the rest of this drag means nothing.
    @State private var cancelled = false
    @State private var onlyCloses = false
    @State private var escape = EscapeWatch()

    private struct Column: Identifiable {
        var day: LocalDate
        var closed: String?
        var banners: [AgendaItem] = []
        /// Work due at one minute that stands behind a single mark, by the mark's item.
        var together: [String: Int] = [:]
        var classes: [(AgendaItem, TimelinePlacement)] = []
        var timed: [(AgendaItem, TimelinePlacement)] = []
        var id: LocalDate { day }
    }

    private func columns() -> [Column] {
        let zone = model.calendarZone, items = model.visibleAgenda(from: days[0], through: days[days.count - 1])
        return days.map { day in
            var column = Column(day: day)
            let resolved = model.resolved(day)
            if resolved.state == .closed { column.closed = resolved.exceptionName ?? "No school" }
            let mine = items.filter { model.days(of: $0).contains(day) }
            let from = day.instant(minute: 0, in: zone), to = day.adding(days: 1).instant(minute: 0, in: zone)
            func whole(_ i: AgendaItem) -> Bool { i.allDay || (i.start <= from && i.end >= to) }
            func place(_ list: [AgendaItem], room: Int) -> [(AgendaItem, TimelinePlacement)] {
                let by = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                return DayTimeline.place(list.map { TimelineEntry(id: $0.id, start: $0.start, end: $0.end) }, on: day, zone: zone, minimumMinutes: room).compactMap { p in by[p.id].map { ($0, p) } }
            }
            // Everything due is listed above the hours; what is due at a time is also marked there, except the end of the day.
            column.banners = mine.filter { whole($0) || $0.isDeadline }.sorted { ($0.isDeadline ? 1 : 0, $0.start, $0.title) < ($1.isDeadline ? 1 : 0, $1.start, $1.title) }
            let hours = mine.filter { !whole($0) && !($0.isDeadline && WallTime($0.start, zone: zone).minute == 1439) }
            column.classes = place(hours.filter { $0.category == .school }, room: 0)
            let own = days.count > 1 ? AgendaItem.dueTogether(hours.filter { $0.category != .school }) : (hours.filter { $0.category != .school }, [:])
            column.together = own.1
            column.timed = place(own.0, room: 30)
            return column
        }
    }

    var body: some View {
        let columns = columns()
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: Self.gutter, height: 1)
                ForEach(columns) { heading($0) }
            }
            .fixedSize(horizontal: false, vertical: true)       // every day is as tall as the fullest, so all of the strip takes a drop
            .padding(.bottom, 6)
            Rectangle().fill(desk.border).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(h == 0 ? "" : hourLabel(h)).deskFont(.caption2).foregroundStyle(.secondary).monospacedDigit()
                                    .offset(y: -6)
                                    .frame(width: Self.gutter - 8, height: hour, alignment: .topTrailing).padding(.trailing, 8)
                                    .id(h)
                            }
                        }
                        .accessibilityHidden(true)
                        GeometryReader { geo in hours(columns, width: geo.size.width / CGFloat(columns.count)) }
                            .frame(height: hour * 24)
                    }
                }
                .onAppear {
                    // Opens at the first thing on; after that the hour you scrolled to stays, whatever day you go to.
                    let target = opening(columns)
                    DispatchQueue.main.async { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
        .onDisappear { escape.stop() }
    }

    /// The hour to open at: half an hour before the first thing after six, or eight o'clock.
    private func opening(_ columns: [Column]) -> Int {
        var first: Int?
        for c in columns { for p in c.classes + c.timed where p.1.startMinute >= 360 { first = min(first ?? Int.max, p.1.startMinute) } }
        return min(14, max(0, ((first ?? 480) - 30) / 60))
    }

    private func hourLabel(_ h: Int) -> String {
        var style = Date.FormatStyle.dateTime.hour(); style.timeZone = .gmt
        return Date(timeIntervalSince1970: Double(h * 3600)).formatted(style)
    }

    // MARK: Above the hours

    private func heading(_ c: Column) -> some View {
        let today = c.day == model.calendarToday, one = days.count == 1, limit = 4
        return VStack(alignment: .leading, spacing: 2) {
            if !one {
                Button { model.calendarDay = c.day; model.calendarMode = .day } label: {
                    HStack(spacing: 4) {
                        Text(model.date(c.day).formatted(.dateTime.weekday(.abbreviated))).foregroundStyle(today ? desk.accent : .secondary)
                        Text("\(c.day.day)").fontWeight(.semibold).foregroundStyle(today ? desk.onAccent : .primary)
                            .padding(.horizontal, 6).padding(.vertical, 1).background(today ? desk.accent : .clear, in: Capsule())
                    }
                    .deskFont(.callout).frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Open this day")
                .accessibilityLabel(model.date(c.day).formatted(.dateTime.weekday(.wide).month().day()))
            }
            if let closed = c.closed { Text(closed).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: one ? .leading : .center) }
            if one && c.banners.count > 5 {
                ScrollView { VStack(spacing: 2) { ForEach(c.banners) { ItemChip(item: $0, day: c.day) } } }.frame(height: 116)
            } else {
                ForEach(c.banners.prefix(one ? 5 : c.banners.count > limit ? limit - 1 : limit)) { chip($0, c.day) }
                if !one && c.banners.count > limit {
                    Button("+\(c.banners.count - limit + 1) more") { model.calendarDay = c.day; model.calendarMode = .day }.buttonStyle(.link).deskFont(.caption)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 24, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in drop(ids.first, on: c.day) }
    }

    @ViewBuilder private func chip(_ item: AgendaItem, _ day: LocalDate) -> some View {
        if model.isMovable(item) { ItemChip(item: item, showTime: days.count <= 3, day: day).draggable(item.id) } else { ItemChip(item: item, showTime: days.count <= 3, day: day) }
    }
    private func drop(_ id: String?, on day: LocalDate) -> Bool {
        guard let item = model.visibleAgenda(from: days[0], through: days[days.count - 1]).first(where: { $0.id == id }) else { return false }
        model.shift(item, days: model.days(of: item).lowerBound.days(until: day))
        return true
    }

    // MARK: The hours

    private func y(_ minute: Int) -> CGFloat { CGFloat(minute) / 60 * hour }
    private func minute(_ y: CGFloat) -> Double { Double(y / hour * 60) }

    private func hours(_ columns: [Column], width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(columns.enumerated()), id: \.element.id) { i, c in
                let x = CGFloat(i) * width
                ground(c, width: width).offset(x: x)
                ForEach(c.classes, id: \.0.id) { item, p in
                    ClassBlock(item: item, height: y(p.minutes) - 1)
                        .frame(width: width / CGFloat(p.laneCount) - 3, height: max(12, y(p.minutes) - 1))
                        .offset(x: x + 2 + CGFloat(p.lane) * width / CGFloat(p.laneCount), y: y(p.startMinute))
                }
                ForEach(c.timed, id: \.0.id) { item, p in
                    // Over a class it leaves the class's edge showing, so both can be read.
                    let over = c.classes.contains { $0.1.startMinute < p.endMinute && p.startMinute < $0.1.endMinute }
                    let left: CGFloat = over ? min(26, width * 0.2) : 2, lane = (width - left - 2) / CGFloat(p.laneCount)
                    let height = item.isDeadline ? 24 : max(20, y(p.minutes) - 1)
                    Group {
                        if let n = c.together[item.id] {
                            Button { model.calendarDay = c.day; model.calendarMode = .day } label: {
                                Label("\(n) due", systemImage: "flag.fill").deskFont(.caption, weight: .semibold).padding(.horizontal, 6)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(alignment: .top) { Rectangle().fill(.secondary).frame(height: 2) }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help("Open this day")
                        } else { TimedBlock(item: item, height: height, placement: p) }
                    }
                        .frame(width: lane - 1, height: height)
                        .overlay(alignment: .bottom) { if model.isResizable(item) && !p.continuesAfter { handle(item, day: c.day) } }
                        .opacity(drag?.item.id == item.id ? 0.35 : 1)
                        .gesture(model.isMovable(item) && c.together[item.id] == nil ? move(item, day: c.day, width: width) : nil)
                        .offset(x: x + left + CGFloat(p.lane) * lane, y: min(y(p.startMinute), hour * 24 - height))
                }
                if let m = DayTimeline.nowMinute(model.now, on: c.day, zone: model.calendarZone) {
                    HStack(spacing: 0) { Circle().fill(desk.danger).frame(width: 7, height: 7); Rectangle().fill(desk.danger).frame(height: 1.5) }
                        .frame(width: width + 3).offset(x: x - 3, y: CGFloat(m) / 60 * hour - 3.5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                if let d = drag { landing(d.start, d.end, on: c.day, x: x, width: width, color: d.item.ink(desk), title: d.item.title) }
                if let d = drawn { landing(d.start, d.end, on: c.day, x: x, width: width, color: desk.accent, title: "New event", form: d.open && d.start.day == c.day) }
            }
        }
        .coordinateSpace(name: space)
    }

    private func ground(_ c: Column, width: CGFloat) -> some View {
        Canvas { ctx, size in
            for h in 0..<24 { ctx.fill(Path(CGRect(x: 0, y: CGFloat(h) * hour, width: size.width, height: 1)), with: .color(desk.border.opacity(0.8))) }
            ctx.fill(Path(CGRect(x: 0, y: 0, width: 1, height: size.height)), with: .color(desk.border.opacity(0.8)))
        }
        .background(c.day == model.calendarToday && days.count > 1 ? desk.accent.opacity(0.045) : .clear)
        .frame(width: width, height: hour * 24)
        .contentShape(Rectangle())
        .gesture(draw(c.day))
        .contextMenu { Button("New Event") { model.newEvent(on: c.day) } }
        .accessibilityHidden(true)
    }

    /// Where something being dragged or drawn would be, with its times.
    @ViewBuilder private func landing(_ start: WallTime, _ end: WallTime, on day: LocalDate, x: CGFloat, width: CGFloat, color: Color, title: String, form: Bool = false) -> some View {
        let zero = day.dayNumber * 1440, a = max(0, start.total - zero), b = min(1440, max(end.total, start.total + 1) - zero)
        if a < 1440, b > 0, b > a {
            let height = max(20, y(b - a))
            RoundedRectangle(cornerRadius: 6).fill(color.opacity(0.28))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(color, lineWidth: 1.5))
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(clock(start) + (end > start ? "–" + clock(end) : "")).deskFont(.caption, weight: .semibold).monospacedDigit()
                        if height > 36 { Text(title).deskFont(.caption2) }
                    }
                    .lineLimit(1).padding(.horizontal, 6).padding(.vertical, 3)
                }
                .overlay {
                    if form {
                        Color.clear.frame(width: 24, height: min(height, 40))
                            .popover(isPresented: Binding(get: { drawn?.open == true }, set: { if !$0 { drawn = nil; CalendarPopover.closed = .now } }), arrowEdge: .trailing) {
                                QuickAddForm(block: QuickBlock(day: day, startMinute: start.minute, endMinute: end.total - zero), zone: model.calendarZone) { drawn = nil }
                            }
                    }
                }
                .frame(width: width - 4, height: height).offset(x: x + 2, y: min(y(a), hour * 24 - height))
                .allowsHitTesting(false)
        }
    }
    private func clock(_ t: WallTime) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened); style.timeZone = .gmt
        return t.instant(in: .gmt).formatted(style)
    }

    // MARK: Dragging

    private func began() {
        guard !escape.watching else { return }
        cancelled = false; onlyCloses = CalendarPopover.justClosed
        escape.start { cancelled = true; drag = nil; drawn = nil }
    }
    private func ended() { escape.stop(); drag = nil }

    private func move(_ item: AgendaItem, day: LocalDate, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(space))
            .onChanged { v in
                began()
                guard !cancelled else { return }
                let w = model.walls(item), column = max(0, min(days.count - 1, Int((v.location.x / width).rounded(.down))))
                let to = CalendarDrag.move(start: w.start, end: w.end, allDay: item.allDay, grabbedOn: day, to: days[column], minutes: minute(v.translation.height))
                drag = Drag(item: item, start: to.start, end: to.end)
            }
            .onEnded { _ in
                let result = cancelled ? nil : drag
                ended()
                if let result { model.place(item, start: result.start, end: result.end) }
            }
    }

    private func handle(_ item: AgendaItem, day: LocalDate) -> some View {
        Color.clear.frame(height: 7).contentShape(Rectangle())
            .onHover { inside in if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() } }
            .highPriorityGesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(space))
                .onChanged { v in
                    began()
                    guard !cancelled else { return }
                    let w = model.walls(item)
                    drag = Drag(item: item, start: w.start, end: CalendarDrag.end(start: w.start, on: day, minute: minute(v.location.y)))
                }
                .onEnded { _ in
                    let result = cancelled ? nil : drag
                    ended()
                    if let result { model.place(item, start: result.start, end: result.end) }
                })
            .accessibilityHidden(true)
    }

    /// Press on empty time for an hour, or drag to draw it, then fill in the details.
    private func draw(_ day: LocalDate) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
            .onChanged { v in
                began()
                guard !cancelled, abs(v.translation.height) > 5 else { return }
                let to = CalendarDrag.create(on: day, from: minute(v.startLocation.y), to: minute(v.location.y))
                drawn = DrawnEvent(start: to.start, end: to.end)
            }
            .onEnded { v in
                let stopped = cancelled
                ended()
                guard !stopped else { return }
                let still = abs(v.translation.height) <= 5
                if still, abs(v.translation.width) > 5 || drawn != nil || onlyCloses { drawn = nil; return }
                let to = CalendarDrag.create(on: day, from: minute(v.startLocation.y), to: still ? nil : minute(v.location.y))
                drawn = DrawnEvent(start: to.start, end: to.end, open: true)
            }
    }
}

/// Hears Escape while something is being dragged, when no view has the keyboard.
@MainActor
private final class EscapeWatch {
    private var monitor: Any?
    var watching: Bool { monitor != nil }
    func start(_ action: @escaping () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            action()
            return nil
        }
    }
    func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}

/// A class: part of the day rather than something planned, so it is quiet and everything else sits over it.
private struct ClassBlock: View {
    @Environment(\.desk) private var desk
    var item: AgendaItem
    var height: CGFloat
    var body: some View {
        let color = item.ink(desk)
        Text(item.title).deskFont(.caption2, weight: .medium).foregroundStyle(desk.text.opacity(0.78)).lineLimit(1)
            .padding(.leading, 8).padding(.trailing, 3).padding(.top, height >= 18 ? 3 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(color.opacity(0.13))
            .overlay(alignment: .leading) { Rectangle().fill(color.opacity(0.6)).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: min(6, desk.radius), style: .continuous))
            .contentShape(Rectangle())
            .calendarItem(item)
    }
}

/// Something at a time: your events filled, a deadline hollow with its top edge on the minute it is due.
private struct TimedBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var item: AgendaItem
    var height: CGFloat
    var placement: TimelinePlacement

    var body: some View {
        let color = item.ink(desk), due = item.isDeadline
        let shape = UnevenRoundedRectangle(topLeadingRadius: placement.continuesFromBefore || due ? 0 : 6, bottomLeadingRadius: placement.continuesAfter ? 0 : 6,
                                           bottomTrailingRadius: placement.continuesAfter ? 0 : 6, topTrailingRadius: placement.continuesFromBefore || due ? 0 : 6)
        Group {
            if height < 34 {
                HStack(spacing: 4) {
                    if due { Image(systemName: item.completed ? "checkmark.circle.fill" : "flag.fill").deskFont(size: 8).foregroundStyle(color) }
                    // The hour is already said by where it is, so the title has the room first.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) { title; Text(model.calendarTime(item.start)).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize() }
                        title
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    title
                    ViewThatFits(in: .horizontal) {
                        Text("\(model.calendarTime(item.start))–\(model.calendarTime(item.end))").fixedSize()
                        Text(model.calendarTime(item.start))
                    }
                    .deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    if height >= 62, !item.subtitle.isEmpty { Text(item.subtitle).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
        }
        .padding(.leading, due ? 5 : 8).padding(.trailing, 4).padding(.vertical, height < 24 ? 1 : 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { ZStack { desk.surface; color.opacity(due ? 0.04 : 0.26) }.clipShape(shape) }
        .overlay { if due { shape.strokeBorder(color.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) } }
        .overlay(alignment: due ? .top : .leading) { if due { color.frame(height: 2) } else { color.frame(width: 4).clipShape(shape) } }
        .clipShape(shape)
        .opacity(item.completed ? 0.55 : 1)
        .contentShape(Rectangle())
        .calendarItem(item)
    }
    private var title: some View { Text(item.title).deskFont(.caption, weight: .semibold).strikethrough(item.completed).lineLimit(1) }
}
