import AppKit
import UserNotifications
import NexusCore

/// Desk's alerts, by the same plan as the iPhone's. A click opens what it is about; work can be marked done, or asked for again, on the alert itself.
@MainActor final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    private var center: UNUserNotificationCenter { .current() }
    private weak var model: AppModel?
    private var planning: Task<Void, Never>?
    private static let focusID = "focus-end"

    func start(_ m: AppModel) {
        model = m; center.delegate = self
        let done = UNNotificationAction(identifier: "done", title: "Mark Done"), later = UNNotificationAction(identifier: "later", title: "In an Hour")
        center.setNotificationCategories([UNNotificationCategory(identifier: "work", actions: [done, later], intentIdentifiers: []), UNNotificationCategory(identifier: "other", actions: [later], intentIdentifiers: [])])
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func isDenied() async -> Bool { await center.notificationSettings().authorizationStatus == .denied }

    /// Replaces what was planned. The timer's own alert stays, and what was asked for again in an hour while its work is still to be done.
    func schedule(_ plan: [PlannedNotification], in d: AppData) {
        planning?.cancel()
        planning = Task {
            func isOver(_ r: UNNotificationRequest) -> Bool { !NotificationPlanner.isWanted((r.content.userInfo["link"] as? String).flatMap { URL(string: $0) }.flatMap { DeepLink($0) }, in: d) }
            let old = await center.pendingNotificationRequests().filter { $0.identifier != Self.focusID && (!$0.identifier.hasPrefix("later-") || isOver($0)) }.map(\.identifier)
            center.removeDeliveredNotifications(withIdentifiers: await center.deliveredNotifications().map(\.request).filter { $0.content.categoryIdentifier == "work" && isOver($0) }.map(\.identifier))
            if Task.isCancelled { return }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for item in plan {
                let content = UNMutableNotificationContent()
                content.title = item.title; content.body = item.body; content.threadIdentifier = item.kind.rawValue
                content.sound = item.silent ? nil : .default; content.interruptionLevel = item.silent ? .passive : .active
                if let l = item.link { content.userInfo["link"] = l.url.absoluteString; switch l { case .assignment, .task: content.categoryIdentifier = "work"; default: content.categoryIdentifier = "other" } }
                let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.date)
                try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
                if Task.isCancelled { return }
            }
        }
    }

    /// The one alert of the focus timer.
    func focus(_ t: FocusTimer?) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.focusID])
        guard let t, !t.isPaused, t.end > Date() else { return }
        let n = UNMutableNotificationContent(); n.sound = .default; n.userInfo = ["link": DeepLink.focus(nil, minutes: nil).url.absoluteString]
        n.title = t.phase == .rest ? "Break over" : "Time is up"; n.body = t.phase == .rest ? t.title : [t.title, "\(t.minutes) minutes"].filter { !$0.isEmpty }.joined(separator: " · ")
        center.add(UNNotificationRequest(identifier: Self.focusID, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, t.end.timeIntervalSinceNow), repeats: false)))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let content = r.notification.request.content, id = r.notification.request.identifier
        if r.actionIdentifier == "later" {
            try? await center.add(UNNotificationRequest(identifier: NotificationPlanner.later(id), content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))); return
        }
        guard r.actionIdentifier == "done" || r.actionIdentifier == UNNotificationDefaultActionIdentifier, let url = (content.userInfo["link"] as? String).flatMap({ URL(string: $0) }), let link = DeepLink(url) else { return }
        await answered(link, url, done: r.actionIdentifier == "done")
    }
    private func answered(_ l: DeepLink, _ url: URL, done: Bool) {
        // Opened as a link, so that Desk's window comes back when it was closed.
        guard done else { NSWorkspace.shared.open([url], withApplicationAt: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration()); return }
        switch l { case .assignment(let id): model?.markDone(.assignment(id)); case .task(let id): model?.markDone(.task(id)); default: break }
    }
}
