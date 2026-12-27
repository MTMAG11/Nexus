import SwiftUI
import NexusCore

// Today's centrepiece: the school day as a line you can read and touch, and the supporting pieces around it.

// MARK: Glass

extension View {
    /// Liquid Glass where the system has it, a material elsewhere. Used only on things that float above content.
    @ViewBuilder func deskGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        // Compiled only with an SDK that has Liquid Glass (Xcode 26, Swift 6.2); older toolchains, such as CI's, get the material.
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            self.glassEffect(deskGlassStyle(tint: tint, interactive: interactive), in: shape)
        } else {
            self.background(.regularMaterial, in: shape).overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
        }
        #else
        self.background(.regularMaterial, in: shape).overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
        #endif
    }
}

#if compiler(>=6.2)
@available(macOS 26, *)
private func deskGlassStyle(tint: Color?, interactive: Bool) -> Glass {
    var glass = Glass.regular
    if let tint { glass = glass.tint(tint.opacity(0.28)) }
    if interactive { glass = glass.interactive() }
    return glass
}
#endif

extension Color {
    /// Whether dark type reads better than light on this colour.
    static func isLight(hex: String) -> Bool {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard h.count == 6, let v = UInt64(h, radix: 16) else { return false }
        let r = Double((v >> 16) & 255) / 255, g = Double((v >> 8) & 255) / 255, b = Double(v & 255) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.62
    }
}

/// A section of a page without a box: a title, its rows, and room around it.
struct FeedSection<Content: View>: View {
    @Environment(\.desk) private var desk
    var title: String
    var count: Int?
    var tint: Color?
    /// False where the section already sits inside a panel.
    var framed = true
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if let tint { Circle().fill(tint).frame(width: 6, height: 6).offset(y: -1) }
                Text(title).font(desk.font(15, .semibold, heading: true))
                if let count, count > 0 { Text("\(count)").font(desk.font(13, .medium)).monospacedDigit().foregroundStyle(desk.muted) }
            }
            .padding(.bottom, 2)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A window skin sets its page in a strong colour; lists read on a window of their own, as everything else there does.
        .modifier(WindowPanel(on: framed && desk.style.panel == .window))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

struct WindowPanel: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View {
        if on { content.deskSurface(padding: 14) } else { content }
    }
}

// MARK: The Day Line

