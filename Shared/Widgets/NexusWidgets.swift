import WidgetKit
import SwiftUI
#if os(iOS)
import ActivityKit
typealias Picture = UIImage
#else
typealias Picture = NSImage
#endif
import AppIntents
import NexusCore

@main struct NexusWidgets: WidgetBundle {
    var body: some Widget {
        // The first is the one an icon on the Home Screen turns into, in the sizes it has.
        DayWidget(); NowWidget(); DueWidget(); WeekWidget()
        #if os(iOS)
        FocusActivity(); ClassActivity()
        #endif
    }
}

// MARK: What they draw from

struct GlanceEntry: WidgetKit.TimelineEntry { var date: Date, glance: Glance?, back: Picture? = nil }
struct GlanceProvider: TimelineProvider {
    #if os(iOS)
    static var folder: URL? { Glance.folder(group: Bundle.main.object(forInfoDictionaryKey: "NexusGroup") as? String, part: Bundle.main.object(forInfoDictionaryKey: "NexusPart") as? String) }
    #else
    static var folder: URL? { Glance.macFolder }
    #endif
    private func load() -> (Glance?, Picture?) {
        guard let f = Self.folder, let g = Glance.read(f)?.without(Glance.ticks(f)) else { return (nil, nil) }
        return (g, g.look?.art == nil ? nil : Picture(contentsOfFile: f.appendingPathComponent("back.jpg").path))
    }
    func placeholder(in: Context) -> GlanceEntry { GlanceEntry(date: Date(), glance: .example()) }
    func getSnapshot(in c: Context, completion: @escaping (GlanceEntry) -> Void) { let (g, b) = load(); completion(GlanceEntry(date: Date(), glance: g ?? (c.isPreview ? .example() : nil), back: b)) }
    func getTimeline(in: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date(), (g, b) = load(); guard let g else { completion(Timeline(entries: [GlanceEntry(date: now, glance: nil)], policy: .never)); return }
        let e = [now] + g.changes(after: now)
        completion(Timeline(entries: e.map { GlanceEntry(date: $0, glance: g, back: b) }, policy: .after(max(e.last!, now.addingTimeInterval(3 * 3600)))))
    }
}
extension Glance {
    /// Only where iOS shows what a widget would look like.
    static func example() -> Glance {
        let now = Date(), z = TimeZone.current, t = LocalDate(now, zone: z); var g = Glance(zone: z.identifier, until: now.addingTimeInterval(9 * 86400)); g.hasTimetable = true
        for (i, c) in [("Biology", "204", "#2f9e6e"), ("World History", "118", "#c2703d"), ("Algebra II", "310", "#4a6fd8")].enumerated() { g.stops.append(Stop(id: c.0, title: c.0, room: c.1, colorHex: c.2, start: now.addingTimeInterval(Double(i) * 3300 - 1500), end: now.addingTimeInterval(Double(i) * 3300 + 1500), isClass: true, course: nil)) }
        for (i, w) in [("Cell diagram", "Biology", "#2f9e6e"), ("Chapter 7 questions", "World History", "#c2703d"), ("Problem set 12", "Algebra II", "#4a6fd8")].enumerated() { g.due.append(Due(id: "x/\(i)", title: w.0, course: w.1, colorHex: w.2, due: nil, day: t.adding(days: i + 1), hasTime: false, isTest: false, isStarred: false, isMissing: false, late: nil)) }
        return g
    }
}

/// A Mac has no Lock Screen widgets.
private func sizes(_ s: [WidgetFamily], onLockScreen n: Int) -> [WidgetFamily] {
    #if os(iOS)
    s + [.accessoryRectangular, .accessoryInline, .accessoryCircular].prefix(n)
    #else
    s
    #endif
}
private extension Color {
    #if os(iOS)
    static let plainGround = Color(uiColor: .systemBackground)
    #else
    static let plainGround = Color(nsColor: .windowBackgroundColor)
    #endif
}
private extension Image {
    #if os(iOS)
    init(picture: Picture) { self.init(uiImage: picture) }
    #else
    init(picture: Picture) { self.init(nsImage: picture) }
    #endif
}

