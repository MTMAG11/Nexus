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
        preferences.dashboardOrder = nil; preferences.dashboardHidden = nil; preferences.dashboardOneColumn = nil; preferences.homeBlocks = nil
    }
}

/// What Today is made of, the same on every device: whole parts, moved as wholes. In two columns the day, the courses and what hangs on them stand at the left, what there is to do and the week beside them.
public enum HomeBlock: String, CaseIterable, Identifiable, Sendable {
    /// Work comes before pictures: what is due is seen without scrolling.
    case day, todo, courses, progress, events, projects
    public var id: String { rawValue }
    public var title: String { switch self { case .day: "Today’s schedule"; case .todo: "To do"; case .courses: "Courses"; case .progress: "Progress"; case .events: "Events"; case .projects: "Projects" } }
    /// The part that is put away with it. What there is to do cannot be.
    public var section: DashboardSection? { switch self { case .day: .classes; case .todo: nil; case .courses: .courses; case .progress: .progress; case .events: .events; case .projects: .projects } }
    public var isBeside: Bool { self == .todo || self == .progress }
    /// The smaller parts that go where it goes, as the Mac names them.
    public var sections: [DashboardSection] { switch self { case .day: [.classes]; case .todo: [.priorities, .overdue, .todos, .assignments]; case .courses: [.courses]; case .progress: [.progress]; case .events: [.events, .comingUp, .assessments]; case .projects: [.projects, .deadlines] } }

    /// Every part once, whatever was saved.
    public static func order(_ p: Preferences) -> [HomeBlock] {
        var seen = Set<HomeBlock>()
        return ((p.homeBlocks ?? []).compactMap(HomeBlock.init(rawValue:)) + allCases).filter { seen.insert($0).inserted }
    }
    /// The same on a Mac, where smaller parts could be moved before there were whole ones: until the whole ones have been arranged, that order counts.
    public static func deskOrder(_ p: Preferences) -> [HomeBlock] {
        guard p.homeBlocks == nil, let old = p.dashboardOrder, !old.isEmpty else { return order(p) }
        let l = DashboardLayout.order(p); func at(_ b: HomeBlock) -> Int { b.sections.compactMap(l.firstIndex(of:)).min() ?? 99 }
        return allCases.enumerated().sorted { (at($0.element), $0.offset) < (at($1.element), $1.offset) }.map(\.element)
    }
    /// Those that are shown.
    public static func shown(_ p: Preferences) -> [HomeBlock] { order(p).filter { $0.isShown(p) } }
    /// A part is away when all of it is: on a Mac its smaller parts could be put away one by one.
    public func isShown(_ p: Preferences) -> Bool { guard section != nil else { return true }; let away = DashboardLayout.hidden(p); return !sections.allSatisfy(away.contains) }
    public func show(_ on: Bool, in p: inout Preferences) { guard section != nil else { return }; for s in sections { DashboardLayout.setHidden(&p, s, !on) } }
    public static func move(_ b: HomeBlock, to place: Int, in p: inout Preferences, desk: Bool = false) {
        var l = desk ? deskOrder(p) : order(p); guard let i = l.firstIndex(of: b) else { return }
        l.remove(at: i); l.insert(b, at: min(max(0, place), l.count)); arrange(l, in: &p)
    }
    /// The usual order is not written down, unless an older one of the Mac's would come back in its place.
    public static func arrange(_ l: [HomeBlock], in p: inout Preferences) { p.homeBlocks = l == allCases && p.dashboardOrder == nil ? nil : l.map(\.rawValue) }
}

/// What of the work the list on Today shows.
public enum TodoPart: String, CaseIterable, Identifiable, Sendable {
    case starred, overdue, near, soon
    public var id: String { rawValue }
    public var title: String { switch self { case .starred: "Prioritized"; case .overdue: "Overdue"; case .near: "Today and tomorrow"; case .soon: "Coming up" } }
    public var section: DashboardSection { switch self { case .starred: .priorities; case .overdue: .overdue; case .near: .todos; case .soon: .assignments } }
    /// Phones put the work that is further off away as "comingUp", a name the Mac has for its calendar. Put away alone it still means that there.
    private static func oldName(_ away: Set<DashboardSection>) -> Bool { away.contains(.comingUp) && !away.contains(.events) }
    public func isShown(_ p: Preferences, desk: Bool = false) -> Bool { let away = DashboardLayout.hidden(p); return !away.contains(section) && !(self == .soon && !desk && Self.oldName(away)) }
    public func show(_ on: Bool, in p: inout Preferences) {
        if self == .soon, on, Self.oldName(DashboardLayout.hidden(p)) { DashboardLayout.setHidden(&p, .comingUp, false) }
        DashboardLayout.setHidden(&p, section, !on)
    }
}

/// What is ahead besides work: the student's own events and tests and deadlines that are further off than the list reaches.
public enum HomeAhead {
    public static func events(_ data: AppData, external: [ExternalEvent], today: LocalDate, now: Date, calendar: Calendar, days: Int = 8) -> [AgendaItem] {
        let from = today.instant(minute: 0, in: calendar.timeZone), to = today.adding(days: days).instant(minute: 0, in: calendar.timeZone)
        return Agenda.items(data, external: external, from: from, to: to, calendar: calendar).filter { i in
            switch i.kind { case .classBlock, .task, .workSession: return false; default: return !i.isDeadline && i.end > now }
        }.sorted { ($0.start, $0.title) < ($1.start, $1.title) }
    }
    public static func projects(_ data: AppData) -> [Project] { data.projects.filter { !$0.archived }.sorted { ($0.deadline ?? .distantFuture, $0.name) < ($1.deadline ?? .distantFuture, $1.name) } }
}

/// The next time a course meets, within two weeks.
public enum CourseMeets {
    public static func next(_ course: UUID, _ data: AppData, today: LocalDate, now: Date, zone: TimeZone) -> ResolvedBlock? {
        for n in 0..<14 { if let b = TimetableEngine.day(today.adding(days: n), in: data.timetables, zone: zone).blocks.first(where: { $0.schoolClass?.courseID == course && $0.end > now }) { return b } }
        return nil
    }
}

/// How the week's progress is drawn: the student's choice, the same on every device.
public enum ProgressLook: String, CaseIterable, Identifiable, Sendable {
    case rings, bars, line
    public var id: String { rawValue }
    public var title: String { switch self { case .rings: "Rings"; case .bars: "Bars"; case .line: "One line" } }
    public static func of(_ p: Preferences) -> ProgressLook { p.progressKind.flatMap(ProgressLook.init(rawValue:)) ?? .rings }
}