/// The school day as one line. Each class is a block in its course colour, as wide as it is long, named and timed;
/// what is over fades, what is on fills as it goes, and a pin marks the moment. Tap a block to read about it.
struct DayStrip: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var blocks: [ResolvedBlock]
    var now: Date
    var live: Bool
    @Binding var picked: String?

    private let gap: CGFloat = 4, height: CGFloat = 62

    private func choose(_ b: ResolvedBlock) { withAnimation(.snappy(duration: 0.25)) { picked = picked == b.id ? nil : b.id } }

    private func isQuiet(_ b: ResolvedBlock) -> Bool { [.free, .breakTime].contains(b.block.kind) }

    private func widths(_ total: CGFloat) -> [CGFloat] {
        let avail = max(0, total - gap * CGFloat(blocks.count - 1))
        let span = blocks.map { $0.end.timeIntervalSince($0.start) }.reduce(0, +)
        guard span > 0 else { return blocks.map { _ in 0 } }
        let mins = blocks.map { isQuiet($0) ? CGFloat(30) : CGFloat(66) }
        var w: [CGFloat] = blocks.map { avail * CGFloat($0.end.timeIntervalSince($0.start) / span) }
        // Short blocks keep a readable width; the long ones give it up.
        var deficit: CGFloat = 0, flexible: CGFloat = 0
        for i in w.indices { if w[i] < mins[i] { deficit += mins[i] - w[i]; w[i] = mins[i] } else { flexible += w[i] - mins[i] } }
        if deficit > 0, flexible > 0 { for i in w.indices where w[i] > mins[i] { w[i] -= deficit * (w[i] - mins[i]) / flexible } }
        return w
    }

    var body: some View {
        if let first = blocks.first?.start, let last = blocks.last?.end, last > first {
            VStack(spacing: 8) {
                GeometryReader { geo in
                    let w = widths(geo.size.width)
                    let xs = w.indices.map { i in w[..<i].reduce(0, +) + gap * CGFloat(i) }
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(blocks.enumerated()), id: \.element.id) { i, b in
                            Segment(block: b, now: now, width: w[i], height: height, quiet: isQuiet(b),
                                    selected: picked == b.id, time: model.schoolTime(b.start))
                                .offset(x: xs[i], y: 26)
                                .onTapGesture { choose(b) }
                                .accessibilityAction { choose(b) }
                        }
                        if live, let i = blocks.firstIndex(where: { $0.start <= now && now < $0.end }) {
                            let b = blocks[i]
                            let f = now.timeIntervalSince(b.start) / b.end.timeIntervalSince(b.start)
                            let x = xs[i] + w[i] * CGFloat(f)
                            Pin(label: model.schoolTime(now), height: height).offset(x: x - 1, y: 0)
                                .animation(.easeInOut(duration: 0.5), value: x)
                        }
                    }
                }
                .frame(height: height + 26)
                HStack {
                    Text(model.schoolTime(first)); Spacer(); Text(model.schoolTime(last))
                }
                .font(desk.font(11, .medium)).monospacedDigit().foregroundStyle(desk.muted)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("The school day, \(model.schoolTime(first)) to \(model.schoolTime(last))")
        }
    }

    /// The mark for now: a line through the block with the time floating above it.
    private struct Pin: View {
        @Environment(\.desk) private var desk
        var label: String
        var height: CGFloat
        var body: some View {
            ZStack(alignment: .top) {
                Capsule().fill(desk.text).frame(width: 2.5, height: height + 10)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .offset(y: 23)
                Text(label).deskFont(size: 11, weight: .semibold).monospacedDigit()
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .fixedSize()
                    .deskGlass(Capsule())
            }
            .frame(width: 2.5, height: height + 33, alignment: .top)
            .accessibilityHidden(true)
        }
    }

    private struct Segment: View {
        @Environment(\.desk) private var desk
        var block: ResolvedBlock
        var now: Date
        var width: CGFloat
        var height: CGFloat
        var quiet: Bool
        var selected: Bool
        var time: String
        @Environment(AppModel.self) private var model
        @State private var hover = false

        var body: some View {
            let past = block.end <= now, live = block.start <= now && now < block.end
            let c = Color(hex: block.colorHex)
            let shape = RoundedRectangle(cornerRadius: min(16, desk.cardRadius + 4), style: .continuous)
            Group {
                if quiet {
                    VStack(spacing: 4) {
                        Capsule().fill(desk.muted.opacity(past ? 0.25 : 0.45)).frame(width: 2, height: 26)
                        if width >= 44 { Text(block.title).deskFont(size: 10.5, weight: .medium).foregroundStyle(desk.muted).lineLimit(1) }
                    }
                    .frame(width: width, height: height)
                } else {
                    // Only the class that is on is full colour; the rest are quiet, with the course colour as a mark.
                    let dark = !(Color.isLight(hex: block.colorHex))
                    let ink: Color = live ? (dark ? .white : .black.opacity(0.78)) : (past ? desk.text.opacity(0.45) : desk.text.opacity(0.92))
                    let course = block.schoolClass?.courseID.flatMap { model.course($0) }
                    shape.fill(live
                               ? AnyShapeStyle(LinearGradient(colors: [c.opacity(0.92), c.opacity(0.74)], startPoint: .top, endPoint: .bottom))
                               : AnyShapeStyle(c.opacity(past ? 0.07 : 0.15)))
                        .overlay {
                            // The course's own picture: on the class that is on, and a hint of it when you point at another.
                            if let course, live || (hover && !past) {
                                CoverView(course: course, still: !live).clipShape(shape)
                                    .overlay { LinearGradient(colors: [.black.opacity(live ? 0.12 : 0.30), .black.opacity(live ? 0.62 : 0.55)], startPoint: .top, endPoint: .bottom).clipShape(shape) }
                                    .opacity(live ? 1 : 0.9)
                                    .transition(.opacity)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            VStack(alignment: .leading, spacing: 2) {
                                if !live { Capsule().fill(c.opacity(past ? 0.4 : 0.95)).frame(width: 16, height: 3).padding(.bottom, 3) }
                                Text(label).deskFont(size: 12.5, weight: .semibold).lineLimit(1).minimumScaleFactor(0.75)
                                if width >= 70 { Text(time).deskFont(size: 11, weight: .medium).monospacedDigit().opacity(0.75) }
                                Spacer(minLength: 0)
                                if live, width >= 90, let p = block.periodName { Text(p).deskFont(size: 10, weight: .medium).opacity(0.6).lineLimit(1) }
                            }
                            .foregroundStyle(hasArt(live: live, past: past) ? Color.white : ink)
                            .shadow(color: hasArt(live: live, past: past) ? .black.opacity(0.45) : .clear, radius: 2, y: 1)
                            .padding(.vertical, 10).padding(.horizontal, width < 80 ? 6 : 10)       // a short class needs its room for its name
                        }
                        .overlay { shape.strokeBorder(live ? .white.opacity(0.22) : c.opacity(past ? 0.10 : 0.28), lineWidth: 0.75) }
                        .overlay { if selected { shape.strokeBorder(desk.text.opacity(0.9), lineWidth: 2) } }
                        .overlay(alignment: .bottomTrailing) {
                            if past { Image(systemName: "checkmark").deskFont(size: 9, weight: .bold).foregroundStyle(desk.text.opacity(0.45)).padding(9) }
                        }
                        .shadow(color: c.opacity(live ? 0.38 : hover ? 0.22 : 0.0), radius: live ? 14 : 9, y: live ? 6 : 4)
                        .frame(width: width, height: height)
                        .scaleEffect(hover && !selected ? 1.025 : 1)
                        .animation(.snappy(duration: 0.18), value: hover)
                        .animation(.easeInOut(duration: 0.25), value: hover)
                }
            }
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .help("\(block.title), \(time)")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(block.title), \(time)\(live ? ", now" : past ? ", over" : "")")
            .accessibilityAddTraits(.isButton)
        }

        private func hasArt(live: Bool, past: Bool) -> Bool {
            guard let id = block.schoolClass?.courseID, model.course(id) != nil else { return false }
            return live || (hover && !past)
        }

        private var label: String {
            if width >= 84 { return block.title }
            if width >= 60 { return block.title.split(separator: " ").first.map(String.init) ?? block.title }
            return block.periodName.map { $0.filter(\.isNumber) }.flatMap { $0.isEmpty ? nil : $0 } ?? String(block.title.prefix(2))
        }
    }
}

