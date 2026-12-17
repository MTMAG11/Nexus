import SwiftUI
import NexusCore

// The vocabulary every screen is built from. They read the active theme from the environment, so a theme changes all of
// them at once. Course colour means a course and nothing else; the accent marks where you are and what you can do.

/// A surface: the theme's panel colour, corner, line and shadow.
struct DeskSurface: ViewModifier {
    @Environment(\.desk) private var desk
    var padding: CGFloat = 16
    var selected = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: desk.cardRadius, style: .continuous)
        content
            .padding(padding)
            .background(desk.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? desk.accent : desk.border.opacity(desk.native ? 0.9 : 1), lineWidth: selected ? 1.5 : max(desk.borderWidth, desk.native ? 0.5 : 0)))
            .shadow(color: .black.opacity(desk.shadow == 0 ? (desk.isDark ? 0 : 0.035) : 0.08 * Double(desk.shadow)), radius: desk.shadow == 0 ? 2 : 4 * CGFloat(desk.shadow), y: desk.shadow == 0 ? 1 : CGFloat(desk.shadow))
    }
}
extension View { func deskSurface(padding: CGFloat = 16, selected: Bool = false) -> some View { modifier(DeskSurface(padding: padding, selected: selected)) } }

/// The little title above a group of rows.
struct SectionTitle: View {
    @Environment(\.desk) private var desk
    var title: String
    var count: Int?
    var trailing: String?
    var action: (() -> Void)?
    init(_ title: String, count: Int? = nil, trailing: String? = nil, action: (() -> Void)? = nil) { self.title = title; self.count = count; self.trailing = trailing; self.action = action }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(desk.font(13, .semibold, heading: true)).foregroundStyle(desk.text)
            if let count, count > 0 { Text("\(count)").font(desk.font(12, .medium)).monospacedDigit().foregroundStyle(desk.muted) }
            Spacer(minLength: 8)
            if let trailing, let action { Button(trailing, action: action).buttonStyle(.link).font(desk.font(12)) }
        }
    }
}

/// A named course as a small dot and its name: the only place a course colour is spelled out in a row.
struct CourseTag: View {
    @Environment(\.desk) private var desk
    var name: String
    var colorHex: String
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Color(hex: colorHex)).frame(width: 7, height: 7)
            Text(name).lineLimit(1)
        }
        .font(desk.font(12)).foregroundStyle(desk.muted)
    }
}

/// An empty or disconnected state that is designed, not apologetic: a line of type, a plain sentence, one action.
struct DeskEmpty: View {
    @Environment(\.desk) private var desk
    var icon: String
    var title: String
    var detail: String
    var action: String?
    var perform: (() -> Void)?
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26, weight: .light)).foregroundStyle(desk.muted)
            Text(title).font(desk.font(15, .semibold, heading: true))
            Text(detail).font(desk.font(13)).foregroundStyle(desk.muted).multilineTextAlignment(.center).frame(maxWidth: 340)
            if let action, let perform { Button(action, action: perform).buttonStyle(.borderedProminent).controlSize(.regular).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 28)
    }
}

// MARK: The Day Line

