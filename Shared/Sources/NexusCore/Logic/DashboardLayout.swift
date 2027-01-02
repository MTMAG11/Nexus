import Foundation

/// The cards on the dashboard. You choose their order and which ones show; the standard order is only a start.
public enum DashboardSection: String, CaseIterable, Identifiable, Sendable {
    case classes, courses, priorities, overdue, todos, assignments, events, comingUp, assessments, deadlines, projects, progress
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overdue: return "Overdue"
        case .classes: return "Today’s schedule"
        case .courses: return "Courses"
        case .priorities: return "Prioritized"
        case .todos: return "Due today and tomorrow"
        case .assignments: return "Later this week"
        case .events: return "Today’s events"
        case .comingUp: return "Coming up"
        case .assessments: return "Assessments ahead"
        case .deadlines: return "Deadlines"
        case .projects: return "Projects"
        case .progress: return "Progress"
        }
    }
}

public enum DashboardLayout {
    /// Every section once: the saved order first (ignoring anything unknown), then any section it does not mention.
    public static func order(_ preferences: Preferences) -> [DashboardSection] {
        var seen = Set<DashboardSection>()
        var result: [DashboardSection] = []
        for raw in preferences.dashboardOrder ?? [] {
            if let s = DashboardSection(rawValue: raw), seen.insert(s).inserted { result.append(s) }
        }
        for s in DashboardSection.allCases where seen.insert(s).inserted { result.append(s) }
        return result
    }

    public static func hidden(_ preferences: Preferences) -> Set<DashboardSection> {
        Set((preferences.dashboardHidden ?? []).compactMap(DashboardSection.init(rawValue:)))
    }

    /// The sections to draw, in order, leaving out hidden ones and any that have nothing to show.
    public static func visible(_ preferences: Preferences, hasContent: (DashboardSection) -> Bool) -> [DashboardSection] {
        let hide = hidden(preferences)
        return order(preferences).filter { !hide.contains($0) && hasContent($0) }
    }

    /// Splits sections between two columns in reading order: first left, second right, third left…
    public static func columns(_ sections: [DashboardSection], oneColumn: Bool) -> (left: [DashboardSection], right: [DashboardSection]) {
        guard !oneColumn else { return (sections, []) }
        var left: [DashboardSection] = [], right: [DashboardSection] = []
        for (i, s) in sections.enumerated() { if i % 2 == 0 { left.append(s) } else { right.append(s) } }
        return (left, right)
    }

    public static func moving(_ preferences: inout Preferences, _ section: DashboardSection, by offset: Int) {
        var list = order(preferences)
        guard let i = list.firstIndex(of: section) else { return }
        let j = min(max(0, i + offset), list.count - 1)
        list.remove(at: i); list.insert(section, at: j)
        preferences.dashboardOrder = list.map(\.rawValue)
    }

    public static func moveToTop(_ preferences: inout Preferences, _ section: DashboardSection) {
        moving(&preferences, section, by: -DashboardSection.allCases.count)
    }

    public static func setHidden(_ preferences: inout Preferences, _ section: DashboardSection, _ hidden: Bool) {
        var set = self.hidden(preferences)
        if hidden { set.insert(section) } else { set.remove(section) }
        preferences.dashboardHidden = set.isEmpty ? nil : set.map(\.rawValue).sorted()
    }

    public static func reset(_ preferences: inout Preferences) {
        preferences.dashboardOrder = nil; preferences.dashboardHidden = nil; preferences.dashboardOneColumn = nil
    }
}

/// What Today is made of where it is one column: whole parts, moved as wholes. In two columns the day and the courses stand at the left, the rest beside them.
public enum HomeBlock: String, CaseIterable, Identifiable, Sendable {
    /// Work comes before pictures: what is due is seen without scrolling.
    case day, todo, courses, progress
    public var id: String { rawValue }
    public var title: String { switch self { case .day: "Today’s schedule"; case .todo: "To do"; case .courses: "Courses"; case .progress: "Progress" } }
    /// The part that is put away with it. What there is to do cannot be.
    public var section: DashboardSection? { switch self { case .day: .classes; case .todo: nil; case .courses: .courses; case .progress: .progress } }
    public var isBeside: Bool { self == .todo || self == .progress }

    /// Every part once, whatever was saved.
    public static func order(_ p: Preferences) -> [HomeBlock] {
        var seen = Set<HomeBlock>()
        return ((p.homeBlocks ?? []).compactMap(HomeBlock.init(rawValue:)) + allCases).filter { seen.insert($0).inserted }
    }
    /// Those that are shown.
    public static func shown(_ p: Preferences) -> [HomeBlock] { let away = DashboardLayout.hidden(p); return order(p).filter { $0.section.map(away.contains) != true } }
    public static func move(_ b: HomeBlock, to place: Int, in p: inout Preferences) {
        var l = order(p); guard let i = l.firstIndex(of: b) else { return }
        l.remove(at: i); l.insert(b, at: min(max(0, place), l.count)); p.homeBlocks = l == allCases ? nil : l.map(\.rawValue)
    }
}

/// How the week's progress is drawn: the student's choice, the same on every device.
public enum ProgressLook: String, CaseIterable, Identifiable, Sendable {
    case rings, bars, line
    public var id: String { rawValue }
    public var title: String { switch self { case .rings: "Rings"; case .bars: "Bars"; case .line: "One line" } }
    public static func of(_ p: Preferences) -> ProgressLook { p.progressKind.flatMap(ProgressLook.init(rawValue:)) ?? .rings }
}