// MARK: Today's lead

/// What matters now, at the top of Today. During school: the class on, time left, the day around it. Before school: what starts and
/// when. After school, or on a day off: tomorrow (or the next school day), so the evening is about what is next.
struct TodayHero: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var snap: DaySnapshot
    @State private var picked: String?

    /// Whether the line has moved on to a later day: school is over for today, or there is none.
    static func showsLater(_ snap: DaySnapshot) -> Bool { snap.current == nil && !snap.nextIsToday }

    /// The day the line shows.
    static func shownDay(_ snap: DaySnapshot, _ model: AppModel) -> ResolvedDay {
        showsLater(snap) ? (snap.next.map { model.resolved($0.date) } ?? snap.day) : snap.day
    }

    var body: some View {
        let showsLater = Self.showsLater(snap)
        let day = Self.shownDay(snap, model)
        let blocks = day.blocks.filter { $0.block.kind != .passing }
        let focus = picked.flatMap { id in blocks.first { $0.id == id } } ?? snap.current ?? snap.next
        let isNow = focus?.id == snap.current?.id && snap.current != nil
        VStack(alignment: .leading, spacing: desk.gap(18)) {
            HStack(alignment: .lastTextBaseline, spacing: 20) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(eyebrow(focus, isNow: isNow, showsLater: showsLater, day: day))
                        .font(desk.font(11.5, .semibold)).tracking(0.9).textCase(.uppercase).foregroundStyle(desk.muted)
                    Text(focus?.title ?? title(day)).font(desk.font(26, heading: true)).tracking(desk.tracking * 0.5)
                        .lineLimit(1).minimumScaleFactor(0.7).id(focus?.id)
                        .transition(.opacity.combined(with: .offset(y: 4)))
                    if let focus { Text(detail(focus, day: day)).font(desk.font(14)).foregroundStyle(desk.muted).lineLimit(1) }
                }
                Spacer(minLength: 16)
                if let f = figure(focus, isNow: isNow) {
                    VStack(alignment: .trailing, spacing: -2) {
                        Text(f.0).font(desk.figure(42)).foregroundStyle(desk.text).contentTransition(.numericText())
                        Text(f.1).font(desk.font(12.5, .medium)).foregroundStyle(desk.muted)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .deskGlass(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .animation(.snappy(duration: 0.25), value: focus?.id)
            .background(alignment: .trailing) { heroArt(focus) }
            if !blocks.isEmpty {
                DayStrip(blocks: blocks, now: model.now, live: !showsLater && snap.day.state == .school, picked: $picked)
            }
            HStack(spacing: 12) {
                if let focus, let context = courseContext(focus) {
                    Label(context, systemImage: "doc.text").font(desk.font(13)).foregroundStyle(desk.muted).lineLimit(1)
                }
                Spacer()
                if picked != nil {
                    Button("Back to now") { withAnimation(.snappy) { picked = nil } }.buttonStyle(.link).font(desk.font(12.5))
                } else {
                    Button("Open Schedule") { model.scheduleDate = model.date(day.date); model.section = .schedule }.buttonStyle(.link).font(desk.font(12.5))
                }
            }
        }
        .contextMenu { Button("Open Schedule") { model.goToSchoolToday(); model.section = .schedule } }
    }

    /// The course's picture fading in behind the heading: it changes as you point at another class.
    @ViewBuilder private func heroArt(_ b: ResolvedBlock?) -> some View {
        if let id = b?.schoolClass?.courseID, let course = model.course(id) {
            CoverView(course: course)
                .frame(width: 340, height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.6), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing))
                .mask(LinearGradient(colors: [.black, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
                .opacity(desk.isDark ? 0.85 : 0.95)
                .id(course.id)
                .transition(.opacity)
                .allowsHitTesting(false)
                .offset(y: -6)
        }
    }

    private func eyebrow(_ b: ResolvedBlock?, isNow: Bool, showsLater: Bool, day: ResolvedDay) -> String {
        if picked != nil, let b {
            let state = b.end <= model.now && !showsLater ? "Earlier" : isNow ? "Now" : "Later"
            return state + " · " + (b.periodName ?? b.block.label)
        }
        if showsLater {
            let when = LocalDate(day.blocks.first?.start ?? model.now, zone: model.schoolZone) == model.schoolToday.adding(days: 1) ? "Tomorrow" : Format.day(day.blocks.first?.start ?? model.now)
            let lead = snap.day.state == .school ? "School’s out" : snap.day.state == .closed ? (snap.day.exceptionName ?? "No school") : "No classes today"
            return lead + " · " + when + (day.label.map { " · " + $0 } ?? "")
        }
        if isNow, let b { return "Now · " + (b.periodName ?? b.block.label) }
        return "Up next" + (day.label.map { " · " + $0 } ?? "")
    }

    private func title(_ day: ResolvedDay) -> String { "That’s the day" }

    private func detail(_ b: ResolvedBlock, day: ResolvedDay) -> String {
        var parts = ["\(model.schoolTime(b.start))–\(model.schoolTime(b.end))"]
        if !b.room.isEmpty { parts.append(b.room) }
        if Self.showsLater(snap) { return parts.joined(separator: " · ") }
        if let l = snap.day.label, day.date == snap.day.date, picked == nil { parts.append(l) }
        return parts.joined(separator: " · ")
    }

    private func figure(_ b: ResolvedBlock?, isNow: Bool) -> (String, String)? {
        func fmt(_ m: Int) -> (String, String) { m < 60 ? ("\(m)", "min") : (String(format: "%d:%02d", m / 60, m % 60), "hours") }
        if isNow, let m = snap.minutesLeft { let f = fmt(m); return (f.0, f.1 + " left") }
        if let b, snap.nextIsToday, b.start > model.now {
            let m = max(0, Int(ceil(b.start.timeIntervalSince(model.now) / 60))); let f = fmt(m); return (f.0, f.1 + " to go")
        }
        return nil
    }

    /// The next piece of work for the class shown: the useful thing to know about it.
    private func courseContext(_ b: ResolvedBlock) -> String? {
        guard b.isClass else { return nil }
        let key = TextNormalize.key(b.title)
        let cal = Calendar.current
        let mine = model.data.assignments.filter { $0.deletedAt == nil && $0.standing(now: model.now, calendar: model.schoolCalendar) == .open && TextNormalize.key($0.courseName) == key && $0.dueDate != nil }
            .sorted { $0.dueDate! < $1.dueDate! }
        guard let first = mine.first else { return nil }
        let week = mine.filter { DueDate.start($0.dueDate!, hasTime: $0.hasTime, calendar: cal) < (cal.date(byAdding: .day, value: 8, to: cal.startOfDay(for: model.now)) ?? model.now) }.count
        var when = Format.due(first.dueDate!, hasTime: first.hasTime)
        for w in ["Today", "Tomorrow"] where when.hasPrefix(w) { when = w.lowercased() + when.dropFirst(w.count) }
        return "\(first.title), due \(when)" + (week > 1 ? " · \(week - 1) more this week" : "")
    }
}

// MARK: Tomorrow and the week

/// The next seven days at a glance: when there is work, in the colours of the courses it belongs to.
struct WeekStrip: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = (0..<7).map { model.schoolToday.adding(days: $0) }
        let items: [(LocalDate, [Color])] = days.map { d in
            // A deadline belongs to the day it falls on at the school, not on the Mac.
            let onDay: (Date?, Bool) -> Bool = { due, timed in due.map { Format.dueDate($0, hasTime: timed) == d } == true }
            let work = model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen && onDay($0.dueDate, $0.hasTime) }
                .map { Color(hex: model.course($0.courseID)?.colorHex ?? "#8E8E93") }
            let tasks = model.data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted && onDay($0.dueDate, $0.hasTime) }
                .map { _ in desk.muted }
            return (d, work + tasks)
        }
        let heaviest = items.enumerated().dropFirst().max { $0.element.1.count < $1.element.1.count }
        FeedSection(title: "This week", framed: false) {
            HStack(spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    let date = model.date(item.0)
                    let today = i == 0
                    Button { model.scheduleMode = .day; model.scheduleDate = date; model.section = .schedule } label: {
                        VStack(spacing: 5) {
                            Text(date.formatted(.dateTime.weekday(.narrow))).font(desk.font(10.5, .semibold)).foregroundStyle(desk.muted)
                            Text(date.formatted(.dateTime.day())).font(desk.font(14, .semibold)).monospacedDigit()
                                .foregroundStyle(today ? Color.white : desk.text)
                                .frame(width: 28, height: 28)
                                .background(today ? desk.accent : .clear, in: Circle())
                            VStack(spacing: 3) {
                                ForEach(Array(item.1.prefix(4).enumerated()), id: \.offset) { _, c in Circle().fill(c).frame(width: 6, height: 6) }
                                if item.1.isEmpty { Circle().fill(desk.muted.opacity(0.18)).frame(width: 4, height: 4) }
                            }
                            .frame(height: 38, alignment: .top)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(today ? desk.accent.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("\(date.formatted(.dateTime.weekday(.wide).month().day())): \(item.1.count) due")
                    .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide))), \(item.1.count) due")
                }
            }
            if let h = heaviest, h.element.1.count >= 3 {
                Text("\(model.date(h.element.0).formatted(.dateTime.weekday(.wide))) is the heavy one: \(h.element.1.count) due")
                    .font(desk.font(12.5)).foregroundStyle(desk.muted).padding(.top, 2)
            }
        }
    }
}

