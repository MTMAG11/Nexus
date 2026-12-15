import SwiftUI
import NexusCore

/// The structure of a day: classes, periods, lunch and breaks, with personal events beside them.
struct ScheduleView: View {
    @Environment(AppModel.self) private var model
    private var cal: Calendar { .current }

    var body: some View {
        @Bindable var model = model
        let day = model.localDate(model.scheduleDate)
        let resolved = model.resolved(day)
        VStack(spacing: 0) {
            PageHeader(title: title(for: model.scheduleDate), subtitle: subtitle(day, resolved)) {
                Picker("View", selection: $model.scheduleMode) { ForEach(ScheduleMode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                HStack(spacing: 2) {
                    Button { move(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut("[", modifiers: .command).accessibilityLabel("Previous")
                    Button("Today") { model.goToSchoolToday() }.keyboardShortcut("t", modifiers: .command)
                    Button { move(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut("]", modifiers: .command).accessibilityLabel("Next")
                }
                DatePicker("Go to", selection: $model.scheduleDate, displayedComponents: .date).labelsHidden()
                CategoryFilter()
                dayMenu(day, resolved)
                Button { model.editor = .newEvent(model.scheduleDate) } label: { Label("New Event", systemImage: "plus") }.buttonStyle(.borderedProminent)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !model.hasTimetable { setupCard }
                    switch model.scheduleMode {
                    case .day: ScheduleDay(day: day, showNow: true)
                    case .week: weekGrid
                    }
                }
                .padding(24)
                .frame(maxWidth: model.scheduleMode == .week ? 1300 : 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func title(for date: Date) -> String {
        model.scheduleMode == .day ? date.formatted(.dateTime.weekday(.wide).month(.wide).day())
            : "Week of \(weekStart.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private func subtitle(_ day: LocalDate, _ resolved: ResolvedDay) -> String {
        guard model.scheduleMode == .day else { return "" }
        switch resolved.state {
        case .school: return [resolved.label, "\(resolved.blocks.filter(\.isClass).count) classes"].compactMap { $0 }.joined(separator: " · ")
        case .closed: return resolved.exceptionName.map { "No school · \($0)" } ?? "No school"
        case .none: return model.hasTimetable ? "No school" : ""
        }
    }

    private var weekStart: Date {
        let c = Calendar.current
        return c.dateInterval(of: .weekOfYear, for: model.scheduleDate)?.start ?? model.scheduleDate
    }

    private func move(_ direction: Int) {
        let unit: Calendar.Component = model.scheduleMode == .day ? .day : .weekOfYear
        model.scheduleDate = cal.date(byAdding: unit, value: direction, to: model.scheduleDate) ?? model.scheduleDate
    }

    private var setupCard: some View {
        Card(title: "Your school timetable", tint: Theme.moss) {
            Hint("Add your periods, classes and how your school's days rotate, and Schedule shows what is on, what is next and which day it is. You can also use Schedule just for your own events.")
            Button(model.setupPlan == nil ? "Set Up Timetable…" : "Continue Setting Up…") { model.timetableSheet = .setup }.buttonStyle(.borderedProminent)
            if model.setupPlan != nil { Hint("Your earlier setup is saved. Pick up where you left off.") }
        }
    }

    private var weekGrid: some View {
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: weekStart)! }
        return HStack(alignment: .top, spacing: 10) {
            ForEach(days, id: \.self) { date in
                let day = model.localDate(date)
                VStack(alignment: .leading, spacing: 6) {
                    Button { model.scheduleDate = date; model.scheduleMode = .day } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(date.formatted(.dateTime.weekday(.abbreviated).day())).font(.callout.weight(.semibold))
                                .foregroundStyle(day == model.schoolToday ? Theme.accent : .primary)
                            if let label = model.resolved(day).label { Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                    }.buttonStyle(.plain)
                    ScheduleDay(day: day, compact: true)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private func dayMenu(_ day: LocalDate, _ resolved: ResolvedDay) -> some View {
        Menu { DayActions(day: day) } label: { Label("Edit Day", systemImage: "slider.horizontal.3") }
            .fixedSize()
            .help("Change this date, every date like it, or the whole timetable")
    }
}

/// Everything you can change about a day, grouped by how far the change reaches. Used by the Edit Day menu,
/// by right-clicking a day or a class, and from a class's detail.
struct DayActions: View {
    @Environment(AppModel.self) private var model
    var day: LocalDate
    /// Closes the window this is shown in before opening a dialog.
    var dismissFirst: (() -> Void)?

    private func open(_ sheet: TimetableSheet) {
        dismissFirst?()
        DispatchQueue.main.async { model.timetableSheet = sheet }
    }

    var body: some View {
        let resolved = model.resolved(day)
        if let t = model.timetable(on: day) {
            SwiftUI.Section("Only \(model.date(day).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))") {
                if resolved.state == .school {
                    if resolved.templateID != nil { Button("Edit This Day's Schedule…") { dismissFirst?(); DispatchQueue.main.async { model.editDay(day, recurring: false) } } }
                    Button("Make a Custom Schedule for This Date") { dismissFirst?(); DispatchQueue.main.async { model.customizeDay(day) } }
                    Button("Use a Special Schedule…") { open(.special(day)) }
                    Button("Mark as No School…") { open(.removeDay(day)) }
                    if t.pattern == .rotation { Button("Change the Rotation Day…") { open(.correct(day)) } }
                } else {
                    Button("Hold School on This Day…") { open(.special(day)) }
                }
                ForEach(t.exceptions.filter { $0.covers(day) }) { e in
                    Button("Restore the Normal Schedule (remove “\(e.name)”)") {
                        dismissFirst?()
                        model.changeTimetable(on: day, "Remove Exception", announce: "Restored the usual schedule. Undo with ⌘Z.") { $0.removingException(e.id) }
                    }
                }
            }
            if let recurring = t.recurringTemplateID(on: day), resolved.state == .school {
                SwiftUI.Section("Every date like this") {
                    Button("Edit the Recurring \(recurringName(t, resolved)) Schedule…") { dismissFirst?(); DispatchQueue.main.async { model.editDay(day, recurring: true) } }
                    let uses = t.usages(of: recurring).count
                    if uses > 1 { Text("Shared by \(uses) days") }
                }
            }
            SwiftUI.Section("Whole timetable") {
                Button("Periods and Classes…") { open(.edit(t.id)) }
                Button("Edit Timetable…") { open(.edit(t.id)) }
                Button("Start a New Term…") { open(.newTerm(t.id)) }
                Button("Add Another Timetable…") { open(.setup) }
            }
        } else {
            Button("Set Up Timetable…") { open(.setup) }
        }
    }

    private func recurringName(_ t: Timetable, _ r: ResolvedDay) -> String {
        if t.pattern == .rotation, let i = r.rotationIndex, t.rotationDays.indices.contains(i) { return t.rotationDays[i].label }
        if t.pattern == .rotation { return t.rotationDays[min(max(0, t.rotationPosition(on: r.date)), t.rotationLength - 1)].label }
        return Calendar.current.weekdaySymbols[r.date.weekday - 1]
    }
}

/// The filter used by Calendar and Schedule alike.
struct CategoryFilter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Menu {
            ForEach(CalendarCategory.allCases, id: \.self) { c in
                Toggle(c.label, isOn: Binding(get: { !model.isHidden(c) }, set: { model.setHidden(c, !$0) }))
            }
        } label: {
            Label("Show", systemImage: model.data.preferences.hiddenCalendarCategories == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .fixedSize()
        .help("Choose what appears")
    }
}

/// One day: what is on now, then everything in time order.
struct ScheduleDay: View {
    @Environment(AppModel.self) private var model
    var day: LocalDate
    var showNow = false
    var compact = false

    var body: some View {
        let resolved = model.resolved(day)
        let zone = model.schoolZone
        let start = day.instant(minute: 0, in: zone), end = day.adding(days: 1).instant(minute: 0, in: zone)
        let hidden = Set(model.data.preferences.hiddenCalendarCategories ?? [])
        let others = model.visibleAgenda(from: start, to: end).filter { $0.category != .school }
        let timed = others.filter { !$0.allDay && !$0.isDeadline }
        let banners = others.filter { $0.allDay || $0.isDeadline }
        let blocks = hidden.contains(CalendarCategory.school.rawValue) ? [] : resolved.blocks
        let rows: [Row] = (blocks.map { Row.block($0) } + timed.map { Row.item($0) }).sorted { $0.start < $1.start }
        let now = model.now

        VStack(alignment: .leading, spacing: compact ? 4 : 10) {
            if resolved.state == .closed {
                Banner(text: resolved.exceptionName.map { "No school: \($0)" } ?? "No school", icon: "moon.zzz", compact: compact)
            } else if resolved.state == .none && model.hasTimetable && !compact {
                Banner(text: "No school", icon: "moon.zzz", compact: false)
            }
            if showNow && day == model.schoolToday { NowAndNext() }
            if !banners.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if !compact { Text("Due and all day").font(.caption).foregroundStyle(.secondary) }
                    ForEach(banners) { AgendaRow(item: $0) }
                }
            }
            ForEach(rows) { row in
                switch row {
                case .block(let b): BlockRow(block: b, now: now, compact: compact)
                case .item(let i): ItemRow(item: i, compact: compact)
                }
            }
            if rows.isEmpty && banners.isEmpty && resolved.state != .closed && !(resolved.state == .none && model.hasTimetable) {
                Hint(compact ? "—" : "Nothing scheduled.")
            }
        }
    }

    private enum Row: Identifiable {
        case block(ResolvedBlock), item(AgendaItem)
        var id: String { switch self { case .block(let b): return b.id; case .item(let i): return i.id } }
        var start: Date { switch self { case .block(let b): return b.start; case .item(let i): return i.start } }
    }
}

private struct Banner: View {
    var text: String
    var icon: String
    var compact: Bool
    var body: some View {
        Label(text, systemImage: icon).font(compact ? .caption : .callout).foregroundStyle(.secondary)
            .padding(compact ? 4 : 10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// The current class and the next one, from the real clock.
struct NowAndNext: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let snap = DaySnapshot.make(model.data, now: model.now, calendar: .current)
        if snap.current != nil || snap.next != nil {
            HStack(alignment: .top, spacing: 12) {
                if let c = snap.current {
                    tile("Now", c.title, "\(model.schoolTime(c.start))–\(model.schoolTime(c.end)) · \(snap.minutesLeft ?? 0) min left", Color(hex: c.colorHex))
                }
                if let n = snap.next {
                    let when = snap.nextIsToday ? (snap.minutesUntilNext.map { "in \($0 < 60 ? "\($0) min" : "\($0 / 60) h \($0 % 60) min")" } ?? "") : "\(Format.day(n.start)), \(model.schoolTime(n.start))"
                    tile("Next", n.title, [n.block.label == n.title ? nil : n.block.label, when].compactMap { $0 }.joined(separator: " · "), Color(hex: n.colorHex))
                }
            }
        }
    }
    private func tile(_ label: String, _ title: String, _ detail: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

struct BlockRow: View {
    @Environment(AppModel.self) private var model
    var block: ResolvedBlock
    var now: Date
    var compact = false

    var body: some View {
        let live = block.start <= now && now < block.end
        let quiet = [.free, .passing, .breakTime].contains(block.block.kind)
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: block.colorHex).opacity(quiet ? 0.35 : 1)).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(block.title).font(compact ? .caption.weight(.semibold) : .callout.weight(.medium)).foregroundStyle(quiet ? .secondary : .primary).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(compact ? 2 : 1)
            }
            Spacer(minLength: 0)
            if !compact { Text("\(block.block.minutes) min").font(.caption).foregroundStyle(.tertiary).monospacedDigit() }
        }
        .padding(.horizontal, 6).padding(.vertical, compact ? 3 : 6)
        .background(live ? Color(hex: block.colorHex).opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { model.editor = .classBlock(block) }
        .contextMenu { DayActions(day: block.date) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(block.title), \(model.schoolTime(block.start)) to \(model.schoolTime(block.end))" + (live ? ", now" : ""))
    }

    private var detail: String {
        let time = compact ? "\(model.schoolTime(block.start))" : "\(model.schoolTime(block.start))–\(model.schoolTime(block.end))"
        let label = block.block.label == block.title ? nil : block.block.label
        return [time, label, block.room.isEmpty ? nil : block.room].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    var item: AgendaItem
    var compact: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: item.colorHex)).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(compact ? .caption.weight(.semibold) : .callout.weight(.medium)).lineLimit(1).strikethrough(item.completed)
                Text("\(Format.time(item.start))–\(Format.time(item.end)) · \(item.subtitle)").font(.caption).foregroundStyle(.secondary).lineLimit(compact ? 2 : 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, compact ? 3 : 6)
        .contentShape(Rectangle())
        .onTapGesture { model.open(item) }
    }
}
