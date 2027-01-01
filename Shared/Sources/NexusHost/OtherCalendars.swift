import Foundation
import NexusCore

// The student's Google Calendar on Windows and Android, read only and apart from Google Drive (docs/calendar.md). NexusCore's `GoogleCalendars` does the work; this says it in JSON.
// Windows: `calendar.google.begin` gives the page and `calendar.google.finish` takes the address that came back. Android: the system hands out passes, `calendar.google.pass` takes the first
// and the host call `google.days` gets each one after it.
extension Engine {
    private var offer: GoogleApp? { GoogleApp.calendar ?? googleApp.flatMap { $0.calendars == true ? $0 : nil } }
    /// Those of the account that is open.
    var googleDays: GoogleCalendars? {
        guard offer != nil, let id = book.currentID else { return nil }; if let d = daysBook, d.id == id { return d.days }; daysBook?.days.close()
        let host = self.host; var pass: DriveDevices.Pass?
        if googleBySystem { pass = { [weak self] () async throws -> (pass: String, ends: Date) in try await Engine.pass(host, "google.days", await self?.daysBook?.days.email ?? "") } }
        let keeping: @CoreActor (String?) throws -> Void = { [weak self] (v: String?) in try self?.keep(v, .days, id) }
        let d = GoogleCalendars(secret(.days, id), file: folder(of: id).appendingPathComponent("google-calendar.json"), pass: pass, keep: keeping)
        d.changed = { [weak self] in self?.derive() }; daysBook = (id, d); return d
    }
    func otherEvents(from: Date, to: Date) -> [ExternalEvent] { ExternalEvent.once(googleDays?.events(from: from, to: to, device: zone) ?? []) }
    /// The program asks how things stand all the time while it is in front. Google is asked when it is time, and nobody waits for it.
    func refreshDays() { if let d = googleDays, d.isOn { Task { await d.refresh() } } }

    /// Nil: not one of these.
    func calendarAnswer(_ what: String, _ q: Ask) async throws -> Answer? {
        guard what == "calendar.google" || what.hasPrefix("calendar.google.") else { return nil }; guard let a = offer, let d = googleDays else { return ["offered": false] }
        func signed(_ l: GoogleLogin) async throws { try await d.signedIn(l) }
        switch what {
        case "calendar.google.begin":
            guard let back = q.text("redirect"), let u = URL(string: back), u.host == "127.0.0.1", u.scheme == "http" else { throw StoreError("The sign-in could not be started.") }
            let s = GoogleSignIn(a, redirect: back, hint: d.email, for: .calendar); signingInDays = s; return ["page": s.page.absoluteString]
        case "calendar.google.finish": guard let s = signingInDays, let u = q.text("back").flatMap(URL.init(string:)) else { throw StoreError(GoogleSignIn.closedText) }; signingInDays = nil; try await signed(s.finish(u))
        case "calendar.google.pass": guard let p = q.text("pass"), !p.isEmpty else { throw StoreError(GoogleSignIn.closedText) }; try await signed(GoogleLogin(app: a, pass: p, ends: Date(timeIntervalSince1970: q.number("ends") ?? 0)))
        case "calendar.google.show": if let id = q.text("id") { var c = d.chosen; if q.flag("on") ?? true { c.insert(id) } else { c.remove(id) }; d.choose(c) }
        case "calendar.google.leave": try d.leave()
        default: break
        }
        return answer(["offered": true, "on": d.isOn, "email": d.email, "words": d.words, "again": d.trouble == .signedOut || d.trouble == .school, "calendars": d.sources.map { ["id": $0.id, "title": $0.title, "color": ink($0.colorHex), "on": d.chosen.contains($0.id)] }])
    }
}
