import SwiftUI
import NexusCore
import NexusArt

/// When something is due, in the fewest words that are still exact.
enum Due {
    static func text(_ e: WorkEntry, today: LocalDate, clock: CalendarClock, saysDay: Bool = true) -> String {
        guard let day = e.day else { return "" }
        // Handed in by midnight is "today", not "11:59 PM".
        let end = e.hasTime && e.due.map { WallTime($0, zone: clock.zone).minute >= 1435 } == true
        let time = e.hasTime && !end ? " " + clock.time(e.due!) : ""
        if !saysDay { return time.trimmingCharacters(in: .whitespaces) }
        switch today.days(until: day) {
        case 0: return end ? "Tonight" : e.hasTime ? clock.time(e.due!) : "Today"
        case 1: return "Tomorrow" + time
        case -1: return "Yesterday"
        case 2...6: return clock.text(day, .dateTime.weekday(.abbreviated)) + time
        default: return clock.text(day, day.year == today.year ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year())
        }
    }
}

struct Tick: View {
    @Environment(\.look) private var look
    var done: Bool, color: Color, action: () -> Void
    @State private var place = CGPoint.zero
    var body: some View {
        Button { if !done { Celebration.shared.finished(at: place, color: color) }; action() } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title2.weight(.light)).foregroundStyle(done ? look.quiet : color)
                .contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).contentShape(Rectangle()).dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .buttonStyle(.plain).sensoryFeedback(.success, trigger: done) { !$0 && $1 }
        .onGeometryChange(for: CGPoint.self) { let f = $0.frame(in: .global); return CGPoint(x: f.midX, y: f.midY) } action: { place = $0 }
    }
}

/// On a wide screen a row opens its work beside the list instead of over it.
private struct BesideKey: EnvironmentKey { static let defaultValue: ((WorkEntry.Ref) -> Void)? = nil }
/// While several are being chosen, a touch anywhere on a row chooses it.
private struct ChosenKey: EnvironmentKey { static let defaultValue: Binding<Set<WorkEntry.Ref>>? = nil }
extension EnvironmentValues { var chosenWork: Binding<Set<WorkEntry.Ref>>? { get { self[ChosenKey.self] } set { self[ChosenKey.self] = newValue } } }
extension EnvironmentValues { var openBeside: ((WorkEntry.Ref) -> Void)? { get { self[BesideKey.self] } set { self[BesideKey.self] = newValue } } }

/// One thing to do: tick, what, which course, when.
struct WorkRow: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.openBeside) private var beside
    @Environment(\.chosenWork) private var chosen
    var entry: WorkEntry
    var showsCourse = true
    /// False under a heading that already names the day.
    var saysDay = true

    var body: some View {
        let course = model.course(entry.courseID), color = course.map { look.course($0.colorHex) } ?? look.accent
        let due = Due.text(entry, today: model.today, clock: model.clock, saysDay: saysDay)
        if let chosen {
            let on = chosen.wrappedValue.contains(entry.id)
            Button { if on { chosen.wrappedValue.remove(entry.id) } else { chosen.wrappedValue.insert(entry.id) } } label: {
                HStack(spacing: 2) { Image(systemName: on ? "checkmark.square.fill" : "square").font(.title3).foregroundStyle(on ? look.accent : look.quiet).frame(width: 44, height: 44); label(course, color, due) }
                    .padding(.vertical, 5).padding(.trailing, 14).padding(.leading, 4).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("choose-\(entry.title)")
        } else {
        HStack(alignment: .center, spacing: 2) {
            Tick(done: entry.isDone, color: color) { withAnimation(.snappy(duration: 0.24)) { model.setDone(entry.id, !entry.isDone) } }
                .accessibilityLabel(entry.isDone ? "Mark not done: \(entry.title)" : "Mark done: \(entry.title)").accessibilityIdentifier("tick-\(entry.title)")
            Group { if let beside { Button { beside(entry.id) } label: { label(course, color, due).contentShape(Rectangle()) } } else { NavigationLink(value: entry.id) { label(course, color, due).contentShape(Rectangle()) } } }      // the space between the words is part of the row
            .buttonStyle(.plain).accessibilityIdentifier("row-\(entry.title)")
            if !entry.isDone, !entry.isSettled, !type.isAccessibilitySize {
                Button { withAnimation(.snappy(duration: 0.24)) { model.setStar(entry.id, !entry.isStarred) } } label: { Image(systemName: entry.isStarred ? "star.fill" : "star").font(.footnote).foregroundStyle(entry.isStarred ? look.warning : look.quiet.opacity(0.55)).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(entry.isStarred ? "Remove from Prioritized: \(entry.title)" : "Prioritize: \(entry.title)").accessibilityIdentifier("star-\(entry.title)")
            }
        }
        .padding(.vertical, 5).padding(.trailing, entry.isDone || entry.isSettled || type.isAccessibilitySize ? 14 : 2).padding(.leading, 4)
        .contentShape(Rectangle())
        .contextMenu { WorkMenu(entry: entry) }
        }
    }
    @ViewBuilder private func label(_ course: Course?, _ color: Color, _ due: String) -> some View {
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(entry.title).strikethrough(entry.isDone).foregroundStyle(entry.isDone ? look.quiet : look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2).multilineTextAlignment(.leading)
            HStack(spacing: 5) {
                if entry.isStarred, type.isAccessibilitySize || chosen != nil { Image(systemName: "star.fill").foregroundStyle(look.warning).accessibilityLabel("Prioritized") }
                if entry.isMissing { Text("Missing").fontWeight(.semibold).foregroundStyle(look.danger) }
                if entry.isAssessment { Text("Test").fontWeight(.semibold) }
                if showsCourse, let course { Text(course.nickname ?? course.name).fontWeight(.medium).foregroundStyle(look.text(course.colorHex)).lineLimit(1) }
                else if case .task = entry.id, showsCourse { Text("My task") }
                if entry.priority == .high { Text("High").foregroundStyle(look.danger) }
            }
            .font(.footnote).foregroundStyle(look.quiet)
        }
        let when = Text(due).font(.footnote).monospacedDigit().foregroundStyle(entry.isOverdue ? look.danger : look.quiet)
        if type.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { words; if !due.isEmpty { when } }.frame(maxWidth: .infinity, alignment: .leading) }
        else { HStack(alignment: .center) { words; Spacer(minLength: 8); when.lineLimit(1).layoutPriority(1) } }
    }
}

