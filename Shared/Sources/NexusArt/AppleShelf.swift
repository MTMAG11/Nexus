import EventKit
import NexusCore

/// Apple's calendars, for writing schoolwork into one of them. Nexus finds its own events by the line at the foot of their notes, and leaves everything without it alone.
@MainActor public final class AppleShelf: CalendarShelf {
    public struct Choice: Identifiable, Equatable, Sendable { public var id: String, title: String, account: String, colorHex: String }
    private let store: EKEventStore, id: String
    public init(_ store: EKEventStore, _ id: String) { self.store = store; self.id = id }
    public static var isAllowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    /// Calendars that can be written to.
    public static func choices(_ store: EKEventStore) -> [Choice] {
        guard isAllowed else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications).map { Choice(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", colorHex: hex($0.cgColor)) }.sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }
    static func hex(_ c: CGColor?) -> String {
        guard let c, let s = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil), let p = s.components, p.count >= 3 else { return "#8B8D98" }
        return String(format: "#%02X%02X%02X", Int((p[0] * 255).rounded()), Int((p[1] * 255).rounded()), Int((p[2] * 255).rounded()))
    }
    /// A calendar named Nexus: the one that is there already, maybe from another device, or a new one beside the calendar the student uses most.
    public static func own(_ store: EKEventStore) throws -> Choice {
        guard isAllowed else { throw StoreError("Nexus isn’t allowed to use your calendars.") }
        if let c = choices(store).first(where: { $0.title == "Nexus" }) { return c }
        let places = [store.defaultCalendarForNewEvents?.source, store.sources.first { $0.sourceType == .calDAV && $0.title == "iCloud" }, store.sources.first { $0.sourceType == .local }].compactMap { $0 }
        for s in places { let c = EKCalendar(for: .event, eventStore: store); c.title = "Nexus"; c.source = s; c.cgColor = CGColor(red: 0.46, green: 0.42, blue: 0.94, alpha: 1); if (try? store.saveCalendar(c, commit: true)) != nil { return Choice(id: c.calendarIdentifier, title: c.title, account: s.title, colorHex: hex(c.cgColor)) }; store.reset() }
        throw StoreError("Nexus couldn’t make a calendar here. Choose one of yours.")
    }

    private func calendar() throws -> EKCalendar {
        guard Self.isAllowed else { throw ShelfTrouble.refused }; guard let c = store.calendar(withIdentifier: id) else { throw ShelfTrouble.gone }; guard c.allowsContentModifications else { throw ShelfTrouble.refused }; return c
    }
    private var seen: [String: EKEvent] = [:]
    public func found(from: Date, to: Date, space: Set<String>) async throws -> [CalendarExport.Found] {
        let c = try calendar(), late = Date().addingTimeInterval(-86_400); seen = [:]; var out: [CalendarExport.Found] = []
        for e in store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: [c])) {
            guard let (m, tail) = ExportMark.read(e.notes), space.contains(m.space) else { continue }; let id = e.calendarItemIdentifier
            // One the student made repeat is one event.
            guard seen[id] == nil else { continue }; seen[id] = e; out.append(.init(id: id, mark: m, isPast: e.endDate < late, tail: tail))
        }
        return out
    }
    private func fill(_ e: EKEvent, _ x: CalendarEntry, _ m: ExportMark, _ tail: String) {
        e.title = x.title; e.location = x.place.isEmpty ? nil : x.place; e.notes = ExportMark.foot(x.notes, m, tail: tail); e.url = x.url.flatMap(URL.init(string:)); e.availability = x.isFree ? .free : .busy
        if let d = x.day { let z = TimeZone.current; e.isAllDay = true; e.startDate = d.instant(minute: 0, in: z); e.endDate = (x.lastDay ?? d).instant(minute: 0, in: z) } else { e.isAllDay = false; e.startDate = x.start; e.endDate = x.end }
    }
    public func add(_ x: CalendarEntry, _ m: ExportMark) async throws { let e = EKEvent(eventStore: store); e.calendar = try calendar(); fill(e, x, m, ""); try store.save(e, span: .thisEvent, commit: false) }
    /// As it is now and not as it was when it was found: the student may have changed it meanwhile.
    private func ours(_ id: String) -> EKEvent? { guard let e = seen[id] ?? store.calendarItem(withIdentifier: id) as? EKEvent, e.calendar?.calendarIdentifier == self.id, ExportMark.read(e.notes) != nil else { return nil }; return e }
    public func change(_ id: String, _ x: CalendarEntry, _ m: ExportMark, tail: String) async throws { guard let e = ours(id) else { return }; fill(e, x, m, tail); try store.save(e, span: .thisEvent, commit: false) }
    public func remove(_ id: String) async throws { guard let e = ours(id) else { return }; try store.remove(e, span: e.hasRecurrenceRules ? .futureEvents : .thisEvent, commit: false) }
    public func finish() async throws { do { try store.commit() } catch { store.reset(); throw error } }
}
