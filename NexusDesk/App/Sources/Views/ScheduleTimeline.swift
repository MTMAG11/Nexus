import SwiftUI
import NexusCore

/// One thing on the timeline: a school entry or something of your own.
private enum TimelineThing: Identifiable {
    case block(ResolvedBlock)
    case item(AgendaItem)
    var id: String { switch self { case .block(let b): return b.id; case .item(let i): return i.id } }
    var start: Date { switch self { case .block(let b): return b.start; case .item(let i): return i.start } }
    var end: Date { switch self { case .block(let b): return b.end; case .item(let i): return i.end } }
}

/// What a day column needs, worked out once per redraw.
private struct DayColumn: Identifiable {
    var day: LocalDate
    var resolved: ResolvedDay
    var things: [TimelineThing]
    var banners: [AgendaItem]
    var placements: [TimelinePlacement]
    var id: LocalDate { day }
}

/// Schedule's visual timeline for one day or a week: an hour axis, entries placed by their real times and
/// sized by their length, a live current-time line, and the same colours in both views.
struct ScheduleTimeline: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var days: [LocalDate]
    /// 0 fits the visible hours to the window; anything else is points per hour.
    @AppStorage("scheduleHourHeight") private var storedHeight = 0.0
    @AppStorage("scheduleFullDay") private var fullDay = true
    /// The block being drawn, and whether its details form is open.
    @State private var quick: QuickBlock?
    @State private var quickOpen = false
    private let gutter: CGFloat = 58

    private var zone: TimeZone { model.schoolZone }
    private var week: Bool { days.count > 1 }

    var body: some View {
        let columns = makeColumns()
        let range = visibleRange(columns)
        VStack(spacing: 0) {
            if week { weekHeader(columns) } else if let only = columns.first { dayHeader(only) }
            Divider()
            GeometryReader { geo in
                let hours = CGFloat(range.end - range.start) / 60
                let fit = max(36, min(110, (geo.size.height - 8) / max(1, hours)))
                // Zoomed out to the whole day, an hour keeps a readable height and the day scrolls.
                let hh = storedHeight > 0 ? CGFloat(storedHeight) : (fullDay ? 56 : fit)
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        grid(columns, range: range, width: geo.size.width, hourHeight: hh, minHeight: geo.size.height)
                    }
                    .onAppear {
                        jump(proxy, columns, range, hh, geo.size.height, animated: false)
                        // The grid has no height on the first pass, so a jump then lands at the top; once more after layout.
                        for delay in [0.25, 0.7] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { jump(proxy, columns, range, hh, geo.size.height, animated: false) } }
                    }
                    .onChange(of: model.scheduleJump) { jump(proxy, columns, range, hh, geo.size.height, animated: true) }
                    .onChange(of: days) { jump(proxy, columns, range, hh, geo.size.height, animated: false) }
                }
            }
        }
    }

    // MARK: Data

    private func makeColumns() -> [DayColumn] {
        let hiddenSchool = (model.data.preferences.hiddenCalendarCategories ?? []).contains(CalendarCategory.school.rawValue)
        return days.map { day in
            let resolved = model.resolved(day)
            let start = day.instant(minute: 0, in: zone), end = day.adding(days: 1).instant(minute: 0, in: zone)
            let others = model.visibleAgenda(from: start, to: end).filter { $0.category != .school }
            let timed = others.filter { !$0.allDay && !$0.isDeadline }
            let banners = others.filter { $0.allDay || $0.isDeadline }
            let blocks = hiddenSchool ? [] : resolved.blocks.filter { !model.isHidden(course: $0.schoolClass?.courseID) }
            let things = (blocks.map(TimelineThing.block) + timed.map(TimelineThing.item)).sorted { ($0.start, $0.id) < ($1.start, $1.id) }
            let placements = DayTimeline.place(things.map { TimelineEntry(id: $0.id, start: $0.start, end: $0.end) }, on: day, zone: zone, minimumMinutes: 20)
            return DayColumn(day: day, resolved: resolved, things: things, banners: banners, placements: placements)
        }
    }

    private func visibleRange(_ columns: [DayColumn]) -> (start: Int, end: Int) {
        if fullDay { return (0, 24 * 60) }
        return DayTimeline.visibleRange(columns.flatMap(\.placements))
    }

    private func jump(_ proxy: ScrollViewProxy, _ columns: [DayColumn], _ range: (start: Int, end: Int), _ hh: CGFloat, _ height: CGFloat, animated: Bool) {
        let hasNow = columns.contains { DayTimeline.nowMinute(model.now, on: $0.day, zone: zone) != nil }
        // Today opens at the current time; any other day opens at its first entry (or the morning).
        let target = hasNow ? "now" : "first"
        let anchor: UnitPoint = .center
        if animated { withAnimation { proxy.scrollTo(target, anchor: anchor) } } else { proxy.scrollTo(target, anchor: anchor) }
    }

    // MARK: Headers

    private func dayHeader(_ column: DayColumn) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            StatusStrip(day: column.day, resolved: column.resolved)
            if column.resolved.state == .closed {
                headerNote(column.resolved.exceptionName.map { "No school: \($0)" } ?? "No school", "moon.zzz")
            } else if column.resolved.state == .none && model.hasTimetable {
                headerNote("No school", "moon.zzz")
            }
            if !column.banners.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(column.banners.prefix(3)) { AgendaRow(item: $0) }
                    if column.banners.count > 3 { Text("+\(column.banners.count - 3) more in Calendar").deskFont(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .empty(when: !model.hasTimetable && column.banners.isEmpty)
    }

    private func headerNote(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).deskFont(.callout).foregroundStyle(.secondary)
    }

    private func weekHeader(_ columns: [DayColumn]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Color.clear.frame(width: gutter, height: 1)
            ForEach(columns) { c in
                let today = c.day == model.schoolToday
                Button { model.scheduleDate = model.date(c.day); model.scheduleMode = .day } label: {
                    VStack(spacing: 2) {
                        HStack(spacing: 4) {
                            Text(model.date(c.day).formatted(.dateTime.weekday(.abbreviated))).deskFont(.caption, weight: .medium).foregroundStyle(today ? desk.accent : .secondary)
                            Text(model.date(c.day).formatted(.dateTime.day()))
                                .deskFont(.callout, weight: .semibold).foregroundStyle(today ? desk.onAccent : .primary)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(today ? desk.accent : Color.clear, in: Capsule())
                        }
                        Text(dayCaption(c)).deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        if !c.banners.isEmpty { Label("\(c.banners.count) due", systemImage: "flag").deskFont(.caption2).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(model.date(c.day).formatted(.dateTime.weekday(.wide).month().day())), \(dayCaption(c))")
                .help("Open this day")
            }
        }
        .padding(.top, 6).padding(.bottom, 4)
    }

    private func dayCaption(_ c: DayColumn) -> String {
        switch c.resolved.state {
        case .closed: return c.resolved.exceptionName ?? "No school"
        case .none: return model.hasTimetable ? "No school" : " "
        case .school: return c.resolved.label ?? " "
        }
    }

    // MARK: Grid

    private func grid(_ columns: [DayColumn], range: (start: Int, end: Int), width: CGFloat, hourHeight hh: CGFloat, minHeight: CGFloat) -> some View {
        let total = CGFloat(range.end - range.start) / 60 * hh
        let colWidth = max(40, (width - gutter - 8) / CGFloat(columns.count))
        func y(_ minute: Double) -> CGFloat { CGFloat(minute - Double(range.start)) / 60 * hh }
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: width, height: max(total + 8, minHeight)).id("top")
            let firstMinute = columns.flatMap(\.placements).map(\.startMinute).min() ?? 8 * 60
            Color.clear.frame(width: 1, height: 300).padding(.top, max(0, y(Double(max(range.start, firstMinute - 45))))).id("first")
            if let m = columns.compactMap({ DayTimeline.nowMinute(model.now, on: $0.day, zone: zone) }).first {
                Color.clear.frame(width: 1, height: 300).padding(.top, max(0, y(min(max(m, Double(range.start)), Double(range.end))) - 150)).id("now")
            }
            // Hour lines and labels.
            ForEach(Array(stride(from: range.start, through: range.end, by: 60)), id: \.self) { minute in
                Rectangle().fill(Color.primary.opacity(0.10)).frame(width: width - gutter, height: 1)
                    .offset(x: gutter, y: y(Double(minute)) + 4)
                if minute < range.end || range.end == 24 * 60 {
                    Text(hourLabel(minute)).deskFont(.caption2).foregroundStyle(.secondary).monospacedDigit()
                        .frame(width: gutter - 8, alignment: .trailing)
                        .offset(x: 0, y: y(Double(minute)) - 2)
                }
            }
            ForEach(Array(columns.enumerated()), id: \.element.id) { i, c in
                let x = gutter + CGFloat(i) * colWidth
                column(c, x: x, width: colWidth, range: range, hourHeight: hh, y: y, total: total)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func quickView(_ q: QuickBlock, x: CGFloat, width: CGFloat, hourHeight hh: CGFloat, y: (Double) -> CGFloat) -> some View {
        let top: CGFloat = y(Double(q.startMinute)) + 5
        let height: CGFloat = max(CGFloat(q.endMinute - q.startMinute) / 60 * hh - 1.5, 8)
        let label: String = "New · " + clock(q.startMinute) + "–" + clock(q.endMinute)
        let open = Binding<Bool>(get: { quickOpen }, set: { isOpen in
            quickOpen = isOpen
            if !isOpen { quick = nil }
        })
        RoundedRectangle(cornerRadius: 6).fill(desk.accent.opacity(0.25))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(desk.accent, lineWidth: 1.5))
            .overlay(alignment: .topLeading) {
                Text(label).deskFont(.caption, weight: .semibold).foregroundStyle(desk.accent).padding(6)
            }
            .overlay(alignment: .center) {
                // Anchored mid-block so the form has room on either side and is never pushed off-screen.
                Color.clear.frame(width: 24, height: min(height, 40))
                    .popover(isPresented: open, arrowEdge: .trailing) {
                        QuickAddForm(block: q, zone: zone) { quickOpen = false; quick = nil }
                    }
            }
            .frame(width: width - 8, height: height)
            .offset(x: x + 4, y: top)
            .allowsHitTesting(false)
    }

    private func clock(_ minute: Int) -> String {
        let h = minute / 60 % 24, m = minute % 60
        return String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "AM" : "PM")
    }
    private func hourLabel(_ minute: Int) -> String {
        let h = minute / 60 % 24
        return Calendar.current.date(from: DateComponents(hour: h))!.formatted(.dateTime.hour())
    }

    @ViewBuilder
    private func column(_ c: DayColumn, x: CGFloat, width: CGFloat, range: (start: Int, end: Int), hourHeight hh: CGFloat, y: @escaping (Double) -> CGFloat, total: CGFloat) -> some View {
        let school = c.resolved.state == .school
        let today = c.day == model.schoolToday
        let nextBlock = nextBlockID(c)
        // Background: days without school are quieter, today is slightly tinted.
        Rectangle()
            .fill(today ? desk.accent.opacity(0.05) : (school || !model.hasTimetable ? Color.clear : Color.primary.opacity(0.035)))
            .frame(width: width, height: total + 8).offset(x: x, y: 0)
            .contentShape(Rectangle())
            // Press to put down a block (an hour by default), drag to stretch it, let go to fill in the details.
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                func minute(_ yy: CGFloat) -> Int { Int((Double(yy - 4) / Double(hh)) * 60) + range.start }
                let start = max(0, min(24 * 60 - 15, minute(v.startLocation.y) / 15 * 15))
                var end = min(24 * 60, start + 60)
                if abs(v.translation.height) > 6 { end = max(start + 15, min(24 * 60, (minute(v.location.y) + 14) / 15 * 15)) }
                quick = QuickBlock(day: c.day, startMinute: start, endMinute: end)
                quickOpen = false
            }.onEnded { _ in if quick != nil { quickOpen = true } })
            .contextMenu { DayActions(day: c.day) }
        if let q = quick, q.day == c.day {
            quickView(q, x: x, width: width, hourHeight: hh, y: y)
        }
        if columnsSeparator { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1, height: total + 8).offset(x: x, y: 0) }
        ForEach(c.placements) { p in
            if let thing = c.things.first(where: { $0.id == p.id }) {
                let laneWidth = (width - 6) / CGFloat(p.laneCount)
                let top = y(Double(p.startMinute)) + 5
                let height = max(CGFloat(p.minutes) / 60 * hh - 1.5, 6)
                TimelineEntryView(thing: thing, height: height, width: laneWidth - 2,
                                  isNow: isLive(thing), isNext: thing.id == nextBlock, continuesBefore: p.continuesFromBefore, continuesAfter: p.continuesAfter)
                    .frame(width: laneWidth - 2, height: height)
                    .offset(x: x + 3 + CGFloat(p.lane) * laneWidth, y: top)
            }
        }
        if let m = DayTimeline.nowMinute(model.now, on: c.day, zone: zone), Double(range.start) <= m, m <= Double(range.end) {
            nowLine(x: x, width: width, y: y(m) + 4, today: true)
        }
    }

    private var columnsSeparator: Bool { week }

    private func nowLine(x: CGFloat, width: CGFloat, y: CGFloat, today: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(desk.danger).frame(width: width, height: 1.5).offset(x: x, y: y)
            Circle().fill(desk.danger).frame(width: 8, height: 8).offset(x: x - 4, y: y - 3)
            Text(model.schoolTime(model.now)).deskFont(size: 9, weight: .bold).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 3).padding(.vertical, 1).background(desk.danger, in: RoundedRectangle(cornerRadius: 3))
                .offset(x: x - gutter + 2, y: y - 7)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func isLive(_ thing: TimelineThing) -> Bool {
        thing.start <= model.now && model.now < thing.end
    }

    /// The next real entry today, so it can be marked on the timeline.
    private func nextBlockID(_ c: DayColumn) -> String? {
        guard c.day == model.schoolToday else { return nil }
        let status = ScheduleStatus.make(day: c.resolved, now: model.now, zone: zone, hasTimetable: true)
        return status.next?.id
    }
}

