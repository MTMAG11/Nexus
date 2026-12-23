import SwiftUI
import NexusCore

/// Calendar: a day, a few days, a week, a month or a list, on the school's clock. Deadlines are hollow and fixed, the school day is
/// quiet and behind, and your own events are filled and can be dragged.
struct CalendarView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @State private var width: CGFloat = 1000
    @State private var drawn: DrawnEvent?

    /// A week needs room for its columns; without it, three days, then one.
    private var dayCount: Int {
        guard model.calendarMode == .week else { return 1 }
        let column = (width - TimeGrid.gutter) / 7
        return column >= 88 ? 7 : width >= 420 ? 3 : 1
    }
    private var days: [LocalDate] {
        CalendarDays.week(model.calendarDay, weekStart: Calendar.current.firstWeekday == 2 ? 2 : 1, count: dayCount)
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            header
            if let first = EventClock.unconfirmed(model.data).first { ClockQuestion(event: first) }
            // Day and week are one view, so changing between them keeps the hour you scrolled to.
            switch model.calendarMode {
            case .day, .week: TimeGrid(days: days, drawn: $drawn)
            case .month: MonthView(wide: width >= 820)
            case .agenda: AgendaList()
            }
        }
        .background(HorizontalSwipe { move($0) })
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .focusable().focusEffectDisabled().focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: [.down, .repeat], action: key)
        .confirmationDialog(model.repeatChange?.title ?? "", isPresented: Binding(get: { model.repeatChange != nil }, set: { if !$0 { model.repeatChange = nil } }), titleVisibility: .visible) {
            ForEach(RepeatScope.allCases, id: \.self) { scope in
                Button(scope.label, role: model.repeatChange?.destructive == true ? .destructive : nil) { model.repeatChange?.apply(scope); model.repeatChange = nil }
            }
            Button("Cancel", role: .cancel) { model.repeatChange = nil }
        }
    }

    private var header: some View {
        PageHeader(title: title) {
            // The widest set of controls that fits beside the title; nothing is ever pushed off the window.
            ViewThatFits(in: .horizontal) {
                controls(date: true, words: true)
                controls(date: true, words: false)
                controls(date: false, words: false)
                controls(date: false, words: false, small: true)
            }
        }
    }

    private func controls(date: Bool, words: Bool, small: Bool = false) -> some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            if let note = model.zoneNote {
                Picker("Clock", selection: $model.calendarLocal) {
                    Text("School time").tag(false)
                    Text("Local time").tag(true)
                }
                .labelsHidden().fixedSize()
                .help("The school is on \(name(note.school)), this Mac on \(name(note.device))")
            }
            let modes = Picker("View", selection: $model.calendarMode) { ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue) } }.labelsHidden().fixedSize()
            if small { modes.pickerStyle(.menu) } else { modes.pickerStyle(.segmented) }
            HStack(spacing: 2) {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut("[", modifiers: .command)
                    .help("Previous (⌘[)").accessibilityLabel("Previous")
                Button("Today") { model.calendarDay = model.calendarToday }.keyboardShortcut("t", modifiers: .command).fixedSize().help("Go to today (T)")
                Button { move(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut("]", modifiers: .command)
                    .help("Next (⌘])").accessibilityLabel("Next")
            }
            if date { DatePicker("Go to", selection: $model.calendarDate, displayedComponents: .date).labelsHidden().fixedSize() }
            if small { CategoryFilter().labelStyle(.iconOnly) } else { CategoryFilter() }
            Button { model.showPlanning = true } label: { Label("Planning", systemImage: "chart.bar.xaxis").labelStyle(.iconOnly) }.help("Estimates, work sessions and workload")
            Button { model.newEvent(on: model.calendarDay) } label: {
                if words { Label("New Event", systemImage: "plus") } else { Label("New Event", systemImage: "plus").labelStyle(.iconOnly) }
            }
            .buttonStyle(.borderedProminent).fixedSize().help("New event (N)")
        }
    }

    private func name(_ zone: TimeZone) -> String { zone.localizedName(for: .shortGeneric, locale: .current) ?? zone.identifier }

    private var title: String {
        func text(_ d: LocalDate, _ style: Date.FormatStyle) -> String { model.date(d).formatted(style) }
        let plain = Date.FormatStyle.dateTime
        func range(_ a: LocalDate, _ b: LocalDate) -> String {
            let end = a.month == b.month && a.year == b.year ? "\(b.day)" : text(b, plain.month(.abbreviated).day())
            return "\(text(a, plain.month(.abbreviated).day())) – \(end)"
        }
        switch model.calendarMode {
        case .day: return text(model.calendarDay, width >= 1100 ? plain.weekday(.wide).month(.wide).day() : plain.weekday(.abbreviated).month(.abbreviated).day())
        case .week: return days.count == 1 ? text(days[0], plain.weekday(.abbreviated).month(.abbreviated).day()) : range(days[0], days[days.count - 1])
        case .month: return text(model.calendarDay, width >= 1100 ? plain.month(.wide).year() : plain.month(.abbreviated).year())
        case .agenda: return range(model.calendarDay, model.calendarDay.adding(days: AgendaList.length - 1))
        }
    }

    private func move(_ direction: Int) {
        drawn = nil
        switch model.calendarMode {
        case .day: model.calendarDay = model.calendarDay.adding(days: direction)
        case .week: model.calendarDay = model.calendarDay.adding(days: direction * days.count)
        case .month: model.calendarDay = model.calendarDay.adding(months: direction)
        case .agenda: model.calendarDay = model.calendarDay.adding(days: direction * AgendaList.length)
        }
    }

    /// T today, arrows move, D W M A change the view, N new, Return opens the day.
    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .option, .control]) else { return .ignored }
        switch press.key {
        case .leftArrow: model.calendarDay = model.calendarDay.adding(days: -1)
        case .rightArrow: model.calendarDay = model.calendarDay.adding(days: 1)
        case .upArrow where model.calendarMode == .month: model.calendarDay = model.calendarDay.adding(days: -7)
        case .downArrow where model.calendarMode == .month: model.calendarDay = model.calendarDay.adding(days: 7)
        case .return where model.calendarMode == .month: model.calendarMode = .day
        default:
            switch press.characters.lowercased() {
            case "t": model.calendarDay = model.calendarToday
            case "d": model.calendarMode = .day
            case "w": model.calendarMode = .week
            case "m": model.calendarMode = .month
            case "a": model.calendarMode = .agenda
            case "n": model.newEvent(on: model.calendarDay)
            default: return .ignored
            }
        }
        return .handled
    }
}