/// Tomorrow in a few lines: how the day starts, and what is due.
struct TomorrowGlance: View {
    /// When the line above already shows tomorrow's classes, only the work is listed.
    var workOnly = false
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model

    var body: some View {
        let tomorrow = model.schoolToday.adding(days: 1)
        let day = model.resolved(tomorrow)
        let onDay: (Date?, Bool) -> Bool = { due, timed in due.map { Format.dueDate($0, hasTime: timed) == tomorrow } == true }
        let due = model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen && onDay($0.dueDate, $0.hasTime) }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let tasks = model.data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted && onDay($0.dueDate, $0.hasTime) }
        let classes = day.blocks.filter(\.isClass)
        if (day.state == .school && !workOnly) || !due.isEmpty || !tasks.isEmpty {
            FeedSection(title: "Tomorrow", framed: false) {
                if !workOnly, day.state == .school, let first = classes.first ?? day.blocks.first {
                    Text("\(day.label.map { $0 + " · " } ?? "")\(classes.count) classes, from \(model.schoolTime(first.start))")
                        .font(desk.font(13)).foregroundStyle(desk.muted)
                } else if !workOnly, day.state != .school {
                    Text(day.exceptionName ?? "No school").font(desk.font(13)).foregroundStyle(desk.muted)
                }
                ForEach(due.prefix(3)) { AssignmentRow(assignment: $0) }
                ForEach(tasks.prefix(max(0, 3 - due.count))) { TaskRow(task: $0) }
                let more = due.count + tasks.count - 3
                if more > 0 { Text("+\(more) more").font(desk.font(12.5)).foregroundStyle(desk.muted).padding(.leading, 8) }
            }
        }
    }
}

