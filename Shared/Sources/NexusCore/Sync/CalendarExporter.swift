import Foundation

/// A calendar Nexus may write into. Apple's is in NexusArt (`AppleShelf`), Google's is below.
@CoreActor public protocol CalendarShelf: AnyObject {
    /// The calendar that is written to, or a trouble when it is not there any more.
    func found(from: Date, to: Date, space: Set<String>) async throws -> [CalendarExport.Found]
    func add(_ e: CalendarEntry, _ m: ExportMark) async throws
    /// Changes the event only if it still carries a mark of Nexus's.
    func change(_ id: String, _ e: CalendarEntry, _ m: ExportMark, tail: String) async throws
    func remove(_ id: String) async throws
    /// After the last of several changes.
    func finish() async throws
}
public enum ShelfTrouble: Error, Equatable { case gone, refused }

/// Keeps the student's calendar in step with Nexus, for one Schoology account on this device. Off until the student turns it on, and apart from syncing in everything.
@CoreActor public final class CalendarExporter {
    struct Kept: Codable { var v = 1, settings = CalendarExportSettings(), calendar: String?, title: String?, book: CalendarExport.Book, at: Double?; init(_ b: CalendarExport.Book) { book = b } }
    public typealias Standing = CalendarExport.Standing
    /// How much is written in one go. The nearest days come first and the rest follows at once.
    static let most = 120
    private(set) var kept: Kept?
    private let file: URL?, shelf: @CoreActor (String) throws -> CalendarShelf, here: @CoreActor () -> (data: AppData, now: Date, calendar: Calendar)
    private var going: Task<Void, Never>?, again = false, sure = false, turn = 0
    public private(set) var standing = Standing.fine, version = 0, trouble: String?
    public var changed: @CoreActor () -> Void = {}
    /// `shelf` opens a calendar by its number. `file` is on this device only, in no backup.
    public init(file: URL?, here: @escaping @CoreActor () -> (data: AppData, now: Date, calendar: Calendar), shelf: @escaping @CoreActor (String) throws -> CalendarShelf) {
        self.file = file; self.here = here; self.shelf = shelf
        kept = file.flatMap { try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: $0)) }
    }
    public var isOn: Bool { kept?.calendar != nil }
    public var calendarID: String? { kept?.calendar }
    public var calendarTitle: String? { kept?.title }
    public var settings: CalendarExportSettings { kept?.settings ?? CalendarExportSettings() }
    public var last: Date? { kept?.at.map(Date.init(timeIntervalSince1970:)) }
    public var isBusy: Bool { going != nil }
    public var takenOut: Int { kept?.book.out.count ?? 0 }
    /// What is wrong, in words, or nothing.
    public var words: String? {
        if let trouble { return trouble }
        switch standing {
        case .fine: return nil
        case .other: return "Another device adds your schoolwork to this calendar already, so this one doesn’t."
        case .emptied: return "Your schoolwork isn’t in this calendar anymore. Nexus won’t put it back unless you say so."
        case .held: return "A lot of work just disappeared, so Nexus is waiting a few hours before taking it out of your calendar."
        }
    }

    /// Writes to this calendar from now on. Another calendar than before: what was in the old one is taken out first.
    public func start(_ id: String, title: String) async {
        if let k = kept, let was = k.calendar, was != id { guard await stop(takeOut: true) else { return } }      // what could not be taken out stays known, to be tried again
        var k = kept ?? Kept(.init(writer: ExportMark.short(UUID().uuidString, 6))); k.calendar = id; k.title = title; kept = k; standing = .fine; trouble = nil; sure = true; save(); await run()
    }
    public func set(_ s: CalendarExportSettings) { guard var k = kept else { return }; k.settings = s; kept = k; sure = true; save(); soon(0.6) }
    /// This device writes from now on, and the other one stops by itself. Also fills an emptied calendar again.
    public func takeOver() async { guard var k = kept else { return }; k.book.written = [:]; k.book.out = []; k.book.turn += 1; taking = true; kept = k; sure = true; save(); await run() }
    private var taking = false, stopping = false
    /// Stops. `takeOut`: with everything Nexus put there from today on; what is over stays.
    @discardableResult public func stop(takeOut: Bool) async -> Bool {
        // Nothing may put back what is being taken out, also not a change that was waiting for its visit.
        guard !stopping else { return false }; stopping = true; defer { stopping = false }; wait?.cancel(); turn += 1; going?.cancel(); await going?.value; going = nil; var fine = true
        if takeOut, let k = kept, let id = k.calendar { do { let h = here(), s = try shelf(id), w = CalendarExport.span(now: h.now, zone: h.calendar.timeZone); for f in try await s.found(from: w.from, to: w.to, space: spaces(h.data, k)) where !f.isPast && f.mark.writer == k.book.writer { try await s.remove(f.id) }; try await s.finish() } catch { fine = error is ShelfTrouble } }
        if !fine { trouble = "Nexus couldn’t take everything out. Check your connection and try again."; tell(); return false }
        kept = kept.map { var k = $0; k.calendar = nil; k.title = nil; k.at = nil; k.book = .init(writer: k.book.writer); return k }; standing = .fine; trouble = nil; save(); tell(); return true
    }
    /// Lets go without touching anything: another account is open now.
    public func close() { turn += 1; going?.cancel(); wait?.cancel(); changed = {} }
    public func forget() { close(); kept = nil; if let file { try? FileManager.default.removeItem(at: file) } }

    private var wait: Task<Void, Never>?
    /// Something in Nexus changed. Several changes together are one visit.
    public func soon(_ seconds: Double = 8) { guard isOn else { return }; wait?.cancel(); wait = Task { [weak self] in try? await Task.sleep(for: .seconds(seconds)); guard !Task.isCancelled else { return }; await self?.run() } }
    public func run() async {
        guard isOn, !stopping else { return }; if let going { again = true; return await going.value }
        let t = Task { @CoreActor in repeat { self.again = false; await self.once() } while self.again && !Task.isCancelled }; going = t; tell(); await t.value; if going == t { going = nil }; tell()
    }
    private func spaces(_ d: AppData, _ k: Kept) -> Set<String> { [ExportMark.space(d.syncLink?.account), k.book.space] }
    private func once() async {
        guard var k = kept, let id = k.calendar else { return }; let mine = turn, h = here(), space = ExportMark.space(h.data.syncLink?.account); var left = false
        do {
            let s = try shelf(id), w = CalendarExport.span(now: h.now, zone: h.calendar.timeZone), all = try await s.found(from: w.from, to: w.to, space: spaces(h.data, k)); guard mine == turn else { return }
            let want = CalendarExport.entries(h.data, k.settings, now: h.now, calendar: h.calendar), by = Dictionary(want.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            if taking { k.book.turn = max(k.book.turn, (all.map(\.mark.turn).max() ?? 0) + 1) }; let moved = k.book.space != space; k.book.space = space
            var p = CalendarExport.plan(want.map { ($0.key, $0.print) }, all, k.book, now: h.now.timeIntervalSince1970, sure: sure); standing = p.standing
            // The account was linked meanwhile: the same events under its name.
            if moved { for f in all where f.mark.space != space && p.change[f.id] == nil && !p.remove.contains(f.id) && by[f.mark.key] != nil { p.change[f.id] = f.mark.key } }
            func mark(_ e: CalendarEntry) -> ExportMark { ExportMark(space: space, key: e.key, writer: p.book.writer, turn: p.book.turn, print: e.print) }
            var n = 0, book = p.book; book.written = book.written.filter { !p.add.contains($0.key) }; let tails = Dictionary(all.map { ($0.id, $0.tail) }, uniquingKeysWith: { a, _ in a })
            let before = book.written; func stay() throws { if mine != turn { throw CancellationError() } }
            func note() { guard mine == turn, var now = kept else { return }; now.book = book; kept = now; save() }
            defer { note() }
            do {
            for id in p.remove { try await s.remove(id); try stay() }
            for (id, key) in p.change.sorted(by: { $0.key < $1.key }) where by[key] != nil { guard n < Self.most else { left = true; break }; try await s.change(id, by[key]!, mark(by[key]!), tail: tails[id] ?? ""); n += 1; try stay() }
            for key in p.add { guard n < Self.most else { left = true; break }; let e = by[key]!; try await s.add(e, mark(e)); book.written[key] = e.print; n += 1; try stay() }
            } catch {
                // What was written so far is kept in the calendar as well, or in neither place: an event that is only in the book would look as if the student had taken it out.
                do { try await s.finish() } catch { book.written = before }; throw error
            }
            do { try await s.finish() } catch { book.written = before; throw error }; trouble = nil; if p.standing != .other { taking = false }; if !left { sure = false }
            if var now = kept, mine == turn { now.at = h.now.timeIntervalSince1970; now.book = book; kept = now }
        } catch is CancellationError {} catch { guard mine == turn else { return }; trouble = Self.say(error) }
        if left { again = true }
    }
    private static func say(_ e: Error) -> String {
        switch e {
        case ShelfTrouble.gone: "The calendar Nexus was adding to isn’t there anymore. Turn this off and on again to start over."
        case ShelfTrouble.refused: "Nexus isn’t allowed to add to this calendar. Check its permission, or choose another calendar."
        case DriveTrouble.signedOut: "Google wants you to sign in again. Until then nothing new is added to your calendar."
        case DriveTrouble.school: "Your school doesn’t let Nexus add to this Google calendar. A personal one works."
        default: "Your calendar couldn’t be reached. Nexus tries again by itself."
        }
    }
    private func tell() { version += 1; changed() }
    private func save() {
        guard let file, let k = kept, let d = try? JSONEncoder().encode(k) else { return }; try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try? d.write(to: file, options: .atomic); FilePermissions.restrict(file)
        #if canImport(Darwin)
        var u = file, v = URLResourceValues(); v.isExcludedFromBackup = true; try? u.setResourceValues(v)
        #endif
    }
}

