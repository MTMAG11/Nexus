import SwiftUI
import NexusCore

/// The clock being shown. Calendar parts below are given items and this clock and say what was asked for; where things go and what a drag
/// means come from NexusCore, as on the Mac and in the extension.
struct CalendarClock: Equatable {
    var zone: TimeZone
    var now: Date
    init(zone: TimeZone, now: Date) { self.zone = zone; self.now = now }
    var today: LocalDate { LocalDate(now, zone: zone) }
    func time(_ d: Date) -> String { var s = Date.FormatStyle(date: .omitted, time: .shortened); s.timeZone = zone; return d.formatted(s) }
    func text(_ d: LocalDate, _ style: Date.FormatStyle) -> String { var s = style; s.timeZone = .gmt; return d.instant(minute: 720, in: .gmt).formatted(s) }
    /// Items under every day they touch, within the days shown.
    func byDay(_ items: [AgendaItem], within shown: [LocalDate]) -> [LocalDate: [AgendaItem]] {
        guard let first = shown.first, let last = shown.last else { return [:] }
        var out: [LocalDate: [AgendaItem]] = [:]
        for i in items { let r = days(i); var d = max(first, r.lowerBound); while d <= min(last, r.upperBound) { out[d, default: []].append(i); d = d.adding(days: 1) } }
        return out
    }
    func days(_ i: AgendaItem) -> ClosedRange<LocalDate> {
        let a = LocalDate(i.start, zone: zone); return a...max(a, LocalDate(i.end > i.start ? i.end.addingTimeInterval(-1) : i.end, zone: zone))
    }
}

/// Seven days to pick from, with a dot for each day that has something; swipe for another week.
/// A task of the student's own is picked up and put on another day. Deadlines of the school stay where the school put them.
private struct TakesTasks: ViewModifier {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var over = false
    var day: LocalDate, round: CGFloat
    func body(content: Content) -> some View {
        content.background { if over { RoundedRectangle(cornerRadius: round, style: .continuous).fill(look.accent.opacity(0.25)) } }
            .dropDestination(for: String.self) { words, _ in
                let ids = words.compactMap { $0.hasPrefix("nexus-task:") ? UUID(uuidString: String($0.dropFirst(11))) : nil }; guard !ids.isEmpty else { return false }
                withAnimation(.snappy) { model.move(Set(ids.map(WorkEntry.Ref.task)), to: day) }; return true
            } isTargeted: { over = $0 }
    }
}
extension View {
    func takesTasks(on day: LocalDate, round: CGFloat) -> some View { modifier(TakesTasks(day: day, round: round)) }
    @ViewBuilder func carried(_ i: AgendaItem) -> some View { if case .task(let id) = i.kind, !i.completed { draggable("nexus-task:\(id)") } else { self } }
}

