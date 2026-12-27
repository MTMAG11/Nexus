import SwiftUI
import UserNotifications
import NexusCore

/// Alerts the phone gives by itself, planned by the same rules as Nexus Desk's. Nothing is sent anywhere. Replanned after every change, so what is
/// finished or moved never alerts at the old time.
@MainActor final class Reminders: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var pending: Task<Void, Never>?
    private weak var model: MobileModel?
    func start(_ m: MobileModel) {
        model = m; center.delegate = self
        let done = UNNotificationAction(identifier: "done", title: "Mark done", options: [.authenticationRequired]), later = UNNotificationAction(identifier: "later", title: "In an hour")
        center.setNotificationCategories([UNNotificationCategory(identifier: "work", actions: [done, later], intentIdentifiers: []), UNNotificationCategory(identifier: "other", actions: [later], intentIdentifiers: [])])
    }
    /// Which this device gives, for the student's other devices.
    var kinds: Set<PlannedNotification.Kind> {
        get async {
            guard let p = model?.data.preferences, p.notificationsEnabled, await allowed() == true else { return [] }
            return Set([p.notifyAssignments ? .work : nil, p.notifyTasks ? .tasks : nil, p.notifyEvents ? .events : nil, p.notifyClasses == true ? .classes : nil, p.notifyMilestones ? .projects : nil].compactMap { $0 })
        }
    }
    /// Nil until the student has been asked.
    func allowed() async -> Bool? { switch await center.notificationSettings().authorizationStatus { case .notDetermined: nil; case .denied: false; default: true } }
    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
    /// Only the open account's: another person's titles never show on this one's lock screen.
    func plan(_ m: MobileModel) {
        guard Launch.now == nil else { return }
        pending?.cancel()
        pending = Task { @MainActor [weak m] in
            try? await Task.sleep(for: .milliseconds(400)); guard !Task.isCancelled, let m else { return }
            await fill(m)
        }
    }
    /// At once, and over when it returns: in the background nothing goes on afterwards.
    func planNow(_ m: MobileModel) async { guard Launch.now == nil else { return }; pending?.cancel(); let t = Task { await fill(m) }; pending = t; await t.value }
    /// Another account is opened, or this one is removed: what it already showed goes as well as what it planned.
    func clear() { pending?.cancel(); center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications() }
    /// Whose reminder it is. One that says nothing is from before they did, and was planned for the account that is open.
    static let owner = "account"
    private func isMine(_ c: UNNotificationContent, _ m: MobileModel) -> Bool { (c.userInfo[Self.owner] as? String).map { $0 == m.book.currentID?.uuidString } ?? true }
    #if DEBUG
    /// For a developer's own phone: what iOS showed and what waits, by kind and time. Never a title.
    private func note() async {
        func kind(_ r: UNNotificationRequest) -> String { r.identifier == FocusAlert.id ? "focus" : String(r.identifier.prefix { $0 != "-" }) }
        let shown = await center.deliveredNotifications().map { "shown \(kind($0.request)) \($0.date)" }
        let waits = await center.pendingNotificationRequests().map { "waits \(kind($0)) \(($0.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()?.description ?? "?")" }
        try? (["at \(Date())"] + shown + waits).joined(separator: "\n").write(to: AccountBook.root.appendingPathComponent("reminders-shown.txt"), atomically: true, encoding: .utf8)
    }
    #endif
    private func fill(_ m: MobileModel) async {
            #if DEBUG
            await note()
            #endif
            let whose = m.book.currentID?.uuidString
            // What is planned is planned anew. What was asked for again stays while its work does, and what is done need not be read about on the lock screen.
            func isOver(_ r: UNNotificationRequest) -> Bool { !isMine(r.content, m) || !NotificationPlanner.isWanted((r.content.userInfo["link"] as? String).flatMap(URL.init(string:)).flatMap(DeepLink.init), in: m.data) }
            center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().filter { $0.identifier != FocusAlert.id && (!$0.identifier.hasPrefix("later-") || isOver($0)) }.map(\.identifier))
            // "Time is up" says nothing any more once the student is long past it. It stayed for days (found on a phone, 2026-12-28).
            center.removeDeliveredNotifications(withIdentifiers: await center.deliveredNotifications().filter { $0.request.identifier == FocusAlert.id && $0.date < Date().addingTimeInterval(-600) }.map(\.request.identifier))
            center.removeDeliveredNotifications(withIdentifiers: await center.deliveredNotifications().map(\.request).filter { !isMine($0.content, m) || $0.content.categoryIdentifier == "work" && isOver($0) }.map(\.identifier))
            guard await allowed() == true, !Task.isCancelled, whose == m.book.currentID?.uuidString else { return }
            for n in NotificationPlanner.plan(m.data, now: Date(), calendar: m.calendar) {
                let c = UNMutableNotificationContent(); c.title = n.title; c.body = n.body; c.sound = n.silent ? nil : .default; c.interruptionLevel = n.silent ? .passive : .active; c.threadIdentifier = n.kind.rawValue
                c.userInfo[Self.owner] = whose
                if let l = n.link { c.userInfo["link"] = l.url.absoluteString; switch l { case .assignment, .task: c.categoryIdentifier = "work"; default: c.categoryIdentifier = "other" } }
                // An exact moment, so travelling between planning and alerting does not shift it.
                try? await center.add(UNNotificationRequest(identifier: n.id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, n.date.timeIntervalSinceNow), repeats: false)))
                if Task.isCancelled { return }
            }
    }
    // iOS wants to be told on the main thread that an answer was dealt with. The `async` forms of these tell it on another one, and the app was ended for it
    // each time an alert was answered while the app was closed (found 2026-12-25).
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) { show([.banner, .sound]) }
    /// Touched, or answered where it stands.
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler over: @escaping () -> Void) {
        nonisolated(unsafe) let r = r, over = over; Task { @MainActor in await self.dealWith(r); over() }
    }
    private func dealWith(_ r: UNNotificationResponse) async {
        await answered(r.actionIdentifier, r.notification.request)
    }
    /// One that was left over from another account does nothing: not its hour later, not its tick, not its page.
    func answered(_ action: String, _ r: UNNotificationRequest) async {
        guard let model, isMine(r.content, model) else { return }
        let content = r.content, link = (content.userInfo["link"] as? String).flatMap(URL.init(string:)).flatMap(DeepLink.init)
        if action == "later" { try? await center.add(UNNotificationRequest(identifier: NotificationPlanner.later(r.identifier), content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))); return }
        guard let link else { return }
        await answered(link, done: action == "done")
    }
    private func answered(_ l: DeepLink, done: Bool) async {
        guard let model else { return }; guard done else { model.open(l); return }
        switch l { case .assignment(let id): model.setDone(.assignment(id), true); case .task(let id): model.setDone(.task(id), true); default: return }
        model.leaveGlance(); await planNow(model)
    }
}