private extension View {
    @ViewBuilder func empty(when hide: Bool) -> some View { if hide { EmptyView() } else { self } }
}

// MARK: One entry

private struct TimelineEntryView: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var thing: TimelineThing
    var height: CGFloat
    var width: CGFloat
    var isNow: Bool
    var isNext: Bool
    var continuesBefore: Bool
    var continuesAfter: Bool

    var body: some View {
        let style = Style(thing, model)
        let color = Color(hex: style.colorHex)
        let fill = scheme == .dark ? 0.30 : 0.20
        let roomy = height >= 44, medium = height >= 28
        VStack(alignment: .leading, spacing: 1) {
            if medium || !style.time.isEmpty && height >= 16 {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let icon = style.icon, medium { Image(systemName: icon).deskFont(size: 9).foregroundStyle(.secondary) }
                    Text(style.title).font(.system(size: roomy ? 12.5 : 11.5, weight: .semibold)).lineLimit(1).strikethrough(style.struck)
                    if !medium { Text(style.shortTime).deskFont(size: 10).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer(minLength: 0)
                    if isNow { Text("NOW").deskFont(size: 8, weight: .heavy).foregroundStyle(desk.onAccent).padding(.horizontal, 3).background(desk.accent, in: Capsule()) }
                    else if isNext && medium { Text("NEXT").deskFont(size: 8, weight: .bold).foregroundStyle(.secondary).padding(.horizontal, 3).overlay(Capsule().strokeBorder(Color.secondary.opacity(0.6))) }
                }
            } else {
                Text(style.title).deskFont(size: 10, weight: .semibold).lineLimit(1)
            }
            if medium {
                Text(style.detail(roomy: roomy, width: width)).deskFont(size: 10.5).foregroundStyle(.secondary).lineLimit(1)
            }
            if roomy, let extra = style.location, height >= 62 {
                Label(extra, systemImage: "mappin").deskFont(size: 10).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7).padding(.vertical, height >= 20 ? 3 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(background(color: color, fill: fill, style: style))
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(color.opacity(style.quiet ? 0.5 : 1)).frame(width: 3.5).padding(.vertical, 1) }
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(border(color: color, style: style), style: StrokeStyle(lineWidth: isNow ? 2 : 1, dash: style.dashed && !isNow ? [4, 3] : [])))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .opacity(style.struck ? 0.6 : 1)
        .contentShape(Rectangle())
        .rowAction { open() }
        .contextMenu {
            switch thing {
            case .block(let b): DayActions(day: b.date, block: b)
            case .item(let i): Button("Open") { model.open(i) }
            }
        }
        .help(style.help)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(style.help + (isNow ? ", now" : isNext ? ", next" : ""))
        .accessibilityAddTraits(.isButton)
    }

    private func background(color: Color, fill: Double, style: Style) -> some View {
        ZStack {
            if style.personal { Color(nsColor: .textBackgroundColor).opacity(scheme == .dark ? 0.35 : 0.9) }
            color.opacity(style.quiet ? 0.07 : (style.personal ? 0.10 : (style.custom ? fill * 0.55 : fill)) + (isNow ? 0.10 : 0))
        }
    }

    private func border(color: Color, style: Style) -> Color {
        if isNow { return desk.accent }
        return color.opacity(style.custom || style.personal ? 0.75 : (style.quiet ? 0.35 : 0.0))
    }

    private func open() {
        switch thing {
        case .block(let b): model.editor = .classBlock(b)
        case .item(let i): model.open(i)
        }
    }

    /// How an entry reads: class blocks are filled, your own entries (Lunch, Community Time) are outlined,
    /// personal events sit on a plain card, and breaks and free time are faint.
    private struct Style {
        var title: String
        var period: String?
        var periodName: String?
        var times: String
        var shortTime: String
        var colorHex: String
        var room: String?
        var icon: String?
        var quiet = false
        var custom = false
        var personal = false
        var dashed = false
        var struck = false
        var location: String? { room?.isEmpty == false ? room : nil }
        var time: String { times }

        @MainActor init(_ thing: TimelineThing, _ model: AppModel) {
            switch thing {
            case .block(let b):
                title = b.title
                // "Period 3" reads as P3; named periods keep their name.
                periodName = b.isClass ? b.periodName : nil
                period = b.periodName.map { $0.hasPrefix("Period ") ? "P" + $0.dropFirst(7) : $0 }
                times = "\(model.schoolTime(b.start))–\(model.schoolTime(b.end))"
                shortTime = model.schoolTime(b.start)
                colorHex = b.colorHex
                room = b.room
                let kind = b.block.kind
                quiet = [.free, .passing, .breakTime].contains(kind)
                custom = !b.isClass && !quiet
                dashed = custom || quiet
                icon = kind == .lunch ? "fork.knife" : (custom ? "circle.dotted" : nil)
            case .item(let i):
                title = i.title
                // The axis is the school's clock, so everything on it is labelled with that clock.
                times = "\(model.schoolTime(i.start))–\(model.schoolTime(i.end))"
                shortTime = model.schoolTime(i.start)
                colorHex = i.colorHex
                personal = true
                struck = i.completed
                icon = i.icon
                subtitle = i.subtitle
            }
        }
        var subtitle: String?

        func detail(roomy: Bool, width: CGFloat) -> String {
            var parts: [String] = []
            if let period, width > 90 { parts.append(period) }
            parts.append(width > 120 || !roomy ? times : shortTime)
            if roomy, let location, width > 150 { parts.append(location) }
            if let subtitle, personal, width > 150, !subtitle.isEmpty { parts.append(subtitle) }
            return parts.joined(separator: " · ")
        }
        var help: String { [title, periodName, times, location].compactMap { $0 }.joined(separator: ", ") }
    }
}

