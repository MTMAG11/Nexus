import SwiftUI
import NexusCore

/// The month, with the chosen day listed beside it (below it in a narrow window). One click chooses a day, two open it.
struct MonthView: View {
    @Environment(AppModel.self) private var model
    var wide: Bool

    var body: some View {
        let days = CalendarDays.month(model.calendarDay, weekStart: Calendar.current.firstWeekday == 2 ? 2 : 1)
        // The school day is the same most days, so the month leaves classes to the day beside it.
        let all = model.visibleAgenda(from: days[0], through: days[days.count - 1])
        let byDay = grouped(all.filter { $0.category != .school }, days)
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            MonthGrid(days: days, items: byDay)
            Divider()
            DayList(day: model.calendarDay, items: all.filter { model.days(of: $0).contains(model.calendarDay) })
                .frame(width: wide ? 250 : nil, height: wide ? nil : 170)
        }
    }

    private func grouped(_ items: [AgendaItem], _ days: [LocalDate]) -> [LocalDate: [AgendaItem]] {
        var out: [LocalDate: [AgendaItem]] = [:]
        for item in items {
            let span = model.days(of: item)
            var d = max(span.lowerBound, days[0])
            while d <= min(span.upperBound, days[days.count - 1]) { out[d, default: []].append(item); d = d.adding(days: 1) }
        }
        // What covers days first, then what is due, then what happens, each by time.
        func rank(_ i: AgendaItem) -> Int { i.allDay && !i.isDeadline ? 0 : i.isDeadline ? 1 : 2 }
        return out.mapValues { $0.sorted { (rank($0), $0.start, $0.title) < (rank($1), $1.start, $1.title) } }
    }
}