/// The theme on a widget. When iOS tints widgets, or puts them on the Lock Screen, its colours give way.
struct Wear {
    var ground: Color, ink: Color, quiet: Color, accent: Color, danger: Color, line: Color, design: Font.Design?, art: Picture?, artOpacity: Double
    init(_ e: GlanceEntry, _ mode: WidgetRenderingMode) {
        if let l = e.glance?.look, !l.follows, mode == .fullColor {
            ground = Color(hex: l.ground); ink = Color(hex: l.ink); quiet = Color(hex: l.quiet); accent = Color(hex: l.accent); danger = Color(hex: l.danger); art = e.back; artOpacity = min(l.artOpacity, 0.42)
        } else { ground = Color.plainGround; ink = .primary; quiet = .secondary; accent = .accentColor; danger = .red; art = nil; artOpacity = 0 }
        line = quiet.opacity(0.35)
        switch e.glance?.look?.font { case "rounded": design = .rounded; case "serif", "editorial": design = .serif; case "mono", "typewriter": design = .monospaced; default: design = nil }
    }
}
private struct Dress: ViewModifier {
    @Environment(\.widgetRenderingMode) private var mode
    var entry: GlanceEntry
    func body(content: Content) -> some View {
        let w = Wear(entry, mode)
        content.fontDesign(w.design).foregroundStyle(w.ink)
            .containerBackground(for: .widget) { w.ground.overlay { if let a = w.art { Image(picture: a).resizable().scaledToFill().opacity(w.artOpacity) } } }
    }
}
extension View { func dress(_ e: GlanceEntry) -> some View { modifier(Dress(entry: e)) } }

private func hour(_ d: Date, _ g: Glance) -> String { var f = Date.FormatStyle(date: .omitted, time: .shortened); f.timeZone = g.clock; return d.formatted(f) }
private func name(_ d: LocalDate, _ today: LocalDate) -> String {
    switch today.days(until: d) { case 0: return "Today"; case 1: return "Tomorrow"; case 2...6: return d.instant(minute: 720, in: .gmt).formatted(utc(.dateTime.weekday(.wide)))
    default: return d.instant(minute: 720, in: .gmt).formatted(utc(.dateTime.month(.abbreviated).day())) }
}
private func utc(_ f: Date.FormatStyle) -> Date.FormatStyle { var f = f; f.timeZone = .gmt; return f }
/// Nothing was left for the widget: another copy of the app, or never opened since it was added.
struct OpenNexus: View { var body: some View { VStack(spacing: 6) { Image(systemName: "sun.max").font(.title3); Text("Open Nexus once").font(.footnote).multilineTextAlignment(.center) }.foregroundStyle(.secondary) } }

// MARK: Now