/// Asked once, only when events from an older version were read on a clock that is not the school's: both readings, side by side.
private struct ClockQuestion: View {
    @Environment(AppModel.self) private var model
    var event: EventItem

    var body: some View {
        let others = EventClock.unconfirmed(model.data).count - 1
        if let now = event.wall?.start, let other = EventClock.alternative(event, school: model.schoolZone)?.start {
            HStack(spacing: 10) {
                Image(systemName: "clock.badge.questionmark").foregroundStyle(.secondary)
                Text("When is “\(event.title)”\(others > 0 ? " (and \(others) more)" : "")?").deskFont(.callout, weight: .semibold)
                Spacer(minLength: 8)
                Button(label(now, other)) { answer(true) }
                Button(label(other, now)) { answer(false) }
            }
            .help("It was added before Nexus kept the school's time with events, so it could be either.")
            .padding(10).background(Theme.warm.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
    }

    private func label(_ t: WallTime, _ other: WallTime) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        if t.day != other.day { style = style.weekday(.abbreviated).month(.abbreviated).day() }
        style.timeZone = .gmt
        return t.instant(in: .gmt).formatted(style)
    }
    private func answer(_ asShown: Bool) { model.perform("Set Event Times") { EventClock.confirm(asShown: asShown, in: &$0) } }
}
