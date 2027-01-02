import Foundation

/// The student's Google Calendar beside their school's, read only. It has nothing to do with Google Drive: another sign-in, another permission, and it may be another Google
/// account. Every device asks Google by itself, and nothing of it is shared, put in a backup or sent to Nexus (docs/calendar.md, "Other calendars").
///
/// What was read stays in one file on this device, so it shows without a connection. After the first reading only what changed is asked for (Google's sync token).
@CoreActor public final class GoogleCalendars {
    public struct Source: Codable, Equatable, Identifiable, Sendable { public var id: String, title: String, colorHex: String, isMain: Bool }
    struct Event: Codable, Equatable { var id: String, uid: String?, title: String, place: String?, link: String?, series: String?
        /// A date, or a moment in seconds.
        var day: String?, lastDay: String?, start: Double?, end: Double? }
    struct Book: Codable { var until: Double; var token: String?; var events: [String: Event] = [:] }
    struct Kept: Codable { var v = 1, sources: [Source] = [], chosen: [String]?, books: [String: Book] = [:], at: Double? }
    public static let scopes = ["https://www.googleapis.com/auth/calendar.calendarlist.readonly", "https://www.googleapis.com/auth/calendar.events.readonly"]
    /// How often a program that is open asks.
    public static let pace = 300.0
    static let back = 35.0, ahead = 200.0, least = 90.0, mostEvents = 20_000