/// The next seven days by name: what a student moves something to.
struct MoveDays: View {
    @Environment(MobileModel.self) private var model
    var to: (LocalDate) -> Void
    var body: some View {
        ForEach(0..<8, id: \.self) { n in let d = model.today.adding(days: n); Button(n == 0 ? "Today" : n == 1 ? "Tomorrow" : n == 7 ? "Next week" : model.clock.text(d, .dateTime.weekday(.wide))) { to(d) } }
    }
}
struct WorkMenu: View {
    @Environment(MobileModel.self) private var model
    var entry: WorkEntry
    var body: some View {
        Button(entry.isDone ? "Mark not done" : "Mark done", systemImage: entry.isDone ? "arrow.uturn.backward" : "checkmark") { model.setDone(entry.id, !entry.isDone) }
        if !entry.isDone { Button(entry.isStarred ? "Remove from Prioritized" : "Prioritize", systemImage: entry.isStarred ? "star.slash" : "star") { withAnimation { model.setStar(entry.id, !entry.isStarred) } } }
        if !entry.isDone { Button("Focus on this", systemImage: "timer") { model.focusOn(FocusScreen.target(entry.id)) } }
        if case .task(let id) = entry.id {
            if !entry.isDone {
                Menu("Move to", systemImage: "calendar") { MoveDays { model.move(id, to: $0) } }
            }
            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { model.deleteTask(id) } }
        }
        if let c = entry.courseID { Button("Open course", systemImage: "book.closed") { model.tab = .courses; model.courseToOpen = c } }
    }
}

/// Work under its heading, for screens that are not lists.
struct WorkPanel: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var title: String, entries: [WorkEntry], color: Color? = nil, showsCourse = true, saysDay = true
    var body: some View {
        VStack(alignment: .leading, spacing: 8 * look.gap) {
            SectionTitle(text: title, count: entries.count, color: color).padding(.horizontal, 4)
            // A card each, with its course's colour along the edge: what the extension's to-do list looks like, in a thumb's size.
            ForEach(entries) { e in
                WorkRow(entry: e, showsCourse: showsCourse, saysDay: saysDay).modifier(WorkCard(entry: e))
            }
        }
    }
}

/// A card of its own, with its course's colour along the edge.
struct WorkCard: ViewModifier {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var entry: WorkEntry
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(14, look.corner), style: .continuous)
        content.padding(.leading, 5).frame(minHeight: 58 * max(0.84, look.gap))
            .background(look.panel).overlay(alignment: .leading) { (model.course(entry.courseID).map { look.course($0.colorHex) } ?? look.accent).opacity(entry.isDone ? 0.35 : 1).frame(width: 5) }
            .clipShape(shape).overlay { shape.strokeBorder(look.line, lineWidth: max(0.5, look.border)) }
            .background { if look.hardShadow > 0 { shape.fill(look.ink).offset(x: look.hardShadow, y: look.hardShadow) } }
    }
}
extension View {
    /// The card says by itself that it opens.
    @ViewBuilder func withoutArrow() -> some View { if #available(iOS 26, *) { navigationLinkIndicatorVisibility(.hidden) } else { self } }
}

/// What just happened, and the way back.
struct NoticeBar: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var notice: MobileModel.Notice
    var body: some View {
        HStack(spacing: 12) {
            Text(notice.text).font(.subheadline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            if notice.undo != nil { Button("Undo") { withAnimation(.snappy) { model.undo() } }.font(.subheadline.weight(.semibold)).foregroundStyle(look.accent).frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("undo") }
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(minHeight: 48)
        .background(look.raised, in: RoundedRectangle(cornerRadius: max(look.corner, 4), style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: max(look.corner, 4), style: .continuous).strokeBorder(look.line) }
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4).padding(.horizontal, 14)
        .task(id: notice.id) {
            UIAccessibility.post(notification: .announcement, argument: notice.text)
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 15 : 6))
            if !Task.isCancelled, model.notice?.id == notice.id { withAnimation(.easeOut(duration: 0.18)) { model.notice = nil } }
        }
    }
}