/// The class you are in and what is left of it, or how long until the next.
struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "now", provider: GlanceProvider()) { NowView(entry: $0) }
            .configurationDisplayName("Class").description("The class you are in, or the next one.")
            .supportedFamilies(sizes([.systemSmall], onLockScreen: 3))
    }
}
private struct NowView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    var entry: GlanceEntry
    var body: some View {
        Group {
            if let g = entry.glance { let m = g.moment(entry.date); if m.isKnown { content(g, m).privacySensitive() } else { OpenNexus() } } else { OpenNexus() }
        }
        .dress(entry).widgetURL(DeepLink.today.url)
    }
    @ViewBuilder private func content(_ g: Glance, _ m: Glance.Moment) -> some View {
        let w = Wear(entry, mode), soon = m.next.map { $0.start.timeIntervalSince(entry.date) < 12 * 3600 } == true
        switch family {
        case .accessoryInline:
            if let c = m.current { Text("\(c.title) until \(hour(c.end, g))") } else if let n = m.next, m.nextIsToday { Text("\(n.title) at \(hour(n.start, g))") } else { Text(m.closed.map { $0.isEmpty ? "No school" : $0 } ?? "No more classes") }
        case .accessoryCircular:
            if let c = m.current { ProgressView(timerInterval: c.start...c.end, countsDown: true) { Text("") } currentValueLabel: { Text(timerInterval: c.start...c.end, countsDown: true).font(.system(size: 12)).monospacedDigit() }.progressViewStyle(.circular) }
            else if let n = m.next, m.nextIsToday { VStack(spacing: 0) { Image(systemName: "clock").font(.caption); Text(hour(n.start, g)).font(.system(size: 12)).minimumScaleFactor(0.6) } }
            else { Image(systemName: "checkmark").font(.title3) }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if let c = m.current { Text(c.title).font(.headline).lineLimit(1).widgetAccentable(); Text(timerInterval: c.start...c.end, countsDown: true).monospacedDigit(); if let n = m.next, m.nextIsToday { Text("Then \(n.title)").font(.footnote).lineLimit(1) } }
                else if let n = m.next { Text(n.title).font(.headline).lineLimit(1).widgetAccentable(); Text(m.nextIsToday ? hour(n.start, g) : name(m.aheadDay, m.today)).font(.subheadline); if !n.room.isEmpty { Text(n.room).font(.footnote).lineLimit(1) } }
                else { Text("No classes").font(.headline) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 3) {
                if let c = m.current {
                    Label { Text("Now") } icon: { Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9) }.font(.footnote.weight(.semibold)).foregroundStyle(w.quiet)
                    Text(c.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    if !c.room.isEmpty { Text(c.room).font(.footnote).foregroundStyle(w.quiet).lineLimit(1) }
                    Spacer(minLength: 2)
                    Text(timerInterval: c.start...c.end, countsDown: true).font(.system(size: 30, weight: .semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    ProgressView(timerInterval: c.start...c.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(Color(hex: c.colorHex))
                } else if let n = m.next {
                    Text(m.nextIsToday ? "Next" : m.closed.map { $0.isEmpty ? "No school" : $0 } ?? "Next").font(.footnote.weight(.semibold)).foregroundStyle(w.quiet).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Circle().fill(Color(hex: n.colorHex)).frame(width: 9, height: 9); Text(n.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8) }
                    if !n.room.isEmpty { Text(n.room).font(.footnote).foregroundStyle(w.quiet).lineLimit(1) }
                    Spacer(minLength: 2)
                    if m.nextIsToday, soon { Text(timerInterval: entry.date...max(n.start, entry.date), countsDown: true).font(.system(size: 28, weight: .semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1) }
                    else { Text(name(m.aheadDay, m.today)).font(.title3.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1) }
                    Text(hour(n.start, g)).font(.footnote).foregroundStyle(w.quiet)
                } else { Image(systemName: "sun.max").font(.title2).foregroundStyle(w.accent); Spacer(); Text(m.closed.map { $0.isEmpty ? "No school" : $0 } ?? "No classes").font(.headline) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: Due

struct DueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "due", provider: GlanceProvider()) { DueView(entry: $0) }
            .configurationDisplayName("Due").description("What is due, soonest first. Tick it here.")
            .supportedFamilies(sizes([.systemSmall, .systemMedium, .systemLarge], onLockScreen: 1))
    }
}
/// Ticked at once, before the app has answered.
private struct Ring: ToggleStyle {
    var color: Color
    func makeBody(configuration c: Configuration) -> some View { Image(systemName: c.isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 19, weight: .light)).foregroundStyle(color).frame(width: 26, height: 30).contentShape(Rectangle()) }
}
struct DueLine: View {
    var d: Glance.Due, m: Glance.Moment, g: Glance, w: Wear, ticks = true, late = false
    var body: some View {
        HStack(spacing: 8) {
            if ticks { Toggle(isOn: false, intent: TickWork(work: d.id)) { EmptyView() }.toggleStyle(Ring(color: d.colorHex.isEmpty ? w.quiet : Color(hex: d.colorHex))).accessibilityLabel("Mark done: \(d.title)") }
            else { RoundedRectangle(cornerRadius: 2).fill(d.colorHex.isEmpty ? w.quiet : Color(hex: d.colorHex)).frame(width: 3, height: 26) }
            Link(destination: URL(string: "\(DeepLink.scheme)://\(d.id)") ?? DeepLink.today.url) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 0) { Text(d.title).font(.subheadline).lineLimit(1); if !d.course.isEmpty { Text(d.course).font(.caption2).foregroundStyle(w.quiet).lineLimit(1) } }
                    Spacer(minLength: 4)
                    Text(when).font(.caption).monospacedDigit().foregroundStyle(late ? w.danger : w.quiet).lineLimit(1).layoutPriority(1)
                }
            }
        }
    }
    private var when: String {
        if d.isMissing { return "Missing" }; if late { return "Late" }
        guard let day = d.day else { return "" }; let t = name(day, m.today)
        return m.today == day && d.hasTime ? d.due.map { hour($0, g) } ?? t : t
    }
}
private struct DueView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    var entry: GlanceEntry
    var body: some View {
        Group { if let g = entry.glance { let m = g.moment(entry.date); if m.isKnown { content(g, m).privacySensitive() } else { OpenNexus() } } else { OpenNexus() } }.dress(entry).widgetURL(DeepLink.tasks.url)
    }
    @ViewBuilder private func content(_ g: Glance, _ m: Glance.Moment) -> some View {
        let w = Wear(entry, mode), late = Set(m.late.map(\.id)), all = m.late + m.due
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) { if let f = m.due.first ?? all.first { Text(f.title).font(.headline).lineLimit(1).widgetAccentable(); Text(f.day.map { name($0, m.today) } ?? "").font(.subheadline); if all.count > 1 { Text("\(all.count - 1) more").font(.footnote) } } else { Text("Nothing due").font(.headline) } }.frame(maxWidth: .infinity, alignment: .leading)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) { Text("\(m.dueToday)").font(.system(size: 34, weight: .semibold)).monospacedDigit(); Text("due today").font(.footnote).foregroundStyle(w.quiet) }.accessibilityElement(children: .combine)
                if !m.late.isEmpty { Text("\(m.late.count) late").font(.footnote.weight(.semibold)).foregroundStyle(w.danger) }
                Spacer(minLength: 0)
                ForEach(all.prefix(m.late.isEmpty ? 2 : 1)) { d in HStack(spacing: 6) { RoundedRectangle(cornerRadius: 2).fill(d.colorHex.isEmpty ? w.quiet : Color(hex: d.colorHex)).frame(width: 3, height: 15); Text(d.title).font(.footnote).lineLimit(1) } }
                if all.isEmpty { Text("Nothing ahead").font(.footnote).foregroundStyle(w.quiet) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            let room = family == .systemLarge ? 7 : 3
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text("Due").font(.subheadline.weight(.semibold)); Spacer(); Text([m.dueToday > 0 ? "\(m.dueToday) today" : nil, m.late.isEmpty ? nil : "\(m.late.count) late"].compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(w.quiet) }
                if all.isEmpty { Spacer(); Text("Nothing due in the next days").font(.subheadline).foregroundStyle(w.quiet).frame(maxWidth: .infinity); Spacer() }
                else { ForEach(all.prefix(room)) { d in DueLine(d: d, m: m, g: g, w: w, late: late.contains(d.id)) }; if family == .systemLarge, all.count > room { Text("\(all.count - room) more").font(.caption).foregroundStyle(w.quiet) }; Spacer(minLength: 0) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

// MARK: The day

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: GlanceProvider()) { DayView(entry: $0) }
            .configurationDisplayName("Day").description("The classes ahead of you, and what is due.").supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
private struct DayView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    var entry: GlanceEntry
    var body: some View {
        if family == .systemSmall { NowView(entry: entry) } else { Group { if let g = entry.glance { let m = g.moment(entry.date); if m.isKnown { content(g, m).privacySensitive() } else { OpenNexus() } } else { OpenNexus() } }.dress(entry).widgetURL(DeepLink.today.url) }
    }
    @ViewBuilder private func content(_ g: Glance, _ m: Glance.Moment) -> some View {
        let w = Wear(entry, mode), big = family == .systemLarge, stops = m.ahead.prefix(big ? 6 : 4), late = Set(m.late.map(\.id))
        VStack(alignment: .leading, spacing: big ? 7 : 5) {
            HStack { Text(m.aheadDay == m.today || stops.isEmpty ? name(m.today, m.today) : name(m.aheadDay, m.today)).font(.subheadline.weight(.semibold)); Spacer(); if g.clock.secondsFromGMT(for: entry.date) != TimeZone.current.secondsFromGMT(for: entry.date) { Text("School time").font(.caption).foregroundStyle(w.quiet) }; if let c = m.closed { Text(c.isEmpty ? "No school" : c).font(.caption).foregroundStyle(w.quiet).lineLimit(1) } }
            ForEach(stops) { s in
                let on = s.id == m.current?.id
                HStack(spacing: 8) {
                    Text(hour(s.start, g)).font(.caption).monospacedDigit().foregroundStyle(w.quiet).frame(width: 58, alignment: .trailing)
                    RoundedRectangle(cornerRadius: 2).fill(Color(hex: s.colorHex)).frame(width: on ? 5 : 3, height: 17)
                    Text(s.title).font(.subheadline.weight(on ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 4)
                    if on { Text(timerInterval: s.start...s.end, countsDown: true).font(.caption.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 60, alignment: .trailing) } else { Text(s.room).font(.caption).foregroundStyle(w.quiet).lineLimit(1) }
                }
                .accessibilityElement(children: .combine)
            }
            if stops.isEmpty { Text(g.hasTimetable ? "No more classes" : "No classes yet").font(.subheadline).foregroundStyle(w.quiet) }
            if big || stops.isEmpty, !(m.late + m.due).isEmpty { if big { Divider() }; ForEach((m.late + m.due).prefix(big ? max(2, 8 - stops.count) : 2)) { d in DueLine(d: d, m: m, g: g, w: w, late: late.contains(d.id)) } }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: The week

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: GlanceProvider()) { WeekView(entry: $0) }
            .configurationDisplayName("Week").description("How much is due on each day ahead.").supportedFamilies([.systemMedium])
    }
}
private struct WeekView: View {
    @Environment(\.widgetRenderingMode) private var mode
    var entry: GlanceEntry
    var body: some View {
        Group {
            if let g = entry.glance, g.moment(entry.date).isKnown {
                let w = Wear(entry, mode), week = g.week(entry.date), today = week[0].day
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(week, id: \.day) { d in
                        Link(destination: DeepLink.calendar(d.day).url) {
                            VStack(spacing: 3) {
                                Spacer(minLength: 0)
                                if d.due.count > 5 { Text("\(d.due.count)").font(.caption2.weight(.semibold)).monospacedDigit() }
                                ForEach(d.due.prefix(5)) { x in RoundedRectangle(cornerRadius: 3).fill(x.colorHex.isEmpty ? w.quiet : Color(hex: x.colorHex)).frame(height: 11).overlay { if x.isTest { RoundedRectangle(cornerRadius: 3).strokeBorder(w.ink, lineWidth: 1.5) } } }
                                Rectangle().fill(w.line).frame(height: 1)
                                Text(d.day.instant(minute: 720, in: .gmt).formatted(utc(.dateTime.weekday(.abbreviated)))).font(.caption2.weight(d.day == today ? .bold : .regular)).foregroundStyle(d.day == today ? w.ink : w.quiet).lineLimit(1).minimumScaleFactor(0.7)
                                Text("\(d.day.day)").font(.caption.weight(d.day == today ? .bold : .regular)).monospacedDigit().foregroundStyle(d.day == today ? w.accent : w.ink)
                            }
                            .frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel("\(name(d.day, today)), \(d.due.count) due")
                        }
                    }
                }
            } else { OpenNexus() }
        }
        .dress(entry)
    }
}