    private var login: GoogleLogin?, kept: Kept, place: DriveTransport?, going: Task<Void, Never>?, turn = 0, tried = Date.distantPast
    private let file: URL, keep: @CoreActor (String?) throws -> Void, pass: DriveDevices.Pass?
    /// Something to draw anew.
    public var changed: @CoreActor () -> Void = {}
    public private(set) var version = 0
    public private(set) var trouble: DriveTrouble?
    /// `text` is what `keep` was given last, from the app's other secrets; `file` is this device's copy of the events.
    public init(_ text: String?, file: URL, pass: DriveDevices.Pass? = nil, keep: @escaping @CoreActor (String?) throws -> Void) {
        let l = text.flatMap(GoogleLogin.init(kept:)); login = l; self.file = file; self.keep = keep; self.pass = pass
        kept = l == nil ? Kept() : (try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))) ?? Kept()
    }
    public var isOn: Bool { login != nil }
    public var email: String? { login?.email }
    public var sources: [Source] { kept.sources }
    public var chosen: Set<String> { Set(kept.chosen ?? []) }
    public var last: Date? { kept.at.map(Date.init(timeIntervalSince1970:)) }
    /// What is wrong, in words. What was read before is still shown.
    public var words: String? {
        switch trouble {
        case nil: nil
        case .signedOut: "Google wants you to sign in again. Until then you see what was there last."
        case .school: "Your school doesn’t let Nexus see this Google calendar. A personal one works."
        default: "Google Calendar couldn’t be reached. You see what was there last."
        }
    }

    /// Signed in just now. Another account than before starts anew.
    public func signedIn(_ l: GoogleLogin) async throws {
        let before = login, was = before?.email, old = kept; stop(); login = l; place = nil; trouble = nil; kept = Kept()
        // The same account again keeps what was chosen. Until Google has answered, what was here before stays.
        do { try await read(first: true); try keep(login?.kept) } catch { login = before; place = nil; kept = old; if before != nil { try? keep(before?.kept); save() } else { try? keep(nil); try? FileManager.default.removeItem(at: file) }; throw StoreError(Self.say(error)) }
        if let was, was == login?.email { let there = Set(kept.sources.map(\.id)); let c = (old.chosen ?? []).filter(there.contains); if old.chosen != nil, Set(c) != chosen { choose(Set(c)) } }
    }
    /// Forgets the sign-in and what was read. Nexus's access is not ended at Google: with it would go the folder that Google Drive sync uses, for every device.
    public func leave() throws { stop(); try keep(nil); login = nil; place = nil; trouble = nil; kept = Kept(); try? FileManager.default.removeItem(at: file); tell() }
    public func choose(_ ids: Set<String>) {
        kept.chosen = ids.sorted(); kept.books = kept.books.filter { ids.contains($0.key) }; stop(); save(); tell(); Task { await refresh(force: true) }
    }
    /// Lets go of it without forgetting anything: another account is open now.
    public func close() { stop(); changed = {}; login = nil; place = nil }
    private func stop() { turn += 1; going?.cancel(); going = nil }
    /// Asks Google when it is time again. Call it whenever the program comes to the front, and now and then while it is there.
    public func refresh(force: Bool = false, now: Date = Date()) async {
        guard isOn else { return }; if let going { return await going.value }; guard force || now.timeIntervalSince(tried) >= Self.pace - 5 else { return }; tried = now
        let t = Task { @CoreActor in do { try await self.read(first: false) } catch is CancellationError {} catch { self.trouble = error as? DriveTrouble ?? .away; self.tell() } }
        going = t; await t.value; if going == t { going = nil }
    }
    private func tell() { version += 1; changed() }
    private func save() { guard isOn, let d = try? JSONEncoder().encode(kept) else { return }; try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try? d.write(to: file, options: .atomic); FilePermissions.restrict(file)
        #if canImport(Darwin)
        var u = file, v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        #endif
    }
    private static func say(_ e: Error) -> String { switch e as? DriveTrouble { case .school: "Your school doesn’t let Nexus see this Google calendar. A personal one works."; case .signedOut: "Google did not let Nexus see your calendar. Leave both boxes checked, and try again."; default: (e as? StoreError)?.message ?? "Google Calendar couldn’t be reached. Try again." } }

    // MARK: Reading

    private struct Entry: Decodable { var id: String, summary: String?, summaryOverride: String?, backgroundColor: String?, primary: Bool?, selected: Bool?, deleted: Bool? }
    private struct Point: Decodable { var date: String?, dateTime: String? }
    private struct Item: Decodable { var id: String, status: String?, summary: String?, description: String?, location: String?, htmlLink: String?, iCalUID: String?, recurringEventId: String?, eventType: String?, start: Point?, end: Point?; struct Guest: Decodable { var me: Bool?, responseStatus: String?; enum CodingKeys: String, CodingKey { case me = "self", responseStatus } }; var attendees: [Guest]? }
    private struct Page<T: Decodable>: Decodable { var items: [T]?, nextPageToken: String?, nextSyncToken: String? }
    private struct TooOld: Error {}
    private struct Gone: Error {}

    private func google() throws -> DriveTransport {
        guard let l = login else { throw CancellationError() }; if let place { return place }
        let keeper = GoogleKeeper(l, other: pass) { [weak self] n in Task { @CoreActor in guard let self, let was = self.login, was.app == n.app, self.place != nil else { return }; var n = n; n.email = was.email; self.login = n; try? self.keep(n.kept) } }
        let p = DriveTransport(l.app, keeper); place = p; return p
    }
    private func pages<T: Decodable>(_ path: String, _ q: [String: String], _ mine: Int) async throws -> (items: [T], token: String?) {
        var out: [T] = [], page: String?, p = try google(), n = 0; _ = p
        repeat {
            p = try google(); var q = q; if let page { q["pageToken"] = page }; let (c, d) = try await p.look(path, q); guard mine == turn else { throw CancellationError() }
            if c == 410 { throw TooOld() }; if c == 404 { throw Gone() }; guard c == 200, let r = try? JSONDecoder().decode(Page<T>.self, from: d) else { throw DriveTrouble.busy }
            out += r.items ?? []; page = r.nextPageToken; n += 1; if page == nil { return (out, r.nextSyncToken) }
        } while n < 60 && out.count < Self.mostEvents
        return (out, nil)
    }
    private func read(first: Bool) async throws {
        let mine = turn; var next = kept
        let list: [Entry] = try await pages("/calendar/v3/users/me/calendarList", ["maxResults": "250", "fields": "nextPageToken,items(id,summary,summaryOverride,backgroundColor,primary,selected,deleted)"], mine).items.filter { $0.deleted != true }
        next.sources = list.map { Source(id: $0.id, title: $0.summaryOverride ?? $0.summary ?? "Calendar", colorHex: $0.backgroundColor.flatMap { $0.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil ? $0 : nil } ?? "#8B8D98", isMain: $0.primary == true) }.sorted { ($0.isMain ? 0 : 1, $0.title) < ($1.isMain ? 0 : 1, $1.title) }
        // At first what Google's own page shows. Later only what the student ticked: a new calendar appears in the list and nowhere else.
        if next.chosen == nil { next.chosen = list.filter { $0.selected == true || $0.primary == true }.map(\.id).sorted() }
        if let main = list.first(where: { $0.primary == true })?.id, login?.email != main { login?.email = main; if let l = login { try keep(l.kept) } }
        let there = Set(list.map(\.id)); next.books = next.books.filter { there.contains($0.key) }
        // One calendar Google has trouble with does not hold up the others: it stays as it was read last.
        var read = 0, missed = 0
        for id in next.chosen ?? [] where there.contains(id) { do { next.books[id] = try await book(id, next.books[id], mine); read += 1 } catch is Gone { next.books[id] = nil } catch DriveTrouble.busy { missed += 1 } }
        if missed > 0, first || read == 0 { throw DriveTrouble.busy }
        next.at = Date().timeIntervalSince1970; let old = trouble; trouble = missed > 0 ? .busy : nil; let isNew = first || old != trouble || next.sources != kept.sources || next.chosen != kept.chosen || next.books.mapValues(\.events) != kept.books.mapValues(\.events)
        kept = next; save(); if isNew { tell() }
    }
    private func book(_ id: String, _ had: Book?, _ mine: Int) async throws -> Book {
        let path = "/calendar/v3/calendars/\(DriveTransport.escaped(id))/events", what = "nextPageToken,nextSyncToken,items(id,status,summary,description,location,htmlLink,iCalUID,recurringEventId,eventType,start,end,attendees(self,responseStatus))", now = Date(), base = ["singleEvents": "true", "maxResults": "2500", "fields": what]
        if var b = had, let t = b.token, b.until > now.addingTimeInterval(Self.least * 86_400).timeIntervalSince1970 {
            do { let r: (items: [Item], token: String?) = try await pages(path, base.merging(["syncToken": t]) { a, _ in a }, mine); for i in r.items { b.events[i.id] = Self.event(i) }; b.token = r.token; return b } catch is TooOld {}      // Google forgot what was new: all of it once more
        }
        let until = now.addingTimeInterval(Self.ahead * 86_400); func stamp(_ d: Date) -> String { ISO8601DateFormatter().string(from: d) }
        let r: (items: [Item], token: String?) = try await pages(path, base.merging(["timeMin": stamp(now.addingTimeInterval(-Self.back * 86_400)), "timeMax": stamp(until)]) { a, _ in a }, mine)
        return Book(until: until.timeIntervalSince1970, token: r.token, events: Dictionary(r.items.compactMap { i in Self.event(i).map { (i.id, $0) } }, uniquingKeysWith: { _, b in b }))
    }
    /// Nil for what is not shown: cancelled, turned down, where somebody works, or put there by Nexus.
    private static func event(_ i: Item) -> Event? {
        guard i.status != "cancelled", !ExportMark.isOurs(uid: i.iCalUID ?? i.id, notes: i.description), !["workingLocation", "birthday"].contains(i.eventType ?? ""), !(i.attendees ?? []).contains(where: { $0.me == true && $0.responseStatus == "declined" }), let s = i.start else { return nil }
        var e = Event(id: i.id, uid: i.iCalUID, title: String((i.summary ?? "Busy").prefix(300)), place: i.location.map { String($0.prefix(300)) }, link: i.htmlLink.flatMap { $0.hasPrefix("https://") ? $0 : nil }, series: i.recurringEventId)
        if let d = s.date, let a = LocalDate(d) { e.day = d; e.lastDay = (i.end?.date.flatMap { LocalDate($0) }.map { max(a, $0.adding(days: -1)) } ?? a).description; return e }
        guard let a = s.dateTime.flatMap(moment) else { return nil }; e.start = a.timeIntervalSince1970; e.end = max(a, i.end?.dateTime.flatMap(moment) ?? a).timeIntervalSince1970; return e
    }
    static func moment(_ t: String) -> Date? { let f = ISO8601DateFormatter(); if let d = f.date(from: t) { return d }; f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.date(from: t) }

    /// What is on between two moments, as the other calendars give it: a whole day is the device's midnights, for `onClock` to put right.
    public func events(from: Date, to: Date, device: TimeZone = .current) -> [ExternalEvent] {
        guard isOn else { return [] }; let about = Dictionary(kept.sources.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), on = chosen; var out: [ExternalEvent] = []
        for (id, b) in kept.books where on.contains(id) { for e in b.events.values {
            let whole = e.day.flatMap { LocalDate($0) }, a = whole?.instant(minute: 0, in: device) ?? Date(timeIntervalSince1970: e.start ?? 0), z = whole.map { w in (e.lastDay.flatMap { LocalDate($0) } ?? w).adding(days: 1).instant(minute: 0, in: device) } ?? Date(timeIntervalSince1970: e.end ?? 0)
            guard a < to, z > from || a >= from else { continue }
            var x = ExternalEvent(id: "google:" + e.id, title: e.title, start: a, end: z, allDay: whole != nil, calendarID: id, calendarName: about[id]?.title ?? "Google Calendar", colorHex: about[id]?.colorHex ?? "#8B8D98", location: e.place ?? "", editable: false); x.uid = e.uid; x.link = e.link; x.repeats = e.series != nil; out.append(x)
        } }
        return out.sorted { ($0.start, $0.title, $0.id) < ($1.start, $1.title, $1.id) }
    }
}

extension ExternalEvent {
    /// The same event out of several calendars is one: a Google account that is also in Apple Calendar, or an invitation that lies in two. The first list wins, so put the one first
    /// in which it can be changed. Two are the same when their number and their start agree, or their title, start and end. What the student made in Nexus, and deadlines, are told apart by `Agenda`.
    public static func once(_ lists: [ExternalEvent]...) -> [ExternalEvent] {
        var seen = Set<String>(), out: [ExternalEvent] = []
        for e in lists.joined() {
            let at = Int(e.start.timeIntervalSince1970 / 60), a = e.uid.map { "\($0)|\(at)" }, b = "\(TextNormalize.key(e.title))|\(at)|\(Int(e.end.timeIntervalSince1970 / 60))|\(e.allDay)"
            guard !(a.map(seen.contains) ?? false), !seen.contains(b) else { continue }; if let a { seen.insert(a) }; seen.insert(b); out.append(e)
        }
        return out
    }
}