/// The school day as one line in course colours, with a mark for now. Widths are durations; breaks and lunch are open.
struct DayLine: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var day: ResolvedDay
    var now: Date

    var body: some View {
        let blocks = day.blocks.filter { $0.block.kind != .passing }
        if let first = blocks.first?.start, let last = blocks.last?.end, last > first {
            let span = last.timeIntervalSince(first)
            VStack(spacing: 6) {
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        HStack(spacing: 3) {
                            ForEach(blocks) { b in
                                segment(b)
                                    .frame(width: max(6, (w - CGFloat(blocks.count - 1) * 3) * b.end.timeIntervalSince(b.start) / span))
                            }
                        }
                        if now >= first && now <= last {
                            let x = w * now.timeIntervalSince(first) / span
                            Rectangle().fill(desk.text).frame(width: 2, height: 46)
                                .overlay(alignment: .top) { Circle().fill(desk.text).frame(width: 8, height: 8).offset(y: -4) }
                                .offset(x: min(max(x - 1, 0), w - 2), y: 0)
                                .animation(.easeInOut(duration: 0.4), value: x)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .frame(height: 40)
                HStack {
                    Text(model.schoolTime(first)); Spacer(); Text(model.schoolTime(last))
                }
                .font(desk.font(11)).monospacedDigit().foregroundStyle(desk.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The school day, \(model.schoolTime(first)) to \(model.schoolTime(last))")
        }
    }

    @ViewBuilder private func segment(_ b: ResolvedBlock) -> some View {
        let past = b.end <= now, live = b.start <= now && now < b.end
        let quiet = [.free, .breakTime].contains(b.block.kind)
        let shape = RoundedRectangle(cornerRadius: min(desk.cardRadius, 9), style: .continuous)
        if quiet {
            shape.strokeBorder(desk.muted.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 40)
        } else {
            shape.fill(Color(hex: b.colorHex).opacity(past ? 0.35 : live ? 1 : 0.8))
                .overlay { if live { shape.strokeBorder(desk.text.opacity(0.9), lineWidth: 1.5) } }
                .frame(height: 40)
                .help("\(b.title), \(model.schoolTime(b.start))–\(model.schoolTime(b.end))")
        }
    }
}

/// What matters right now: the live period and time left, or what comes next. Leads Today when there is a timetable.
struct NowPanel: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model

    var body: some View {
        let snap = DaySnapshot.make(model.data, now: model.now, calendar: .current)
        let day = snap.day
        VStack(alignment: .leading, spacing: desk.gap(14)) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(eyebrow(snap)).font(desk.font(12, .semibold)).foregroundStyle(desk.muted).textCase(.uppercase).tracking(0.6)
                    Text(title(snap)).font(desk.font(24, heading: true)).lineLimit(1).minimumScaleFactor(0.8)
                    if let d = detail(snap) { Text(d).font(desk.font(13)).foregroundStyle(desk.muted).lineLimit(1) }
                }
                Spacer(minLength: 16)
                if let f = figure(snap) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(f.0).font(desk.figure(46)).foregroundStyle(desk.text)
                        Text(f.1).font(desk.font(12)).foregroundStyle(desk.muted)
                    }
                }
            }
            if day.state == .school { DayLine(day: day, now: model.now) }
        }
        .deskSurface(padding: 20)
        .contextMenu { Button("Open Schedule") { model.goToSchoolToday(); model.section = .schedule } }
        .onTapGesture(count: 2) { model.goToSchoolToday(); model.section = .schedule }
    }

    private func eyebrow(_ s: DaySnapshot) -> String {
        if s.day.state != .school { return s.day.state == .closed ? "No school" : "No classes" }
        if let c = s.current { return "Now · " + (c.periodName ?? c.block.label) }
        if s.next != nil { return s.nextIsToday ? (s.day.blocks.first.map { $0.start > model.now } == true && s.current == nil && s.minutesUntilNext != nil ? "Up next" : "Next") : "School is over" }
        return "School is over"
    }
    private func title(_ s: DaySnapshot) -> String {
        if let c = s.current { return c.title }
        if s.day.state != .school { return s.day.exceptionName ?? (s.day.state == .closed ? "No school today" : "No classes today") }
        if let n = s.next { return n.title }
        return "That’s the day"
    }
    private func detail(_ s: DaySnapshot) -> String? {
        var parts: [String] = []
        if let c = s.current { parts.append("\(model.schoolTime(c.start))–\(model.schoolTime(c.end))"); if !c.room.isEmpty { parts.append(c.room) } }
        else if let n = s.next {
            parts.append(s.nextIsToday ? model.schoolTime(n.start) : "\(Format.day(n.start)), \(model.schoolTime(n.start))")
            if !n.room.isEmpty { parts.append(n.room) }
        }
        if let l = s.day.label { parts.append(l) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    private func figure(_ s: DaySnapshot) -> (String, String)? {
        func fmt(_ m: Int) -> (String, String) { m < 60 ? ("\(m)", "min") : (String(format: "%d:%02d", m / 60, m % 60), "hours") }
        if let m = s.minutesLeft { let f = fmt(m); return (f.0, f.1 + " left") }
        if s.nextIsToday, let m = s.minutesUntilNext { let f = fmt(m); return (f.0, f.1 + " to go") }
        return nil
    }
}