struct RemindersScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.openURL) private var openURL
    @State private var refused = false
    @AppStorage(Live.classesKey) private var classes = false
    private func minute(_ p: WritableKeyPath<Preferences, Int?>) -> Binding<Date> {
        Binding { Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(model.data.preferences[keyPath: p] ?? 0) * 60) } set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); model.change { $0.preferences[keyPath: p] = c.hour! * 60 + c.minute! } }
    }
    private func pref<V>(_ p: WritableKeyPath<Preferences, V>) -> Binding<V> { Binding { model.data.preferences[keyPath: p] } set: { v in model.change { $0.preferences[keyPath: p] = v } } }
    var body: some View {
        let on = model.data.preferences.notificationsEnabled
        Form {
            Section {
                Toggle("Remind me", isOn: Binding { on } set: { v in Task { if v, await model.reminders.ask() == false { refused = true; return }; refused = false; model.change { $0.preferences.notificationsEnabled = v } } }).accessibilityIdentifier("remind")
                if refused { Text("iPhone Settings does not allow Nexus to notify you.").font(.footnote).foregroundStyle(look.warning); Button("Open iPhone Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } } }
            }
            if on {
                Section("About") {
                    Toggle("Schoolwork", isOn: pref(\.notifyAssignments)); Toggle("My tasks", isOn: pref(\.notifyTasks)); Toggle("Events", isOn: pref(\.notifyEvents))
                    Toggle("Classes about to start", isOn: Binding { model.data.preferences.notifyClasses == true } set: { v in model.change { $0.preferences.notifyClasses = v ? true : nil } })
                }
                Section("When") {
                    Picker("Before schoolwork is due", selection: pref(\.leadHours)) { Text("2 hours").tag(2); Text("Half a day").tag(12); Text("1 day").tag(24); Text("2 days").tag(48) }
                    Picker("And again", selection: pref(\.secondLeadHours)) { Text("No").tag(Int?.none); Text("1 hour").tag(Int?.some(1)); Text("3 hours").tag(Int?.some(3)); Text("1 day").tag(Int?.some(24)); Text("3 days").tag(Int?.some(72)) }
                    Picker("Before an event", selection: pref(\.eventLeadMinutes)) { ForEach([0, 5, 10, 15, 30, 60], id: \.self) { Text($0 == 0 ? "At the time" : "\($0) minutes").tag($0) } }
                    Picker("Work due that day", selection: pref(\.morningHour)) { ForEach(6..<21, id: \.self) { h in Text(Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date())!.formatted(date: .omitted, time: .shortened)).tag(h) } }
                }
                Section {
                    Toggle("Quiet hours", isOn: Binding { model.data.preferences.quietFrom != nil } set: { v in model.change { $0.preferences.quietFrom = v ? 22 * 60 : nil; $0.preferences.quietUntil = v ? 7 * 60 : nil } }).accessibilityIdentifier("quiet")
                    if model.data.preferences.quietFrom != nil { DatePicker("From", selection: minute(\.quietFrom), displayedComponents: .hourAndMinute); DatePicker("Until", selection: minute(\.quietUntil), displayedComponents: .hourAndMinute).accessibilityIdentifier("quiet-until") }
                } footer: { if model.data.preferences.quietFrom != nil { Text("Deadline reminders wait. Classes, events and timed tasks come without a sound.") } }
            }
            Section("Lock Screen") { Toggle("Count down classes", isOn: $classes).onChange(of: classes) { Task { await model.showClasses() } } }
        }
        .formScreen(look).navigationTitle("Reminders")
        .task { if on, await model.reminders.allowed() == false { refused = true } }
    }
}