struct WeekStrip: View {
    @Environment(\.look) private var look
    @Binding var day: LocalDate
    var clock: CalendarClock, weekStart: Int, marks: (LocalDate) -> [String]
    init(day: Binding<LocalDate>, clock: CalendarClock, weekStart: Int, marks: @escaping (LocalDate) -> [String]) { _day = day; self.clock = clock; self.weekStart = weekStart; self.marks = marks }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(CalendarDays.week(day, weekStart: weekStart), id: \.self) { d in
                let chosen = d == day, today = d == clock.today
                Button { day = d } label: {
                    VStack(spacing: 3) {
                        Text(clock.text(d, .dateTime.weekday(.narrow))).font(.caption.weight(.medium)).foregroundStyle(look.quiet)
                        Text("\(d.day)").font(.body.weight(chosen || today ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(chosen ? look.onAccent : today ? look.accent : look.ink)
                            .frame(minWidth: 34, minHeight: 34).background(chosen ? look.accent : .clear, in: Circle())
                        HStack(spacing: 2) { ForEach(Array(marks(d).prefix(3).enumerated()), id: \.offset) { Circle().fill(Color(hex: $0.element)).frame(width: 5, height: 5) } }.frame(height: 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clock.text(d, .dateTime.weekday(.wide).month(.wide).day())).accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("day-\(d)").takesTasks(on: d, round: 10)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            if abs(v.translation.width) > abs(v.translation.height) { day = day.adding(days: v.translation.width < 0 ? 7 : -7) }
        })
        .accessibilityScrollAction { e in if e == .leading || e == .trailing { day = day.adding(days: e == .trailing ? 7 : -7) } }
    }
}

/// The hours of one or more days. Hold an event to lift it, then move it; hold empty time to add.
struct HoursView: View {
    @Environment(\.look) private var look
    var days: [LocalDate], items: [AgendaItem], clock: CalendarClock
    var movable: (AgendaItem) -> Bool, walls: (AgendaItem) -> (start: WallTime, end: WallTime)
    var open: (AgendaItem) -> Void, place: (AgendaItem, WallTime, WallTime) -> Void, create: (WallTime, WallTime) -> Void
    @ScaledMetric(relativeTo: .caption) private var hour: CGFloat = 56
    @State private var lifted: (id: String, start: WallTime, end: WallTime)?
    /// The room the hours' names take, which the week's days above keep too.
    static let gutter: CGFloat = 52
    private var gutter: CGFloat { Self.gutter }
    /// The hour before the first thing of the day, not midnight.
    private var openAt: Int { let first = items.filter { !$0.allDay && days.contains(LocalDate($0.start, zone: clock.zone)) }.map { WallTime($0.start, zone: clock.zone).minute / 60 }.min() ?? 8; return max(0, min(first, 16) - 1) }

    init(days: [LocalDate], items: [AgendaItem], clock: CalendarClock, movable: @escaping (AgendaItem) -> Bool, walls: @escaping (AgendaItem) -> (start: WallTime, end: WallTime),
                open: @escaping (AgendaItem) -> Void, place: @escaping (AgendaItem, WallTime, WallTime) -> Void, create: @escaping (WallTime, WallTime) -> Void) {
        self.days = days; self.items = items; self.clock = clock; self.movable = movable; self.walls = walls; self.open = open; self.place = place; self.create = create
    }
    private func placed(_ day: LocalDate) -> [(AgendaItem, TimelinePlacement)] {
        let timed = items.filter { !$0.allDay && clock.days($0).contains(day) && !($0.isDeadline && WallTime($0.start, zone: clock.zone).minute == 1439) }
        let by = Dictionary(timed.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func lay(_ l: [AgendaItem], _ m: Int) -> [(AgendaItem, TimelinePlacement)] {
            DayTimeline.place(l.map { TimelineEntry(id: $0.id, start: $0.start, end: $0.end) }, on: day, zone: clock.zone, minimumMinutes: m).compactMap { p in by[p.id].map { ($0, p) } }
        }
        return lay(timed.filter { $0.category == .school }, 0) + lay(timed.filter { $0.category != .school }, 30)
    }
    private func y(_ m: Int) -> CGFloat { CGFloat(m) / 60 * hour }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ZStack(alignment: .top) {
                VStack(spacing: 0) { ForEach(0..<24, id: \.self) { Color.clear.frame(height: hour).id($0) } }.accessibilityHidden(true)
                GeometryReader { geo in
                    let width = (geo.size.width - gutter) / CGFloat(days.count)
                    ZStack(alignment: .topLeading) {
                        ForEach(0..<24, id: \.self) { h in
                            HStack(spacing: 6) {
                                Text(h == 0 ? "" : hourText(h)).font(.caption2).dynamicTypeSize(...DynamicTypeSize.xxLarge).foregroundStyle(look.quiet).minimumScaleFactor(0.6).lineLimit(1).frame(width: gutter - 8, alignment: .trailing)
                                Rectangle().fill(look.line).frame(height: 0.5)
                            }
                            .offset(y: y(h * 60) - 7).accessibilityHidden(true)
                        }
                        ForEach(Array(days.enumerated()), id: \.element) { i, day in
                            column(day, width: width).frame(width: width, height: hour * 24, alignment: .topLeading).offset(x: gutter + CGFloat(i) * width)
                        }
                    }
                }
                }
                .frame(height: hour * 24)
            }
            .task { try? await Task.sleep(for: .milliseconds(50)); proxy.scrollTo(openAt, anchor: .top) }   // once it has been laid out
        }
    }
    private func hourText(_ h: Int) -> String { var s = Date.FormatStyle.dateTime.hour(); s.timeZone = .gmt; return Date(timeIntervalSince1970: Double(h) * 3600).formatted(s) }

