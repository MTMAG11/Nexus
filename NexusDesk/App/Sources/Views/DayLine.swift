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

// MARK: The week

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
        VStack(alignment: .leading, spacing: 4) {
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
