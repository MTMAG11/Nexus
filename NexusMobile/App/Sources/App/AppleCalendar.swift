import EventKit
import EventKitUI
import SwiftUI
import NexusCore
import NexusArt

/// The phone's own calendars beside the school's. Only shown: nothing of them is stored, shared with other devices or put in a backup,
/// and which ones are shown is kept on this phone, for each account by itself.
@MainActor @Observable final class AppleCalendar {
    struct Source: Identifiable { var id: String, title: String, account: String, colorHex: String }
    @ObservationIgnored let store = EKEventStore()
    private(set) var isAllowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    private(set) var isRefused = AppleCalendar.refused
    private(set) var chosen: Set<String> = []
    /// Something changed in Calendar: whoever shows events asks again.
    private(set) var version = 0
    @ObservationIgnored private var account = ""
    @ObservationIgnored private var kept: (key: String, events: [ExternalEvent]) = ("", [])
    private static var refused: Bool { [.denied, .restricted, .writeOnly].contains(EKEventStore.authorizationStatus(for: .event)) }
    private var key: String { "appleCalendars-" + account }

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.changed() } }
    }
    func use(_ account: String?) { self.account = account ?? ""; chosen = Set(UserDefaults.standard.stringArray(forKey: key) ?? []); changed() }
    private func changed() { kept = ("", []); version += 1 }
    /// Access can be given or taken in the phone's Settings while Nexus is away.
    func look() { let a = EKEventStore.authorizationStatus(for: .event) == .fullAccess; isRefused = Self.refused; if a != isAllowed { isAllowed = a; changed() } }
    func ask() async {
        _ = try? await store.requestFullAccessToEvents(); look()
        #if DEBUG
        // An invented event for a test, in a simulator's own calendar.
        if isAllowed, TestCopy.mayErase, let t = Launch.value("appleevent"), let c = store.defaultCalendarForNewEvents {
            let n = Launch.now ?? Date(), near = store.events(matching: store.predicateForEvents(withStart: n.addingTimeInterval(-86400), end: n.addingTimeInterval(86400), calendars: [c]))
            for e in near where e.title.hasPrefix(t) { try? store.remove(e, span: .thisEvent) }
            for whole in [false, true] { let e = EKEvent(eventStore: store); e.title = whole ? t + " all day" : t; e.calendar = c; e.isAllDay = whole; e.startDate = n.addingTimeInterval(whole ? 0 : 3600); e.endDate = n.addingTimeInterval(whole ? 0 : 7200); try? store.save(e, span: .thisEvent) }
        }
        #endif
        if isAllowed, chosen.isEmpty { choose(Set(sources.map(\.id))) } }
    func choose(_ ids: Set<String>) { chosen = ids; UserDefaults.standard.set(ids.sorted(), forKey: key); changed() }
    static func forget(_ account: String) { UserDefaults.standard.removeObject(forKey: "appleCalendars-" + account) }

    var sources: [Source] {
        guard isAllowed else { return [] }
        return store.calendars(for: .event).filter { $0.type != .birthday }.map { Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", colorHex: Self.hex($0.cgColor)) }.sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }
    private static func hex(_ c: CGColor?) -> String {
        guard let c, let s = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil), let p = s.components, p.count >= 3 else { return "#8B8D98" }
        return String(format: "#%02X%02X%02X", Int((p[0] * 255).rounded()), Int((p[1] * 255).rounded()), Int((p[2] * 255).rounded()))
    }

    /// Events between two moments, for a calendar on that clock. The same question twice in a row, as drawing asks it, is answered once.
    func events(from: Date, to: Date, zone: TimeZone) -> [ExternalEvent] {
        _ = version
        guard isAllowed, !chosen.isEmpty else { return [] }
        let k = "\(from.timeIntervalSince1970)|\(to.timeIntervalSince1970)|\(zone.identifier)"; if kept.key == k { return kept.events }
        let from = LocalDate(from, zone: zone).adding(days: -1).instant(minute: 0, in: zone), to = LocalDate(to, zone: zone).adding(days: 2).instant(minute: 0, in: zone)
        let of = store.calendars(for: .event).filter { chosen.contains($0.calendarIdentifier) }; guard !of.isEmpty else { return [] }
        let found = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: of)).filter { !ExportMark.isOurs(uid: $0.calendarItemExternalIdentifier, notes: $0.notes) }.map { e in
            ExternalEvent(id: e.eventIdentifier ?? e.calendarItemIdentifier, title: e.title ?? "Untitled", start: e.startDate, end: e.endDate, allDay: e.isAllDay, calendarID: e.calendar.calendarIdentifier, calendarName: e.calendar.title,
                          colorHex: Self.hex(e.calendar.cgColor), location: e.location ?? "").onClock(zone, device: .current)
        }
        kept = (k, found); return found
    }
    /// The occurrence itself: repeats share one identifier.
    func event(_ id: String, start: Date) -> EKEvent? {
        let near = store.events(matching: store.predicateForEvents(withStart: start.addingTimeInterval(-172_800), end: start.addingTimeInterval(172_800), calendars: nil)).filter { ($0.eventIdentifier ?? $0.calendarItemIdentifier) == id }
        return near.min { abs($0.startDate.timeIntervalSince(start)) < abs($1.startDate.timeIntervalSince(start)) }
    }
}

