import SwiftUI
import UserNotifications
import ActivityKit
import WidgetKit
import NexusCore
import NexusArt

/// The focus timer, what widgets know, and Live Activities: everything of Nexus that is seen while the app is not.
extension MobileModel {
    // MARK: Timer

    func setFocus(_ t: FocusTimer?) { focus = t; if let home { FocusTimer.save(t, home) }; FocusAlert.set(t); Task { await Live.show(t) } }
    func startFocus(_ target: FocusTimer.Target?, minutes: Int) {
        guard store != nil else { return }
        finishFocus(); setFocus(.on(target, in: data, minutes: minutes, now: Date()))
        Task { if await reminders.allowed() == nil { _ = await reminders.ask(); FocusAlert.set(focus) } }
    }
    func pauseFocus() { guard var t = focus else { return }; t.pause(Date()); setFocus(t) }
    func resumeFocus() { guard var t = focus else { return }; t.resume(Date()); setFocus(t) }
    func addToFocus(_ m: Int) { guard var t = focus else { return }; t.add(minutes: m); setFocus(t) }
    func restFocus() { guard let t = focus else { return }; finishFocus(); setFocus(t.rest(Date())) }
    func againFocus() { guard let t = focus else { return }; finishFocus(); setFocus(t.again(Date())) }
    func stopFocus() { finishFocus(); setFocus(nil) }
    /// What was worked is filed as a finished work session, once.
    private func finishFocus() {
        guard let t = focus, let s = t.session(Date()), !data.workSessions.contains(where: { $0.id == s.id && $0.actualMinutes == s.actualMinutes }) else { return }
        change { t.record(in: &$0, now: Date()) }
    }
    /// The timer ran out while nobody looked, perhaps while the app was closed.
    func settleFocus() { guard let t = focus, t.isOver(Date()) else { return }; finishFocus() }
    var workedToday: Int { FocusTimer.worked(on: Date(), in: data, calendar: calendar) }

    /// Buttons on the Lock Screen, in widgets and in Shortcuts.
    func obey(_ c: Commands.Command) async {
        switch c {
        case .pause: pauseFocus()
        case .resume: resumeFocus()
        case .stop: stopFocus()
        case .rest: restFocus()
        case .again: againFocus()
        case .start(let m): startFocus(nil, minutes: m)
        case .done(let ref): if case .assignment(let id)? = DeepLink(URL(string: "\(DeepLink.scheme)://\(ref)") ?? DeepLink.today.url) { setDone(.assignment(id), true) } else if case .task(let id)? = DeepLink(URL(string: "\(DeepLink.scheme)://\(ref)") ?? DeepLink.today.url) { setDone(.task(id), true) }
        case .classes(let on): UserDefaults.standard.set(on, forKey: Live.classesKey)
        }
        leaveGlance(); await Live.show(focus); await showClasses(); await reminders.planNow(self)
    }

    // MARK: Widgets

