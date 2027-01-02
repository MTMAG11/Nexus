import SwiftUI
import EventKit
import ServiceManagement
import UniformTypeIdentifiers
import NexusCore
import NexusArt
import NexusNativeMessaging

enum Section: String, CaseIterable, Identifiable {
    case dashboard = "Today", schedule = "Schedule", calendar = "Calendar", tasks = "Tasks", school = "Courses", grades = "Grades", projects = "Projects", inbox = "Needs attention", letters = "Inbox", settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .schedule: return "clock"
        case .calendar: return "calendar"
        case .tasks: return "checklist"
        case .school: return "graduationcap"
        case .grades: return "chart.xyaxis.line"
        case .projects: return "square.stack.3d.up"
        case .inbox: return "tray"
        case .letters: return "bell"
        case .settings: return "gearshape"
        }
    }
    var color: Color {
        switch self {
        case .dashboard: return Theme.sky
        case .schedule: return Theme.moss
        case .calendar: return .red
        case .tasks: return Theme.warm
        case .school: return Theme.accent
        case .grades: return Theme.moss
        case .projects: return Theme.violet
        case .inbox, .letters: return Theme.rose
        case .settings: return .secondary
        }
    }
}

enum CalendarMode: String, CaseIterable { case day = "Day", week = "Week", month = "Month", agenda = "Agenda" }
enum ScheduleMode: String, CaseIterable { case day = "Day", week = "Week" }

/// The timetable dialogs, each about one day.
enum TimetableSheet: Identifiable {
    case setup, academic, days(SchoolDayDraft?), edit(UUID), removeDay(LocalDate), special(LocalDate), correct(LocalDate), newTerm(UUID)
    /// A schedule (timetable, schedule), optionally from a date so a change can be limited to it.
    case editDay(UUID, UUID, LocalDate?)
    var id: String {
        switch self {
        case .setup: return "setup"
        case .academic: return "academic"
        case .days: return "days"
        case .edit(let id): return "edit\(id)"
        case .removeDay(let d): return "remove\(d)"
        case .special(let d): return "special\(d)"
        case .correct(let d): return "correct\(d)"
        case .newTerm(let id): return "term\(id)"
        case .editDay(let t, let s, let d): return "day\(t)\(s)\(d.map { "\($0)" } ?? "")"
        }
    }
}

/// What the editor sheet is showing.
enum Editor: Identifiable {
    case task(TaskItem, isNew: Bool)
    case assignment(Assignment, isNew: Bool)
    /// An event of yours, and which repeat of it was opened.
    case localEvent(EventItem, isNew: Bool, at: WallTime?)
    case appleEvent(ExternalEvent)
    case newEvent(Date)
    case project(Project, isNew: Bool)
    case note(Note, isNew: Bool)
    case session(WorkSession, isNew: Bool)
    case classBlock(ResolvedBlock)