/// Apple's own page of an event, where it is changed.
struct AppleEventPage: UIViewControllerRepresentable {
    struct Shown: Identifiable { let id = UUID(); var event: EKEvent }
    var event: EKEvent, done: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UINavigationController {
        let c = EKEventViewController(); c.event = event; c.allowsEditing = true; c.allowsCalendarPreview = false; c.delegate = context.coordinator
        return UINavigationController(rootViewController: c)
    }
    func updateUIViewController(_ c: UINavigationController, context: Context) {}
    final class Coordinator: NSObject, EKEventViewDelegate {
        var done: () -> Void
        init(_ done: @escaping () -> Void) { self.done = done }
        func eventViewController(_ c: EKEventViewController, didCompleteWith action: EKEventViewAction) { done() }
    }
}

struct AppleCalendarScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let apple = model.apple, _ = apple.version, all = apple.sources
        Form {
            if apple.isAllowed {
                ForEach(all.reduce(into: [String]()) { if $0.last != $1.account { $0.append($1.account) } }, id: \.self) { a in
                    Section(a) { ForEach(all.filter { $0.account == a }) { s in
                        Toggle(isOn: Binding { apple.chosen.contains(s.id) } set: { on in var c = apple.chosen; if on { c.insert(s.id) } else { c.remove(s.id) }; apple.choose(c) }) {
                            HStack(spacing: 10) { Circle().fill(Color(hex: s.colorHex)).frame(width: 10, height: 10); Text(s.title) }
                        }.accessibilityIdentifier("calendar-\(s.title)")
                    } }
                }
                if all.isEmpty { Text("No calendars on this phone.").foregroundStyle(look.quiet) }
                Section {} footer: { Text("Shown on this phone only. Not shared, not in backups.") }
            } else if apple.isRefused {
                Section { Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } } footer: { Text("Nexus may not see your calendars. In Settings, Calendars, choose Full Access.") }
            } else {
                Section { Button("Show my calendars") { Task { await apple.ask() } }.accessibilityIdentifier("allow-calendar") } header: { if GoogleApp.calendar != nil { Text("Apple Calendar") } } footer: { Text("Your iPhone’s events beside your classes and deadlines. They stay on this phone.") }
            }
            GoogleCalendarParts(model.google)
            if model.book.current?.kind != .sample { CalendarExportParts(model.exports, ask: { _ = try? await apple.store.requestFullAccessToEvents(); apple.look() }, settings: { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }) }
        }
        .formScreen(look).navigationTitle("Other calendars").navigationBarTitleDisplayMode(.inline).onAppear { apple.look() }
    }
}
