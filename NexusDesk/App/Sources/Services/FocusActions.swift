import AppKit
import SwiftUI
import WidgetKit
import NexusArt
import NexusCore

/// The focus timer, links into Desk, and what its widgets show. The rules are the iPhone's; they live in the shared core.
@MainActor
extension AppModel {
    // MARK: Timer

    func setFocus(_ t: FocusTimer?) { focus = t; countFocus(); FocusTimer.save(t, AppPaths.root); notifications.focus(t) }
    func startFocus(_ target: FocusTimer.Target?, minutes: Int) {
        finishFocus(); setFocus(.on(target, in: data, minutes: minutes, now: Date()))
        Task { if await notifications.requestPermission() { notifications.focus(focus) } }
    }
    func pauseFocus() { guard var t = focus else { return }; if t.isPaused { t.resume(Date()) } else { t.pause(Date()) }; setFocus(t) }
    func addToFocus(_ m: Int) { guard var t = focus else { return }; t.add(minutes: m); setFocus(t) }
    func restFocus() { guard let t = focus else { return }; finishFocus(); setFocus(t.rest(Date())) }
    func againFocus() { guard let t = focus else { return }; finishFocus(); setFocus(t.again(Date())) }
    func stopFocus() { finishFocus(); setFocus(nil) }
    /// What was worked is filed as a finished work session, once.
    private func finishFocus() {
        guard let t = focus, let s = t.session(Date()), !data.workSessions.contains(where: { $0.id == s.id && $0.actualMinutes == s.actualMinutes }) else { return }
        edit { t.record(in: &$0, now: Date()) }
    }
    /// For the menu bar. Set only when it changes, so nothing is drawn in between.
    func countFocus() {
        let n = Date(), m = focus.flatMap { $0.isOver(n) ? nil : Int(($0.left(n) / 60).rounded(.up)) }
        if m != focusMinutesLeft { focusMinutesLeft = m }; settleFocus()
    }
    /// The timer ran out while nobody looked.
    func settleFocus() { guard let t = focus, t.isOver(Date()) else { return }; finishFocus() }
    func isDone(_ t: FocusTimer.Target) -> Bool {
        switch t { case .assignment(let id): data.assignments.first { $0.id == id }?.isCompleted ?? true; case .task(let id): data.tasks.first { $0.id == id }?.isCompleted ?? true }
    }
    func markDone(_ t: FocusTimer.Target) { guard !isDone(t) else { return }; switch t { case .assignment(let id): bulk(.complete, [id]); case .task(let id): toggleTask(id) } }
    /// Opens the timer's window, ready for this work.
    func focusOn(_ t: FocusTimer.Target?, minutes: Int? = nil) { focusWish = FocusWish(target: t, minutes: minutes); focusRequests += 1 }

    // MARK: Links

    /// A link opens a place or fills in a form. It never changes anything by itself.
    func open(_ link: DeepLink) {
        func settings(_ t: SettingsView.Tab) { UserDefaults.standard.set(t.rawValue, forKey: "settingsTab"); section = .settings }
        switch link {
        case .today: section = .dashboard
        case .tasks: section = .tasks
        case .calendar(let d): if let d { calendarDate = date(d) }; section = .calendar
        case .courses: selectedCourseID = nil; section = .school
        case .course(let id): if data.courses.contains(where: { $0.id == id }) { selectedCourseID = id; section = .school }
        case .assignment(let id): if let a = data.assignments.first(where: { $0.id == id && $0.deletedAt == nil }) { editor = .assignment(a, isNew: false) }
        case .task(let id): if let t = data.tasks.first(where: { $0.id == id && $0.deletedAt == nil }) { editor = .task(t, isNew: false) }
        case .focus(let t, let m): focusOn(t, minutes: m)
        case .add(let text): var t = TaskItem(title: text ?? ""); if let text { let q = QuickCaptureParser.parse(text, now: now); t.title = q.title; t.dueDate = q.due; t.hasTime = q.hasTime; t.priority = q.priority; t.recurrence = q.repeats; t.courseID = QuickCaptureParser.course(of: q, in: data)?.id }; editor = .task(t, isNew: true)
        case .search(let t): searchFor = t ?? ""; showSearch = true
        case .appearance: settings(.appearance)
        case .reminders: settings(.notifications)
        }
    }

    // MARK: Widgets

    private var glanceFolder: URL { AppPaths.root.appendingPathComponent("Glance", isDirectory: true) }
    /// Leaves what the widgets show, soon and only when it says something new.
    func leaveGlanceSoon() {
        glanceSoon?.cancel()
        glanceSoon = Task { try? await Task.sleep(for: .milliseconds(700)); if !Task.isCancelled { await leaveGlance() } }
    }
    private func leaveGlance() async {
        let folder = glanceFolder, dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua, chosen = data.preferences.look?.theme ?? "system"
        let g = Glance.make(data, now: now, calendar: schoolCalendar, look: Glance.Look(Themes.resolve(look: data.preferences.look, presets: data.presets, systemIsDark: dark), follows: chosen == "system"))
        var news = g.write(folder)
        let picture = folder.appendingPathComponent("back.jpg"), which = folder.appendingPathComponent("back.txt"), want = g.look?.art ?? ""
        if ((try? String(contentsOf: which, encoding: .utf8)) ?? "") != want {
            if let a = ArtLibrary.find(want), let i = await ArtStills.load(a.name, .still) { try? NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.8])?.write(to: picture, options: .atomic) }
            else { try? FileManager.default.removeItem(at: picture) }
            try? want.write(to: which, atomically: true, encoding: .utf8); news = true
        }
        if news { WidgetCenter.shared.reloadAllTimelines() }
    }
    /// What was ticked on a widget since the last look.
    func takeTicks() {
        for t in Glance.takeTicks(glanceFolder) {
            switch URL(string: "\(DeepLink.scheme)://\(t)").flatMap(DeepLink.init) { case .assignment(let id): markDone(.assignment(id)); case .task(let id): markDone(.task(id)); default: break }
        }
    }
}
struct FocusWish: Equatable { var target: FocusTimer.Target?, minutes: Int? }