/// Google's side. Nexus asks for a permission that reaches the calendars it made itself and no other one, so the student's own events are out of its reach whatever happens.
@CoreActor public final class GoogleShelf: CalendarShelf {
    public static let scopes = ["https://www.googleapis.com/auth/calendar.app.created", "https://www.googleapis.com/auth/calendar.calendarlist.readonly"]
    static let title = "Nexus", about = "Your schoolwork from Nexus. Made by Nexus, which changes nothing outside this calendar."
    private let g: DriveTransport, id: String
    init(_ g: DriveTransport, _ id: String) { self.g = g; self.id = id }
    private var path: String { "/calendar/v3/calendars/\(DriveTransport.escaped(id))/events" }

    /// The calendar Nexus made in this account before, on this device or another one, or a new one.
    static func calendar(_ g: DriveTransport, zone: String) async throws -> (id: String, title: String, account: String?) {
        struct L: Decodable { struct C: Decodable { var id: String, summary: String?, summaryOverride: String?, description: String?, primary: Bool?, accessRole: String?, deleted: Bool? }; var items: [C]?, nextPageToken: String? }; var all: [L.C] = [], page: String?
        repeat { let (c, d) = try await g.look("/calendar/v3/users/me/calendarList", ["maxResults": "250"].merging(page.map { ["pageToken": $0] } ?? [:]) { $1 }); guard c == 200, let l = try? JSONDecoder().decode(L.self, from: d) else { throw DriveTrouble.busy }; all += l.items ?? []; page = l.nextPageToken } while page != nil && all.count < 2000
        let me = all.first { $0.primary == true }?.id
        for c in all.filter({ $0.deleted != true && $0.primary != true && $0.accessRole == "owner" && ($0.description ?? "").contains("Made by Nexus") }).sorted(by: { $0.id < $1.id }) {
            // Google gives it only if Nexus did make it.
            if let (code, _) = try? await g.look("/calendar/v3/calendars/\(DriveTransport.escaped(c.id))", [:]), code == 200 { return (c.id, c.summaryOverride ?? c.summary ?? title, me) }
        }
        let (c, d) = try await g.tell("POST", "/calendar/v3/calendars", ["summary": title, "description": about, "timeZone": zone]); guard c == 200, let id = (try? JSONDecoder().decode(JSONValue.self, from: d))?["id"]?.text else { throw DriveTrouble.busy }; return (id, title, me)
    }
    private struct Item: Decodable { struct P: Decodable { var date: String?, dateTime: String? }; struct X: Decodable { var `private`: [String: String]? }; var id: String, status: String?, description: String?, end: P?, extendedProperties: X? }
    private struct Page: Decodable { var items: [Item]?, nextPageToken: String? }
    public func found(from: Date, to: Date, space: Set<String>) async throws -> [CalendarExport.Found] {
        var out: [CalendarExport.Found] = []; let f = ISO8601DateFormatter(), now = Date()
        for one in space.sorted() { var page: String?; repeat {
            var q = ["singleEvents": "true", "maxResults": "2500", "timeMin": f.string(from: from), "timeMax": f.string(from: to), "privateExtendedProperty": "nexusSpace=\(one)", "fields": "nextPageToken,items(id,status,description,end,extendedProperties(private))"]; if let page { q["pageToken"] = page }
            let (c, d) = try await g.look(path, q); if c == 404 || c == 410 { throw ShelfTrouble.gone }; guard c == 200, let r = try? JSONDecoder().decode(Page.self, from: d) else { throw DriveTrouble.busy }
            for i in r.items ?? [] where i.status != "cancelled" && i.id.hasPrefix(ExportMark.head) {
                guard let m = i.extendedProperties?.private?["nexus"].flatMap(ExportMark.init), m.space == one else { continue }
                let end = i.end?.dateTime.flatMap(GoogleCalendars.moment) ?? i.end?.date.flatMap { LocalDate($0)?.instant(minute: 0, in: .current) } ?? now
                out.append(.init(id: i.id, mark: m, isPast: end < now.addingTimeInterval(-86_400), tail: i.description.flatMap { d in d.range(of: ExportMark.words).map { String(d[$0.upperBound...]) } } ?? ""))
            }; page = r.nextPageToken
        } while page != nil }
        return out
    }
    private func body(_ e: CalendarEntry, _ m: ExportMark, tail: String) -> [String: Any] {
        let f = ISO8601DateFormatter(); func at(_ d: Date, _ day: LocalDate?) -> [String: String] { day.map { ["date": $0.description] } ?? ["dateTime": f.string(from: d)] }
        var b: [String: Any] = ["summary": e.title, "start": at(e.start, e.day), "end": at(e.end, e.day == nil ? nil : (e.lastDay ?? e.day)!.adding(days: 1)), "location": e.place, "status": "confirmed", "transparency": e.isFree ? "transparent" : "opaque", "reminders": ["useDefault": false],
                                "description": (e.notes.isEmpty ? "" : e.notes + "\n\n") + ExportMark.words + tail, "extendedProperties": ["private": ["nexus": m.text, "nexusSpace": m.space]]]
        if let u = e.url { b["source"] = ["title": "Schoology", "url": u] }; return b
    }
    public func add(_ e: CalendarEntry, _ m: ExportMark) async throws {
        var b = body(e, m, tail: ""); b["id"] = ExportMark.id(m.space, m.key); let (c, _) = try await g.tell("POST", path, b); if c == 404 || c == 410 { throw ShelfTrouble.gone }
        // It was there before and was deleted, or another device was quicker. The number is the same, so it cannot become two.
        if c == 409 { return try await change(ExportMark.id(m.space, m.key), e, m, tail: "") }; guard (200..<300).contains(c) else { throw DriveTrouble.busy }
    }
    public func change(_ id: String, _ e: CalendarEntry, _ m: ExportMark, tail: String) async throws {
        guard id.hasPrefix(ExportMark.head) else { return }; let (c, _) = try await g.tell("PUT", path + "/" + DriveTransport.escaped(id), body(e, m, tail: tail)); guard (200..<300).contains(c) || c == 404 || c == 410 else { throw DriveTrouble.busy }
    }
    public func remove(_ id: String) async throws { guard id.hasPrefix(ExportMark.head) else { return }; let (c, _) = try await g.tell("DELETE", path + "/" + DriveTransport.escaped(id), nil); guard (200..<300).contains(c) || c == 404 || c == 410 else { throw DriveTrouble.busy } }
    public func finish() async throws {}
}