    var id: String {
        switch self {
        case .task(let t, _): return "t\(t.id)"
        case .assignment(let a, _): return "a\(a.id)"
        case .localEvent(let e, _, _): return "e\(e.id)"
        case .appleEvent(let e): return "x\(e.id)\(e.start)"
        case .newEvent(let d): return "n\(d)"
        case .project(let p, _): return "p\(p.id)"
        case .note(let n, _): return "o\(n.id)"
        case .session(let s, _): return "w\(s.id)"
        case .classBlock(let b): return "c\(b.id)"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    private(set) var data: AppData {
        didSet { Format.school = SchoolTime.zone(data.preferences) ?? .current }      // due dates are worded on the school's clock
    }
    @ObservationIgnored let store: Store
    @ObservationIgnored let calendar = CalendarService()
    let google = DeviceSync.googleDays()
    /// Schoolwork that goes the other way, into the student's own calendars.
    @ObservationIgnored private(set) lazy var exports = CalendarExports(calendar.store)
    @ObservationIgnored let notifications = NotificationService()
    let devices = DeviceSync()
    /// Schoology itself, signed in on this Mac.
    @ObservationIgnored private(set) lazy var school = SchoolDesk(self)
    @ObservationIgnored private let capturePanel = QuickCaptureController()
    @ObservationIgnored private var hotKey: HotKey?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var mail: FolderNews?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var lastFeedAttempt = Date.distantPast
    @ObservationIgnored private var lastReminderSync = Date.distantPast
    @ObservationIgnored private var reminderSyncRunning = false
    @ObservationIgnored private var eventCache: [String: [ExternalEvent]] = [:]

    /// Settings is its own window (⌘,); asking for it from anywhere just asks the window scene to open.
    var section: Section = .dashboard {
        didSet { if section == .settings { section = oldValue == .settings ? .dashboard : oldValue; settingsRequests += 1 } }
    }
    var settingsRequests = 0
    func showBrowserSettings() {
        UserDefaults.standard.set(SettingsView.Tab.browser.rawValue, forKey: "settingsTab")
        NSApp.activate(ignoringOtherApps: true)
        section = .settings
    }
    var editor: Editor?
    /// The timer that is running, this Mac's own. What was worked goes to the other devices.
    var focus: FocusTimer? = FocusTimer.load(AppPaths.root)
    var focusWish: FocusWish?
    var focusRequests = 0
    var focusMinutesLeft: Int?
    var searchFor = ""
    @ObservationIgnored var glanceSoon: Task<Void, Never>?
    var showSearch = false
    var errorMessage: String?
    /// Set when pictures from the extension could not be kept for lack of room; nothing was removed to make room.
    var assetsFull = false
    /// Changes whenever a picture is filed, so course covers show it as soon as it arrives.
    var assetsRevision = 0
    /// Grades the student chose to show here from Nexus Extension: read only, kept apart from the database.
    var grades: GradeSnapshot?
    var gradesRevision = 0
    /// Covered on this Mac's screen only (the eye). Nothing about reading, keeping or sharing them follows from it.
    var gradesHidden = UserDefaults.standard.bool(forKey: "gradesHidden") { didSet { UserDefaults.standard.set(gradesHidden, forKey: "gradesHidden") } }
    var statusMessage: String?
    var calendarMode = CalendarMode.week
    var calendarDate = Date()
    /// Shows Calendar on this Mac's clock instead of the school's. Display only: nothing that was written changes.
    var calendarLocal = UserDefaults.standard.bool(forKey: "calendarLocalTime") { didSet { UserDefaults.standard.set(calendarLocal, forKey: "calendarLocalTime") } }
    /// A change to a repeating event, waiting for which repeats it is for.
    var repeatChange: RepeatChange?
    /// Time suggested for your work, waiting for you to accept or dismiss each block.
    var plan: Planner.Plan?
    /// The day Schedule is showing.
    var scheduleDate = Date()
    var scheduleMode = ScheduleMode.day
    /// Bumped by "Jump to Now" so the timeline scrolls to the current time once, when asked.
    var scheduleJump = 0
    var showPlanning = false
    /// A half-finished timetable setup, kept so closing the window does not lose it.
    var setupPlan: SetupPlan?
    var showReport = false
    var setupStep = 0
    /// The school whose timetable the setup starts from: its days and bells are known, so only the classes are asked for.
    var setupSchool: String?
    /// A school's days from the community, while setting up from them.
    var setupFound: SchoolPlan?
    var timetableSheet: TimetableSheet?
    var selectedProjectID: UUID?
    var selectedCourseID: UUID?
    var assignmentFilter = AssignmentFilter.open
    /// Assignments waiting for the name of a new course.
    var newCourseFor: Set<UUID>?
    /// The message in the status bar can be undone.
    var statusOffersUndo = false
    /// The window's undo manager, so Edit › Undo works as it does everywhere on the Mac.
    @ObservationIgnored var undoManager: UndoManager?
    var syncingFeed = false
    var feedError: String?
    var hasFeedURL = false
    var hotKeyUnavailable = false
    /// Bumped when Apple Calendar changes so views re-read it.
    private(set) var calendarRevision = 0
    /// Changes every minute so "today" and overdue states stay current.
    private(set) var now = AppModel.clock()

    init(store: Store) {
        #if DEBUG
        DemoData.seedIfRequested(store)
        #endif
        self.store = store
        self.data = store.data
        Format.school = SchoolTime.zone(store.data.preferences) ?? .current
        calendarDate = date(schoolToday)
        self.grades = shownGrades()
        do { hasFeedURL = try Keychain.feedURL() != nil }
        catch { feedError = error.localizedDescription }
        if !store.loadWarnings.isEmpty {
            errorMessage = "\(store.loadWarnings.count) saved records could not be read. They were left untouched on disk."
        }
    }

    /// What the extension shared about a course's grade, if the student turned that on.
    func grade(for course: Course) -> CourseGrade? {
        // Only grades that belong to the account Desk is linked to are shown; otherwise they are kept, hidden, not erased.
        guard let g = grades, let owner = g.account, owner == data.syncLink?.account else { return nil }
        for id in course.sections { if let x = g.courses[id] { return x } }
        return nil
    }

    /// Linking a different account is a deliberate act (the link has to be removed first), so grades held for the old account are
    /// erased then. Unlinking alone keeps them, hidden, so linking the same account again shows them without a new transfer.
    func dropGradesOfAnotherAccount() {
        guard let g = GradeShare.read(), let owner = g.account, let link = data.syncLink?.account, owner != link else { return }
        GradeShare.erase(); refreshGrades()
    }

    /// The extension's grades, with any the student's other devices share.
    private func shownGrades() -> GradeSnapshot? { let link = data.syncLink?.account; return link == nil ? GradeShare.read() : DeviceExchange.grades(home: AppPaths.root, account: link) }
    func refreshGrades() { grades = shownGrades(); gradesRevision += 1 }
    /// Another device's changes are in the store: show them.
    /// This Mac took the account of the device that showed the setup code.
    func adopted() { data = store.data }
    /// Schoology was read on this Mac: show what it said.
    func schoolNews() { data = store.data; refreshGrades(); reschedule(); devices.soon(self) }
    /// This Mac keeps one Schoology account. Signing in here makes it this one, if it had none.
    func linkSchool(_ who: SyncAccount) throws {
        guard store.data.syncLink?.account != who else { return }
        if store.data.syncLink == nil { try Backup.safetyCopy(store, directory: AppPaths.backups, label: "before-sign-in") }
        let replica = store.replica; var failure: Error?
        try save { do { try SharedSync.adopt(who, in: &$0, replica: replica, now: Date()) } catch { failure = error } }
        if let failure { throw failure }
        dropGradesOfAnotherAccount()
    }
    func deviceNews(_ r: DeviceExchange.Report) {
        let shown = shownGrades(); if shown != grades { grades = shown; gradesRevision += 1 }
        guard r.changed else { return }
        data = store.data; if r.pictures > 0 { assetsRevision += 1 }; reschedule()
    }

    func eraseGrades() {
        GradeShare.erase(); school.eraseGrades()
        refreshGrades(); devices.soon(self)
        statusMessage = "Grades erased from Nexus Desk. Turn sharing off in the extension too, or they come back from there."
    }

    var isTestData: Bool { ProcessInfo.processInfo.environment["NEXUSDESK_HOME"] != nil }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true; google.watch(true); DeviceSync.wire(exports, self); exports.watch(true)
        notifications.start(self)
        hotKey = HotKey { [weak self] in
            MainActor.assumeIsolated { self?.showQuickCapture() }
        }
        applyHotKeySetting()
        Task { await school.start() }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: calendar.store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.externalChanged() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.devices.returned(self); self.tick(); self.google.watch(true); Task { await self.school.readIfDue() } } }
        }
        // After sleep or a change of zone, "now" and the pending alerts must be recomputed from the clock.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.clockChanged() }
        }
        NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.clockChanged() }
        }
        NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.clockChanged() }
        }
        #if DEBUG
        DemoData.importAndReport(self)
        DemoData.drawIfRequested(self)
        DeviceSyncTest.startIfRequested(self)
        #endif
        FilePermissions.restrictAll(in: AppPaths.root)
        do { try Backup.autoBackup(store, directory: AppPaths.backups) }
        catch { errorMessage = "Automatic backup failed: \(error.localizedDescription)" }
        refreshBridgeManifest()
        settleFocus(); notifications.focus(focus); leaveGlanceSoon()
        // What the extension's bridge and the widgets leave is taken in when it arrives.
        mail = FolderNews(Inbox.folders(AppPaths.inbox) + [glanceFolder]) { [weak self] in self?.takeMail() }
        tick()
        reschedule()
        DockIcon.wear(self)
    }

    /// The time the app works from. Debug builds can pin it (`NEXUSDESK_NOW=2026-12-17T10:20:00`, local time) to look at a moment of the day.
    static func clock() -> Date {
        #if DEBUG
        if let t = ProcessInfo.processInfo.environment["NEXUSDESK_NOW"] {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            if let d = f.date(from: t) { return d }
            // a bare time pins today at that time
            let g = DateFormatter(); g.dateFormat = "HH:mm"
            if let d = g.date(from: t) { let c = Calendar.current; let h = c.dateComponents([.hour, .minute], from: d); return c.date(bySettingHour: h.hour!, minute: h.minute!, second: 0, of: Date())! }
        }
        #endif
        return Date()
    }

    private func clockChanged() {
        now = AppModel.clock()
        if store.readClock() { data = store.data }
        Format.school = schoolZone
        eventCache = [:]
        calendarRevision += 1
        reschedule()
    }

    /// The next look at the clock: when the minute turns, and in between only while something is counted in seconds or other devices share with this Mac.
    /// The Mac may move a look a little, so that it wakes up once for several apps.
    func beat() {
        let toMinute = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60) + 0.05
        let often = focus?.isPaused == false || devices.isExpecting ? 5.0 : devices.isOn ? 15 : .infinity, wait = min(toMinute, often)
        timer?.invalidate()
        let t = Timer(timeInterval: wait, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = wait == toMinute ? 0.5 : wait / 5
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    private func takeMail() { processInbox(); takeTicks() }

    private func tick() {
        defer { beat() }
        let current = AppModel.clock()
        if Int(current.timeIntervalSince1970 / 60) != Int(now.timeIntervalSince1970 / 60) {
            let newDay = !Calendar.current.isDate(current, inSameDayAs: now)
            now = current
            if newDay {
                try? Backup.autoBackup(store, directory: AppPaths.backups)
                reschedule(); leaveGlanceSoon()
            }
        }
        Task { await school.readIfDue() }
        mail?.renew(); takeMail(); countFocus()       // a folder that does not tell is still looked into every minute
        if hasFeedURL && current.timeIntervalSince(lastFeedAttempt) >= Double(max(5, data.preferences.icalRefreshMinutes) * 60) {
            Task { await syncFeed() }
        }
        devices.tick(self)
        if current.timeIntervalSince(lastReminderSync) >= 120 { Task { await syncReminders() } }
    }

    private func externalChanged() {
        eventCache = [:]
        calendarRevision += 1
        Task { await syncReminders() }
    }

    // MARK: Data

    /// Something the person did: saved, and reversible with ⌘Z.
    func perform(_ name: String, announce: String? = nil, _ change: (inout AppData) -> Void) {
        let before = data
        edit(change)
        register(UndoChange(before: before, after: data), name)
        if let announce, before != data { show(announce, undo: undoManager != nil) }
    }

    func show(_ message: String, undo: Bool = false) {
        statusOffersUndo = undo
        statusMessage = message
    }

    private func register(_ change: UndoChange, _ name: String) {
        guard let undoManager, !change.isEmpty else { return }
        undoManager.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                let before = model.data
                model.edit { change.revert(&$0) }
                // Registered while undoing, so this becomes Redo.
                model.register(UndoChange(before: before, after: model.data), name)
                model.statusMessage = nil
            }
        }
        undoManager.setActionName(name)
    }

    /// Changes the app makes by itself (syncing, imports) go through here and are not undoable.
    /// A theme worn by every window while it is being looked at. Nothing is saved until it is applied.
    var tryingTheme: String?
    /// Open while the student is customizing (Studio.swift).
    var studio: Studio?
    /// All work that can be listed, Schoology’s and the student’s own.
    var workItems: [WorkEntry] { WorkList.items(data, now: now, calendar: schoolCalendar) }
    var gradeCount: Int { _ = gradesRevision; return sidebarCourses.filter { grade(for: $0) != nil }.count }

    func edit(_ change: (inout AppData) -> Void) {
        do { try save(change) }
        catch { errorMessage = "Your change could not be saved: \(error.localizedDescription)" }
    }

    private func save(_ change: (inout AppData) -> Void) throws {
        try store.mutate { change(&$0) }
        data = store.data
        reschedule()
        devices.soon(self)
        leaveGlanceSoon()
        DockIcon.wear(self); exports.touch()
    }

    /// What the student's iPhone reminds them of already.
    var remindedByPhone: Set<PlannedNotification.Kind> { NexusCore.DeviceSync.given(byPhoneIn: data, now: Date()) }
    func refreshNotifications() { reschedule() }

    private func reschedule() {
        guard data.preferences.notificationsEnabled else { notifications.schedule([], in: data); return }
        notifications.schedule(NotificationPlanner.plan(data, external: [], without: data.preferences.remindsBesidePhone == true ? [] : remindedByPhone), in: data)
    }

    func externalEvents(from: Date, to: Date) -> [ExternalEvent] {
        _ = calendarRevision
        let ids = data.preferences.selectedCalendarIDs
        let key = "\(from.timeIntervalSince1970)-\(to.timeIntervalSince1970)-\(ids.joined())-\(google.version)"
        if let cached = eventCache[key] { return cached }
        // Apple's come first: there an event can be changed.
        let events = ExternalEvent.once(calendar.events(from: from, to: to, calendarIDs: ids), google.events(from: from, to: to))
        eventCache[key] = events
        return events
    }

    /// What is on between two moments, on the school's clock unless another is asked for.
    func agenda(from: Date, to: Date, zone: TimeZone? = nil) -> [AgendaItem] {
        var calendar = Calendar.current
        calendar.timeZone = zone ?? schoolZone
        let device = TimeZone.current, shown = calendar.timeZone
        let external = externalEvents(from: from.addingTimeInterval(shown == device ? 0 : -86400), to: to.addingTimeInterval(shown == device ? 0 : 86400)).map { $0.onClock(shown, device: device) }
        return Agenda.items(data, external: external, from: from, to: to, calendar: calendar)
    }

    /// The same, less the categories and courses hidden in Calendar and Schedule.
    func visibleAgenda(from: Date, to: Date, zone: TimeZone? = nil) -> [AgendaItem] {
        let hidden = Set(data.preferences.hiddenCalendarCategories ?? []), courses = Set(data.preferences.hiddenCalendarCourses ?? [])
        return agenda(from: from, to: to, zone: zone).filter { !hidden.contains($0.category.rawValue) && !($0.courseID.map(courses.contains) ?? false) }
    }

    /// Times for classes are the school's, not the Mac's.
    var schoolZone: TimeZone { SchoolTime.zone(data.preferences) ?? TimeZone.current }

    func course(_ id: UUID?) -> Course? { data.courses.first { $0.id == id } }
    func project(_ id: UUID?) -> Project? { data.projects.first { $0.id == id } }

    // MARK: Actions

    func capture(_ text: String) {
        perform("Add Task") { QuickCaptureParser.add(text, to: &$0) }
    }

    func showQuickCapture() { capturePanel.show(model: self) }

    func newTask(project: UUID? = nil, course: UUID? = nil, due: Date? = nil) {
        var task = TaskItem(title: "", dueDate: due)
        task.projectID = project
        task.courseID = course
        editor = .task(task, isNew: true)
    }

    func newAssignment(course: Course? = nil) {
        var a = Assignment(title: "", dueDate: DueDate.dateOnly(picked: Date().addingTimeInterval(86400)))
        a.courseID = course?.id
        a.courseName = course?.name ?? ""
        editor = .assignment(a, isNew: true)
    }

    func toggleTask(_ id: UUID) {
        guard let task = data.tasks.first(where: { $0.id == id }) else { return }
        perform(task.isCompleted ? "Reopen Task" : "Complete Task", announce: task.isCompleted ? nil : "Completed “\(task.title)”") {
            TaskActions.setCompleted(!task.isCompleted, task: id, in: &$0)
        }
        if task.reminderID != nil { Task { await syncReminders() } }
    }

    func toggleAssignment(_ id: UUID) {
        guard let a = data.assignments.first(where: { $0.id == id }) else { return }
        bulk(a.isCompleted ? .reopen : .complete, [id])
    }

    func bulk(_ change: AssignmentActions.BulkChange, _ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let what = ids.count == 1 ? data.assignments.first { ids.contains($0.id) }.map { "“\($0.title)”" } ?? "assignment" : "\(ids.count) assignments"
        let (name, message): (String, String?)
        switch change {
        case .complete: (name, message) = ("Mark Done", "Completed \(what)")
        case .reopen: (name, message) = ("Mark Not Done", nil)
        case .moveToEarlier: (name, message) = ("Move to Earlier", "Moved \(what) to Earlier")
        case .delete: (name, message) = ("Delete", "Deleted \(what)")
        case .course(let course): (name, message) = ("Set Course", course.isEmpty ? "Removed the course from \(what)" : "Moved \(what) to \(course)")
        case .priorityToday: (name, message) = ("Change Priority", nil)
        }
        perform(name, announce: message) { AssignmentActions.apply(change, to: ids, in: &$0) }
    }

    // MARK: Prioritized
    func isStarred(_ day: Date?) -> Bool { Star.isOn(day, now: now, zone: schoolZone) }
    private var starDay: Date { LocalDate(now, zone: schoolZone).instant(minute: 12 * 60, in: schoolZone) }
    func star(_ ids: Set<UUID>, _ on: Bool) { bulk(.priorityToday(on ? starDay : nil), ids) }
    func star(task id: UUID, _ on: Bool) {
        let day = on ? starDay : nil
        perform("Change Priority") { d in if let i = d.tasks.firstIndex(where: { $0.id == id }) { d.tasks[i].priorityDay = day } }
    }

    /// The zone that matches the times Schoology itself has shown, while none is set.
    var suggestedTimeZone: String? {
        data.preferences.schoolTimeZone == nil ? SchoolTime.suggestedZones(for: data).first : nil
    }

    func setSchoolTimeZone(_ identifier: String?) {
        edit { SchoolTime.setZone(identifier, in: &$0) }
    }

    func open(_ item: AgendaItem) {
        switch item.kind {
        case .task(let id):
            if let t = data.tasks.first(where: { $0.id == id }) { editor = .task(t, isNew: false) }
        case .assignment(let id):
            if let a = data.assignments.first(where: { $0.id == id }) { editor = .assignment(a, isNew: false) }
        case .event(let id):
            if let e = data.events.first(where: { $0.id == id }) { editor = .localEvent(e, isNew: false, at: e.recurrence == nil ? nil : item.occurrence) }
        case .appleEvent(let id):
            if let u = google.page(id, near: item.start) { NSWorkspace.shared.open(u); return }
            // An all-day one is matched by its date: it may be shown on another clock than this Mac's.
            let day = LocalDate(item.start, zone: calendarZone), other = LocalDate(item.start, zone: schoolZone)
            if let e = externalEvents(from: item.start.addingTimeInterval(-86400), to: item.end.addingTimeInterval(86400)).first(where: {
                $0.id == id && (item.allDay ? [day, other].contains(LocalDate($0.start, zone: .current)) : $0.start == item.start)
            }) { editor = .appleEvent(e) }
        case .classBlock(let id):
            let zone = schoolZone
            if let b = TimetableEngine.blocks(from: item.start.addingTimeInterval(-1), to: item.end.addingTimeInterval(1), in: data.timetables, zone: zone).first(where: { $0.id == id }) { editor = .classBlock(b) }
        case .workSession(let id):
            if let s = data.workSessions.first(where: { $0.id == id }) { editor = .session(s, isNew: false) }
        case .projectDeadline(let id), .milestone(let id, _):
            selectedProjectID = id
            section = .projects
        }
    }

    func open(_ result: SearchResult) {
        showSearch = false
        switch result.kind {
        case .task:
            if let t = data.tasks.first(where: { $0.id == result.recordID }) { section = .tasks; editor = .task(t, isNew: false) }
        case .assignment:
            if let a = data.assignments.first(where: { $0.id == result.recordID }) { section = .school; editor = .assignment(a, isNew: false) }
        case .project:
            selectedProjectID = result.recordID
            section = .projects
        case .event:
            if let found = result.date { calendarDate = date(LocalDate(found, zone: calendarZone)); calendarMode = .day }
            section = .calendar
            if let e = data.events.first(where: { $0.id == result.recordID }) { editor = .localEvent(e, isNew: false, at: nil) }
        case .note:
            if let n = data.notes.first(where: { $0.id == result.recordID }) { section = .inbox; editor = .note(n, isNew: false) }
        }
    }

    // MARK: Schoology iCal

    func setFeedURL(_ text: String) {
        do {
            guard let url = FeedFetcher.normalize(text) else { throw StoreError("Enter the https:// or webcal:// link Schoology gave you.") }
            try Keychain.setFeedURL(url.absoluteString)
            hasFeedURL = true
            feedError = nil
            Task { await syncFeed() }
        } catch {
            feedError = error.localizedDescription
        }
    }

    func removeFeedURL() {
        do {
            try Keychain.setFeedURL(nil)
            hasFeedURL = false
            feedError = nil
        } catch { errorMessage = error.localizedDescription }
    }

    func syncFeed(announce: Bool = false) async {
        guard !syncingFeed else { return }
        let text: String
        do {
            guard let stored = try Keychain.feedURL() else { return }
            text = stored
        } catch {
            lastFeedAttempt = Date()
            feedError = error.localizedDescription
            return
        }
        guard let url = FeedFetcher.normalize(text) else {
            lastFeedAttempt = Date()
            feedError = "The saved feed address is not a valid public https link. Remove it and paste it again."
            return
        }
        syncingFeed = true
        lastFeedAttempt = Date()
        defer { syncingFeed = false }
        do {
            let body = try await FeedFetcher.fetch(url)
            let feed = try await Task.detached { try ICalParser.parse(body) }.value
            // The address may have been removed or replaced while downloading.
            guard (try? Keychain.feedURL()) == text else { return }
            var run: SyncRun?
            edit { run = FeedImporter.apply(feed, to: &$0) }
            feedError = nil
            if announce, let run {
                show(run.status == .partial ? "Schoology sync was incomplete. See Settings › Schoology."
                     : "Schoology synced: \(run.added) new, \(run.updated) updated, \(run.removed) removed")
            }
        } catch {
            feedError = error.localizedDescription
            edit { SyncHistory.record(SyncRun(date: Date(), source: .ical, status: .failed, message: error.localizedDescription), in: &$0) }
        }
    }

    /// Stops exchanging changes. Nothing is deleted: marks stay, and the stored values keep accounts apart later.
    func unlinkSync() {
        edit { $0.syncLink = nil }
        SyncQueue.clear(AppPaths.inbox)
        statusMessage = "Stopped syncing done marks with the browser extension."
    }

    // MARK: Extension imports

    /// Files queued by the bridge. Each gets a receipt the extension can ask for.
    /// Looks for anything the extension has just handed over and refreshes the calendar feed. Desk cannot call the extension:
    /// the extension syncs when Chrome is open (straight away after a change, and every two minutes).
    func checkNow() {
        processInbox()
        if hasFeedURL { Task { await syncFeed() } }
        statusMessage = "Checked for new changes."
    }

    private func processInbox() {
        Inbox.process(AppPaths.inbox) { try apply($0) }
        // Pictures sent by the extension are checked and filed here; the bridge only stages them.
        if GradeShare.drain(inbox: AppPaths.inbox, linked: data.syncLink?.account) { refreshGrades(); devices.soon(self) }
        dropGradesOfAnotherAccount()
        let filed = AssetStore.drain(inbox: AppPaths.inbox)
        if filed.stored > 0 || assetsFull != (filed.full > 0) { assetsFull = filed.full > 0; assetsRevision += 1 }
        SyncQueue.process(AppPaths.inbox) { batch in
            let replica = store.replica
            // The first link marks work done in many places at once, so a copy is kept first.
            if batch.link, store.data.syncLink == nil { try Backup.safetyCopy(store, directory: AppPaths.backups, label: "before-sync") }
            try save { _ = SharedSync.receive(batch, in: &$0, replica: replica, now: Date()) }
        }
    }

    /// Throws unless the import reached the database.
    private func apply(_ payload: ImportPayload) throws -> SyncRun {
        do {
            var run: SyncRun?
            try save { run = ExtensionImport.apply(payload, to: &$0) }
            guard let run else { throw StoreError("The import was not applied.") }
            statusOffersUndo = false
            statusMessage = "Imported from Schoology: \(run.added) new, \(run.updated) updated, \(run.unchanged) unchanged"
                + (run.conflicts > 0 ? ", \(run.conflicts) need review" : "")
            return run
        } catch {
            errorMessage = error.localizedDescription
            edit { SyncHistory.record(SyncRun(date: Date(), source: .browserExtension, status: .failed, message: error.localizedDescription), in: &$0) }
            throw error
        }
    }

    func importFile(_ url: URL) {
        do {
            _ = try apply(ExtensionImport.decode(BoundedFile.read(url, limit: ExtensionImport.maxBytes)))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// A read-only snapshot saved by the extension, taken only while the app uses its own test data. Nothing flows back.
    func importSnapshot(_ url: URL) {
        guard isTestData else { errorMessage = "Snapshots can only be imported while Nexus Desk is using its own test data, never your real data."; return }
        do {
            let snapshot = try SnapshotImport.decode(BoundedFile.read(url, limit: SnapshotImport.maxBytes))
            var plan: SnapshotImport.Plan?
            var failure: Error?
            try save { do { plan = try SnapshotImport.prepare(snapshot, to: &$0) } catch { failure = error } }
            if let failure { throw failure }
            // Pictures and grades are filed only now that the database change is saved (a failed save leaves nothing behind).
            guard let plan else { return }
            let report = SnapshotImport.commit(plan)
            refreshGrades(); assetsRevision += 1; noteSnapshot()
            statusMessage = "Snapshot imported: \(report.courses) courses, \(report.assignments) assignments, \(report.pictures) pictures" + (report.grades > 0 ? ", grades for \(report.grades)" : "")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func chooseSnapshot() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a snapshot saved by the extension (Settings › Nexus Desk › Test copy)"
        if panel.runModal() == .OK, let url = panel.url { importSnapshot(url) }
    }

    // MARK: Named looks (presets). They sync with the extension like everything else in the shared look.

    private func livePresets() -> [ThemePreset] { data.presets.filter { $0.deletedAt == nil } }

    func savePreset(named name: String, from spec: ThemeSpec) {
        guard livePresets().count < PresetTools.maxPresets, var theme = PresetTools.themeValue(spec) else { errorMessage = "No more themes can be saved."; return }
        // Made out of somebody else's: that stays with it.
        if let about = livePresets().first(where: { $0.presetID == data.preferences.look?.theme })?.theme["about"], case .object(var o) = theme { o["about"] = about; theme = .object(o) }
        let made = theme
        let id = PresetTools.newID(), unique = PresetTools.uniqueName(name, among: livePresets().map(\.name))
        edit {
            $0.presets.append(ThemePreset(presetID: id, name: unique, theme: made))
            // the adjustments are now part of the saved theme
            var l = $0.preferences.look ?? LookState(); l.theme = id; l.accent = nil; l.density = nil; l.fontScale = nil; $0.preferences.look = l
        }
        statusMessage = "Saved “\(unique)”."
    }

    func renamePreset(_ id: String, to name: String) {
        let others = livePresets().filter { $0.presetID != id }.map(\.name)
        edit { d in if let i = d.presets.firstIndex(where: { $0.presetID == id }) { d.presets[i].name = PresetTools.uniqueName(name, among: others); d.presets[i].modifiedAt = Date() } }
    }

    func duplicatePreset(_ id: String, as name: String) {
        guard livePresets().count < PresetTools.maxPresets, let src = data.presets.first(where: { $0.presetID == id }) else { return }
        let unique = PresetTools.uniqueName(name, among: livePresets().map(\.name))
        edit { $0.presets.append(ThemePreset(presetID: PresetTools.newID(), name: unique, theme: src.theme)) }
    }

    func deletePreset(_ p: ThemePreset) {
        edit { d in
            if let i = d.presets.firstIndex(where: { $0.presetID == p.presetID }) { d.presets[i].deletedAt = Date(); d.presets[i].modifiedAt = Date() }
            if d.preferences.look?.theme == p.presetID { d.preferences.look?.theme = "system" }
        }
    }

    func exportPreset(_ p: ThemePreset) {
        guard let bytes = PresetTools.export(p) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = p.name.replacingOccurrences(of: "/", with: "-") + ".nexus-theme.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try bytes.write(to: url, options: .atomic); statusMessage = "Exported “\(p.name)”." } catch { errorMessage = error.localizedDescription }
    }

    func importPreset() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a Nexus theme file"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let parsed = try PresetTools.parse(BoundedFile.read(url, limit: PresetTools.maxBytes))
            guard livePresets().count < PresetTools.maxPresets else { throw StoreError("No more themes can be saved.") }
            let unique = PresetTools.uniqueName(parsed.name, among: livePresets().map(\.name))
            edit { $0.presets.append(ThemePreset(presetID: PresetTools.newID(), name: unique, theme: parsed.theme)) }
            statusMessage = "Imported “\(unique)”."
        } catch { errorMessage = error.localizedDescription }
    }

    func chooseImportFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a file exported by the Nexus Desk browser extension"
        if panel.runModal() == .OK, let url = panel.url { importFile(url) }
    }

    // MARK: Browser bridge

    static var bridgeDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Google/Chrome/NativeMessagingHosts", isDirectory: true)
    }
    private var bridgeExecutable: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/nexus-bridge") }
    var bridgeManifest: URL { Self.bridgeDirectory.appendingPathComponent("\(BridgeHost.hostName).json") }
    var bridgeInstalled: Bool {
        _ = statusMessage
        return FileManager.default.fileExists(atPath: bridgeManifest.path)
    }

    func installBridge() {
        // A development build must not take over the installed app's registration with Chrome.
        guard !isTestData else { statusMessage = "Not available while running on test data."; return }
        do {
            _ = try BridgeHost.install(executable: bridgeExecutable, directory: Self.bridgeDirectory)
            statusMessage = "Browser connection installed. Restart Chrome if the extension can't connect."
        } catch { errorMessage = error.localizedDescription }
    }

    func removeBridge() {
        try? FileManager.default.removeItem(at: bridgeManifest)
        statusMessage = "Browser connection removed."
    }

    /// Keeps the path right if the app was moved since installing.
    private func refreshBridgeManifest() {
        guard !isTestData, FileManager.default.fileExists(atPath: bridgeManifest.path) else { return }
        _ = try? BridgeHost.install(executable: bridgeExecutable, directory: Self.bridgeDirectory)
    }

    // MARK: Apple

    func enableCalendars() async {
        do { try await calendar.requestCalendarAccess() } catch { errorMessage = error.localizedDescription }
        externalChanged()
    }

    func enableReminders() async {
        do { try await calendar.requestReminderAccess() } catch { errorMessage = error.localizedDescription }
        externalChanged()
    }

    func syncReminders() async {
        lastReminderSync = Date()
        var ids = Set(data.preferences.remindersListIDs)
        if let export = data.preferences.remindersExportListID { ids.insert(export) }
        guard !reminderSyncRunning, !ids.isEmpty, calendar.reminderAccess else { return }
        reminderSyncRunning = true
        defer { reminderSyncRunning = false }
        guard let records = await calendar.reminders(listIDs: ids) else { return }
        var plan = ReminderPlan()
        edit { plan = ReminderSync.merge(records, listIDs: ids, into: &$0) }
        // Write to Reminders first, then record the links, so a database transaction never waits on EventKit.
        var failure: String?
        var written: [UUID: (reminderID: String, fields: ReminderSnapshot)] = [:]
        for task in data.tasks {
            let fields = ReminderSync.snapshot(of: task)
            do {
                if plan.push.contains(task.id), let rid = task.reminderID {
                    try calendar.update(reminderID: rid, fields)
                    written[task.id] = (rid, fields)
                } else if plan.create.contains(task.id), let list = data.preferences.remindersExportListID {
                    written[task.id] = (try calendar.createReminder(fields, listID: list), fields)
                }
            } catch { failure = error.localizedDescription }
        }
        edit { data in
            for i in data.tasks.indices {
                guard let link = written[data.tasks[i].id] else { continue }
                data.tasks[i].reminderID = link.reminderID
                data.tasks[i].reminderSnapshot = link.fields
            }
        }
        if let failure { errorMessage = "Reminders sync problem: \(failure)" }
    }

    // MARK: Settings

    func applyHotKeySetting() {
        if data.preferences.quickCaptureEnabled && !isTestData {
            hotKeyUnavailable = !(hotKey?.register() ?? true)
        } else {
            hotKey?.unregister()
            hotKeyUnavailable = false
        }
    }

    var launchAtLogin: Bool {
        get { _ = statusMessage; return SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                statusMessage = newValue ? "Nexus Desk will open at login." : "Nexus Desk will not open at login."
            } catch { errorMessage = "Could not change the login setting: \(error.localizedDescription)" }
        }
    }

    func setNotifications(_ enabled: Bool) async {
        if enabled {
            let granted = await notifications.requestPermission()
            if !granted {
                errorMessage = "Notifications are turned off for Nexus Desk. Allow them in System Settings › Notifications."
                return
            }
        }
        edit { $0.preferences.notificationsEnabled = enabled }
    }

    /// Turns on password protection for automatic backups and encrypts the ones already on disk.
    func protectBackups(password: String) {
        do {
            let protection = try Backup.makeProtection(password: password)
            try save { $0.preferences.backupProtection = protection }
            let count = try Backup.protectExisting(in: AppPaths.backups, with: protection, password: password)
            show("Automatic backups are now encrypted" + (count > 0 ? ", including \(count) existing." : "."))
        } catch { errorMessage = "Backup protection: \(error.localizedDescription)" }
    }

    /// Backups already encrypted stay encrypted.
    func stopProtectingBackups() {
        edit { $0.preferences.backupProtection = nil }
        show("New automatic backups will not be encrypted.")
    }

    /// Without a password the backup is readable by anyone who gets the file.
    func exportBackup(password: String?) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "NexusDesk-\(Date().formatted(.iso8601.year().month().day())).nexusbackup"
        panel.message = password == nil ? "This backup is NOT encrypted." : "This backup will be encrypted with your password."
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try Backup.export(store, to: url, password: password)
                statusMessage = password == nil ? "Unencrypted backup saved." : "Encrypted backup saved."
            } catch { errorMessage = "Backup failed: \(error.localizedDescription)" }
        }
    }

    func restore(_ url: URL, password: String? = nil) {
        do {
            let safety = try Backup.restore(url, into: store, password: password, safetyDirectory: AppPaths.backups)
            data = store.data
            // Earlier undo steps belong to the replaced data.
            undoManager?.removeAllActions(withTarget: self)
            reschedule()
            applyHotKeySetting()
            statusMessage = "Restored. Your previous data was saved as \(safety.lastPathComponent)."
        } catch { errorMessage = error.localizedDescription }
    }
}