    private static let glance = Glance.folder(group: Bundle.main.object(forInfoDictionaryKey: "NexusGroup") as? String, part: Bundle.main.object(forInfoDictionaryKey: "NexusPart") as? String)
    /// Leaves what widgets show, and has them drawn again only when it says something new. iOS counts how often that is asked.
    func leaveGlance() {
        guard Launch.now == nil, let folder = Self.glance else { return }
        guard store != nil else { if Glance.clear(folder) { WidgetCenter.shared.reloadAllTimelines() }; return }
        let theme = Themes.resolve(look: data.preferences.look, presets: data.presets, systemIsDark: UITraitCollection.current.userInterfaceStyle == .dark), follows = (data.preferences.look?.theme ?? "system") == "system"
        let g = Glance.make(data, now: Date(), calendar: calendar, look: Glance.Look(theme, follows: follows)), news = g.write(folder)
        let picture = folder.appendingPathComponent("back.jpg"), which = folder.appendingPathComponent("back.txt"), want = g.look?.art ?? ""
        guard ((try? String(contentsOf: which, encoding: .utf8)) ?? "") != want else { if news { WidgetCenter.shared.reloadAllTimelines() }; return }
        Task {
            if let a = ArtLibrary.find(want), let i = await ArtStills.load(a.name, .still) { try? UIImage(cgImage: i).jpegData(compressionQuality: 0.8)?.write(to: picture, options: .atomic) } else { try? FileManager.default.removeItem(at: picture) }
            try? want.write(to: which, atomically: true, encoding: .utf8); WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Classes on the Lock Screen

    /// From three quarters of an hour before the first class until the last is over, on a day that has classes.
    func showClasses() async {
        typealias S = ClassAttributes.ContentState
        func stop(_ b: ResolvedBlock) -> S.Stop { S.Stop(title: course(b.schoolClass?.courseID)?.nickname ?? b.title, room: b.room, colorHex: b.colorHex, start: b.start, end: b.end) }
        if let left = Launch.value("liveclass").flatMap(Double.init) {      // an invented class with so many minutes left, for looking at it (debug builds)
            let end = Date().addingTimeInterval(left * 60)
            return await Live.show(S(now: .init(title: "Biology 2", room: "Lab 4", colorHex: "#2f8fe0", start: end.addingTimeInterval(-50 * 60), end: end), next: .init(title: "English Literature", room: "112", colorHex: "#d94f7a", start: end.addingTimeInterval(300), end: end.addingTimeInterval(3300))))
        }
        let s = DaySnapshot.make(data, now: Date(), calendar: calendar), next = s.nextIsToday ? s.next : nil
        let wanted = UserDefaults.standard.bool(forKey: Live.classesKey) && Launch.now == nil && (s.current != nil || next.map { $0.start.timeIntervalSinceNow < 45 * 60 } == true || (next != nil && s.day.blocks.contains { $0.end < Date() }))
        await Live.show(wanted ? S(now: s.current.map(stop), next: next.map(stop)) : nil)
    }

    // MARK: Links

    func open(_ link: DeepLink) {
        guard book.current != nil else { return }
        // Two sheets cannot be up at once: the settings make way first.
        if showsSettings { showsSettings = false; Task { try? await Task.sleep(for: .seconds(0.7)); open(link) }; return }
        switch link {
        case .today: tab = .today
        case .tasks: tab = .tasks
        case .calendar(let d): if let d { showDay = d }; tab = .calendar
        case .courses: tab = .courses
        case .course(let id): if course(id) != nil { tab = .courses; courseToOpen = id }
        case .assignment(let id): if entry(.assignment(id)) != nil { visit = .work(.assignment(id)) }
        case .task(let id): if entry(.task(id)) != nil { visit = .work(.task(id)) }
        // A link never starts the timer: it opens where it is started.
        case .focus(let t, let m): focusWish = FocusWish(target: t, minutes: m); visit = .focus
        case .add(let t): visit = .add(t ?? "")
        case .search(let t): query = t ?? ""; tab = .tasks
        case .appearance: visit = .appearance
        case .reminders: visit = .reminders
        }
    }
    func focusOn(_ t: FocusTimer.Target?) { focusWish = FocusWish(target: t, minutes: nil); visit = .focus }
}
extension Commands { static weak var model: MobileModel? }
struct FocusWish: Equatable { var target: FocusTimer.Target?, minutes: Int? }
/// Something shown above everything, wherever the student is.
enum Visit: Identifiable, Equatable {
    case work(WorkEntry.Ref), focus, add(String), appearance, reminders, talk(DiscussionPlace)
    var id: String { switch self { case .work(let r): "\(r)"; case .focus: "focus"; case .add: "add"; case .appearance: "appearance"; case .talk(let d): d.url; case .reminders: "reminders" } }
}

/// The one alert of a timer. It has a name of its own, so planning the others leaves it alone.
enum FocusAlert {
    static let id = "focus-end"
    static func set(_ t: FocusTimer?) {
        let c = UNUserNotificationCenter.current(); c.removePendingNotificationRequests(withIdentifiers: [id])
        if t != nil { c.removeDeliveredNotifications(withIdentifiers: [id]) }       // a new timer is no longer about the last one
        guard let t, !t.isPaused, t.end > Date() else { return }
        let n = UNMutableNotificationContent(); n.sound = .default; n.interruptionLevel = .timeSensitive; n.userInfo = ["link": DeepLink.focus(nil, minutes: nil).url.absoluteString]
        n.title = t.phase == .rest ? "Break over" : "Time is up"; n.body = t.phase == .rest ? t.title : [t.title, "\(t.minutes) minutes"].filter { !$0.isEmpty }.joined(separator: " · ")
        c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, t.end.timeIntervalSinceNow), repeats: false)))
    }
}

/// Live Activities. Each is asked to change only when what it says does; the seconds count by themselves.
@MainActor enum Live {
    static let classesKey = "liveClasses"
    static func show(_ t: FocusTimer?) async {
        let running = Activity<FocusAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let t, ActivityAuthorizationInfo().areActivitiesEnabled, Date() < t.end.addingTimeInterval(1800) || t.isPaused else { for a in running { await a.end(nil, dismissalPolicy: .immediate) }; return }
        let c = ActivityContent(state: FocusAttributes.ContentState(t), staleDate: t.isPaused ? nil : t.end, relevanceScore: 100)
        if let a = running.first { if a.content.state != c.state || a.content.staleDate != c.staleDate { await a.update(c) }; for x in running.dropFirst() { await x.end(nil, dismissalPolicy: .immediate) } }
        else if t.end > Date() || t.isPaused { _ = try? Activity.request(attributes: FocusAttributes(), content: c) }
    }
    static func show(_ s: ClassAttributes.ContentState?) async {
        let running = Activity<ClassAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let s, ActivityAuthorizationInfo().areActivitiesEnabled else { for a in running { await a.end(nil, dismissalPolicy: .immediate) }; return }
        let c = ActivityContent(state: s, staleDate: s.now?.end ?? s.next?.start, relevanceScore: 50)
        if let a = running.first { if a.content.state != s { await a.update(c) } } else { _ = try? Activity.request(attributes: ClassAttributes(), content: c) }
    }
}