/// Google's calendar with its sign-in: its own, apart from the one that shows Google's events in Nexus and from Google Drive. It may be another account than either.
@CoreActor public final class GoogleExport {
    public let exporter: CalendarExporter
    private var login: GoogleLogin?, place: DriveTransport?
    private let keep: @CoreActor (String?) throws -> Void, pass: DriveDevices.Pass?
    private final class Way { var open: (@CoreActor (String) throws -> CalendarShelf)? }
    public init(_ text: String?, file: URL?, pass: DriveDevices.Pass? = nil, here: @escaping @CoreActor () -> (data: AppData, now: Date, calendar: Calendar), keep: @escaping @CoreActor (String?) throws -> Void) {
        login = text.flatMap(GoogleLogin.init(kept:)); self.keep = keep; self.pass = pass; let way = Way()
        exporter = CalendarExporter(file: file, here: here) { id in guard let o = way.open else { throw DriveTrouble.signedOut }; return try o(id) }
        way.open = { [weak self] id in guard let self else { throw CancellationError() }; return GoogleShelf(try self.google(), id) }
    }
    public var isSignedIn: Bool { login != nil }
    public var isOn: Bool { login != nil && exporter.isOn }
    public var email: String? { login?.email }
    private func google() throws -> DriveTransport {
        guard let l = login else { throw DriveTrouble.signedOut }; if let place { return place }
        let keeper = GoogleKeeper(l, other: pass) { [weak self] n in Task { @CoreActor in guard let self, let was = self.login, was.app == n.app, self.place != nil else { return }; var n = n; n.email = was.email; self.login = n; try? self.keep(n.kept) } }
        let p = DriveTransport(l.app, keeper); place = p; return p
    }
    /// Signed in just now: finds or makes the calendar, and fills it.
    public func signedIn(_ l: GoogleLogin, zone: String) async throws {
        let before = login; login = l; place = nil
        do {
            let c = try await GoogleShelf.calendar(google(), zone: zone)
            // Another Google account than before: what is in the old one goes while there is still a way to it. If Google no longer lets Nexus in there, it stays.
            if before != nil, let was = exporter.calendarID, was != c.id { let new = login; login = before; place = nil; if !(await exporter.stop(takeOut: true)) { await exporter.stop(takeOut: false) }; login = new; place = nil }
            login?.email = c.account; try keep(login?.kept); await exporter.start(c.id, title: c.title) }
        catch { login = before; place = nil; throw StoreError((error as? DriveTrouble) == .school ? "Your school doesn’t let Nexus add to this Google calendar. A personal one works." : (error as? DriveTrouble) == .signedOut ? "Google didn’t let Nexus make a calendar. Leave both boxes checked, and try again." : (error as? StoreError)?.message ?? "Google Calendar couldn’t be reached. Try again.") }
    }
    /// Stops here. Access is not ended at Google: with it would go the Drive folder of every device (docs/calendar.md).
    public func leave(takeOut: Bool) async throws { guard await exporter.stop(takeOut: takeOut) else { throw StoreError(exporter.trouble ?? "Try again.") }; try keep(nil); login = nil; place = nil }
}