    private func column(_ day: LocalDate, width: CGFloat) -> some View {
        let all = placed(day), classes = all.filter { $0.0.category == .school }
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
                .gesture(LongPressGesture(minimumDuration: 0.4).sequenced(before: DragGesture(minimumDistance: 0)).onEnded { v in
                    guard case .second(true, let d?) = v else { return }
                    let still = abs(d.translation.height) < 8
                    let t = CalendarDrag.create(on: day, from: Double(d.startLocation.y / hour * 60), to: still ? nil : Double(d.location.y / hour * 60))
                    create(t.start, t.end)
                })
                .accessibilityHidden(true)
            ForEach(all, id: \.0.id) { item, p in
                let school = item.category == .school, over = !school && classes.contains { $0.1.startMinute < p.endMinute && p.startMinute < $0.1.endMinute }
                let left: CGFloat = over ? min(30, width * 0.2) : 2, lane = (width - left - 2) / CGFloat(p.laneCount), height = item.isDeadline ? 28 : max(school ? 14 : 28, y(p.minutes) - 1)
                block(item, height: height, day: day).frame(width: lane - 1, height: height)
                    .opacity(lifted?.id == item.id ? 0.35 : 1)
                    .offset(x: left + CGFloat(p.lane) * lane, y: min(y(p.startMinute), hour * 24 - height))
            }
            if let m = DayTimeline.nowMinute(clock.now, on: day, zone: clock.zone) { Rectangle().fill(look.danger).frame(width: width, height: 1.5).offset(y: CGFloat(m) / 60 * hour).allowsHitTesting(false).accessibilityHidden(true) }
            if let l = lifted {
                let zero = day.dayNumber * 1440, a = max(0, l.start.total - zero), b = min(1440, max(l.end.total, l.start.total + 15) - zero)
                if b > a, a < 1440 {
                    RoundedRectangle(cornerRadius: 7).fill(look.accent.opacity(0.25)).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(look.accent, lineWidth: 2))
                        .overlay(alignment: .topLeading) { Text(clock.time(l.start.instant(in: clock.zone))).font(.caption.bold()).padding(5) }
                        .frame(width: width - 4, height: max(28, y(b - a))).offset(x: 2, y: y(a)).allowsHitTesting(false)
                }
            }
        }
    }
    @ViewBuilder private func block(_ item: AgendaItem, height: CGFloat, day: LocalDate) -> some View {
        let color = Color(hex: item.colorHex), school = item.category == .school, due = item.isDeadline
        let face = VStack(alignment: .leading, spacing: 0) {
            Text(item.title).font(school ? .caption2 : .caption.weight(.semibold)).foregroundStyle(look.ink).strikethrough(item.completed).lineLimit(1)
            if height > 40, !school { Text("\(clock.time(item.start))–\(clock.time(item.end))").font(.caption2).foregroundStyle(look.quiet).lineLimit(1) }
        }
        .padding(.leading, 8).padding(.top, height > 20 ? 3 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { ZStack { if !school { look.panel }; color.opacity(school ? 0.10 : due ? 0.05 : 0.28) } }
        .overlay(alignment: due ? .top : .leading) { if due { color.frame(height: 2) } else { color.opacity(school ? 0.6 : 1).frame(width: school ? 3 : 4) } }
        .clipShape(RoundedRectangle(cornerRadius: school ? 3 : 7))
        .overlay { if due { RoundedRectangle(cornerRadius: 7).strokeBorder(color.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) } }
        .contentShape(Rectangle())
        .onTapGesture { open(item) }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(item.title), \(due ? "due " : "")\(clock.time(item.start))\(due ? "" : " to \(clock.time(item.end))")")
        .accessibilityIdentifier("item-\(item.title)")
        if movable(item) {
            face.gesture(LongPressGesture(minimumDuration: 0.35).sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                .onChanged { v in
                    guard case .second(true, let d) = v else { return }
                    let w = walls(item), t = CalendarDrag.move(start: w.start, end: w.end, allDay: false, grabbedOn: day, to: day, minutes: Double((d?.translation.height ?? 0) / hour * 60))
                    lifted = (item.id, t.start, t.end)
                }
                .onEnded { _ in if let l = lifted { place(item, l.start, l.end) }; lifted = nil })
            .accessibilityAdjustableAction { d in
                let w = walls(item), by = d == .increment ? 15 : -15
                place(item, w.start.adding(minutes: by), w.end.adding(minutes: by))
            }
        } else { face }
    }
}