/// The class on, as a small glass pill at the top of the sidebar: the one thing worth seeing from anywhere.
struct SidebarNow: View {
    var compact = false
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var body: some View {
        // Today says this already, larger.
        if model.hasTimetable, model.section != .dashboard {
            let snap = DaySnapshot.make(model.data, now: model.now, calendar: .current)
            if let c = snap.current ?? (snap.nextIsToday ? snap.next : nil) {
                let when = snap.current == nil ? "Next, \(model.schoolTime(c.start))" : "\(snap.minutesLeft ?? 1) min left"
                let shape = RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 10, style: .continuous)
                Button { model.selectedCourseID = nil; model.section = .dashboard } label: {
                    ZStack(alignment: .leading) {
                        if let id = c.schoolClass?.courseID, let course = model.course(id) { CoverView(course: course, still: true) } else { Color(hex: c.colorHex) }
                        if !compact {
                            LinearGradient(colors: [.black.opacity(0.78), .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.title).font(desk.nav(12.5, .semibold)).lineLimit(1)
                                Text(when).font(desk.nav(11, .medium)).monospacedDigit().opacity(0.88)
                            }.foregroundStyle(.white).padding(.horizontal, 10)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: compact ? 30 : 46).clipShape(shape)
                    .overlay { shape.strokeBorder(Color(hex: c.colorHex).opacity(0.8), lineWidth: 1) }.contentShape(shape)
                }
                .buttonStyle(.plain).help("\(c.title), \(when)").accessibilityLabel("\(c.title), \(when)")
            }
        }
    }
}

/// What you got done today and the last import, as one quiet line. Only what you ticked off yourself counts.
struct ActivityLine: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var now: Date
    var body: some View {
        let cal = Calendar.current
        let done = Activity.finishedToday(model.data, now: now, calendar: cal)
        let worked = model.data.workSessions.filter { $0.deletedAt == nil && $0.completedAt.map { cal.isDateInToday($0) } == true }.map(\.workedMinutes).reduce(0, +)
        let lastRun = model.data.syncRuns.last { $0.status != .failed && ($0.added + $0.updated) > 0 }
        if done > 0 || worked > 0 || lastRun != nil {
            VStack(alignment: .leading, spacing: 5) {
                if done > 0 || worked > 0 {
                    Label("\(done) finished today" + (worked > 0 ? ", \(Workload.hours(worked)) worked" : ""), systemImage: "checkmark.circle")
                }
                if let run = lastRun {
                    Label("Imported \(run.date.formatted(.relative(presentation: .named))): \(run.added) new, \(run.updated) changed", systemImage: "arrow.triangle.2.circlepath")
                }
            }
            .font(desk.font(12.5)).foregroundStyle(desk.muted)
        }
    }
}