private struct MonthGrid: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var days: [LocalDate]
    var items: [LocalDate: [AgendaItem]]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { d in
                    Text(model.date(d).formatted(.dateTime.weekday(.abbreviated))).deskFont(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4).accessibilityHidden(true)
            GeometryReader { geo in
                let weeks = days.count / 7, height = geo.size.height / CGFloat(weeks), room = max(1, Int((height - 28) / 20))
                VStack(spacing: 0) {
                    ForEach(0..<weeks, id: \.self) { w in
                        HStack(spacing: 0) {
                            ForEach(days[(w * 7)..<(w * 7 + 7)], id: \.self) { day in cell(day, room: room).frame(maxWidth: .infinity).frame(height: height) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private func cell(_ day: LocalDate, room: Int) -> some View {
        let mine = items[day] ?? [], shown = mine.prefix(mine.count > room ? max(0, room - 1) : room)
        let today = day == model.calendarToday, inMonth = day.month == model.calendarDay.month, chosen = day == model.calendarDay
        let resolved = model.resolved(day)
        // Typed and named one by one: as one expression this is more than an older compiler will work out.
        let ink: Color = today ? desk.onAccent : inMonth ? Color.primary : Color.secondary, pill: Color = today ? desk.accent : Color.clear
        let ground: Color = chosen ? desk.accent.opacity(0.10) : inMonth ? Color.clear : Color.primary.opacity(0.03)
        let edge: Color = chosen ? desk.accent.opacity(0.7) : Color.primary.opacity(0.08), edgeWidth: CGFloat = chosen ? 1.5 : 0.5
        let name: String = model.date(day).formatted(.dateTime.weekday(.wide).month().day()), label: String = "\(name), \(mine.count) item\(mine.count == 1 ? "" : "s")"
        let face = VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("\(day.day)").deskFont(.callout, weight: today || chosen ? .bold : nil).monospacedDigit()
                    .foregroundStyle(ink)
                    .frame(width: 24, height: 22).background(pill, in: Capsule())
                if resolved.state == .closed { Text(resolved.exceptionName ?? "No school").deskFont(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            ForEach(shown) { item in
                if model.isMovable(item) { ItemChip(item: item, showTime: false, day: day).draggable(item.id) } else { ItemChip(item: item, showTime: false, day: day) }
            }
            if mine.count > shown.count { Text("+\(mine.count - shown.count) more").deskFont(.caption2).foregroundStyle(.secondary).padding(.leading, 5) }
            Spacer(minLength: 0)
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ground)
        .overlay(Rectangle().strokeBorder(edge, lineWidth: edgeWidth))
        return face
        .contentShape(Rectangle()).clipped()
        .onTapGesture(count: 2) { model.calendarDay = day; model.calendarMode = .day }
        .simultaneousGesture(TapGesture().onEnded { model.calendarDay = day })
        .contextMenu { Button("New Event") { model.newEvent(on: day) }; Button("Open Day") { model.calendarDay = day; model.calendarMode = .day } }
        .dropDestination(for: String.self) { ids, _ in
            guard let item = items.values.lazy.flatMap({ $0 }).first(where: { $0.id == ids.first }) else { return false }
            model.shift(item, days: model.days(of: item).lowerBound.days(until: day))
            return true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Everything on one day, in order, with its times.
private struct DayList: View {
    @Environment(AppModel.self) private var model
    var day: LocalDate
    var items: [AgendaItem]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Button { model.calendarMode = .day } label: { Text(model.date(day).formatted(.dateTime.weekday(.wide).day())).deskFont(.headline) }
                        .buttonStyle(.plain).help("Open this day")
                    Spacer()
                    Button { model.newEvent(on: day) } label: { Image(systemName: "plus") }.buttonStyle(.borderless).help("New event on this day").accessibilityLabel("New event on this day")
                }
                DayLines(day: day, items: items)
                if items.isEmpty { Text("Nothing on this day").deskFont(.callout).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
    }
}

/// One day's things as lines: the school day as one, then all day, due and timed.
struct DayLines: View {
    @Environment(AppModel.self) private var model
    var day: LocalDate
    var items: [AgendaItem]

    var body: some View {
        let classes = items.filter { $0.category == .school }
        let rest = items.filter { $0.category != .school }.sorted { ($0.allDay ? 0 : 1, $0.start, $0.title) < ($1.allDay ? 0 : 1, $1.start, $1.title) }
        ForEach(rest.filter(\.allDay)) { line($0) }
        if let first = classes.map(\.start).min(), let last = classes.map(\.end).max() {
            HStack(spacing: 8) {
                time("\(model.calendarTime(first))")
                Text("School until \(model.calendarTime(last))").deskFont(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .rowAction { model.calendarDay = day; model.calendarMode = .day }
        }
        ForEach(rest.filter { !$0.allDay }) { line($0) }
    }

    private func line(_ item: AgendaItem) -> some View {
        HStack(spacing: 8) {
            time(item.allDay ? (item.isDeadline ? "Due" : "All day") : model.days(of: item).lowerBound < day ? (model.days(of: item).upperBound > day ? "All day" : "–" + model.calendarTime(item.end)) : model.calendarTime(item.start))
            ItemChip(item: item, showTime: false, day: day)
        }
    }
    private func time(_ text: String) -> some View {
        Text(text).deskFont(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).frame(width: 62, alignment: .trailing)
    }
}

/// The days ahead that have something on them.
struct AgendaList: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    static let length = 21

    var body: some View {
        let first = model.calendarDay, last = first.adding(days: Self.length - 1), items = model.visibleAgenda(from: first, through: last)
        let days = (0..<Self.length).map { first.adding(days: $0) }.compactMap { d -> (LocalDate, [AgendaItem])? in
            let mine = items.filter { model.days(of: $0).contains(d) }
            return mine.isEmpty ? nil : (d, mine)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if days.isEmpty {
                    ContentUnavailableView("Nothing planned", systemImage: "calendar", description: Text("These three weeks are clear."))
                        .frame(maxWidth: .infinity).padding(.top, 40)
                }
                ForEach(days, id: \.0) { day, mine in
                    HStack(alignment: .top, spacing: 16) {
                        Button { model.calendarDay = day; model.calendarMode = .day } label: { date(day) }.buttonStyle(.plain).help("Open this day")
                        VStack(alignment: .leading, spacing: 5) { DayLines(day: day, items: mine) }.frame(maxWidth: 720, alignment: .leading)
                    }
                    .padding(.vertical, 12)
                    Divider()
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private func date(_ day: LocalDate) -> some View {
        let today = day == model.calendarToday
        return VStack(alignment: .leading, spacing: 0) {
            Text(today ? "Today" : day == model.calendarToday.adding(days: 1) ? "Tomorrow" : model.date(day).formatted(.dateTime.weekday(.wide)))
                .deskFont(.headline).foregroundStyle(today ? desk.accent : .primary)
            Text(model.date(day).formatted(.dateTime.month(.abbreviated).day())).deskFont(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 92, alignment: .leading).contentShape(Rectangle())
    }
}