// MARK: Current and next

/// One quiet line that says what is on and what is next, using only facts from the clock and the timetable.
struct StatusStrip: View {
    @Environment(AppModel.self) private var model
    var day: LocalDate
    var resolved: ResolvedDay

    var body: some View {
        let status = ScheduleStatus.make(day: resolved, now: model.now, zone: model.schoolZone, hasTimetable: model.hasTimetable,
                                         upcoming: model.hasTimetable ? model.firstBlock(after: day) : nil)
        if let line = lines(status) {
            HStack(spacing: 10) {
                if let color = line.color { RoundedRectangle(cornerRadius: 2).fill(Color(hex: color)).frame(width: 4, height: 30) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(line.primary).deskFont(.callout, weight: .semibold)
                    if let secondary = line.secondary { Text(secondary).deskFont(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private struct Line { var primary: String; var secondary: String?; var color: String? }

    private func lines(_ s: ScheduleStatus) -> Line? {
        switch s.phase {
        case .notToday, .noTimetable: return nil
        case .closed(let name): return Line(primary: name.map { "No school today · \($0)" } ?? "No school today", secondary: upcoming(s), color: nil)
        case .noSchool: return Line(primary: "No school today", secondary: upcoming(s), color: nil)
        case .nothingScheduled: return Line(primary: "Nothing is scheduled today", secondary: nil, color: nil)
        case .beforeSchool:
            guard let n = s.next else { return nil }
            return Line(primary: "School starts at \(model.schoolTime(n.start)) · \(away(s.minutesUntilNext))", secondary: "First: \(describe(n))", color: n.colorHex)
        case .inEntry:
            guard let c = s.current else { return nil }
            var second = s.next.map { "Next: \(describe($0)) at \(model.schoolTime($0.start))" }
            if s.next == nil { second = "Last of the day" }
            return Line(primary: "\(describe(c)) · \(minutes(s.minutesLeft)) left", secondary: second, color: c.colorHex)
        case .between:
            guard let n = s.next else { return nil }
            return Line(primary: "Next: \(describe(n)) at \(model.schoolTime(n.start)) · \(away(s.minutesUntilNext))", secondary: nil, color: n.colorHex)
        case .afterSchool:
            return Line(primary: "School is over for today", secondary: upcoming(s), color: nil)
        }
    }

    private func upcoming(_ s: ScheduleStatus) -> String? {
        guard let u = s.upcoming else { return nil }
        let when = u.date == model.schoolToday.adding(days: 1) ? "Tomorrow"
            : model.date(u.date).formatted(model.schoolToday.days(until: u.date) < 7 ? .dateTime.weekday(.wide) : .dateTime.weekday(.wide).month(.abbreviated).day()) // Past a week the weekday alone names the wrong one.
        return "Next: \(when), \(describe(u)) at \(model.schoolTime(u.start))"
    }

    private func describe(_ b: ResolvedBlock) -> String {
        if let p = b.periodName, b.isClass { return "\(b.title) (\(p))" }
        return b.title
    }

    private func minutes(_ m: Int?) -> String {
        guard let m else { return "" }
        return m < 60 ? "\(m) min" : (m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min")
    }
    private func away(_ m: Int?) -> String { "in \(minutes(m))" }
}
