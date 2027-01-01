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

    /// The other way: schoolwork into a calendar Nexus makes in the student's Google account. Commands `calendar.export.*`; a pass comes from the host call `google.export`.
    var googleExport: GoogleExport? {
        guard offer != nil, let id = book.currentID, book.current?.kind != .sample else { return nil }; if let x = exportBook, x.id == id { return x.out }; exportBook?.out.exporter.close()
        let host = self.host; var pass: DriveDevices.Pass?
        if googleBySystem { pass = { [weak self] () async throws -> (pass: String, ends: Date) in try await Engine.pass(host, "google.export", await self?.exportBook?.out.email ?? "") } }
        let keeping: @CoreActor (String?) throws -> Void = { [weak self] (v: String?) in try self?.keep(v, .export, id) }
        let x = GoogleExport(secret(.export, id), file: folder(of: id).appendingPathComponent("export-google.json"), pass: pass, here: { [weak self] in (self?.data ?? AppData(), self?.now ?? Date(), self?.calendar ?? .current) }, keep: keeping)
        x.exporter.changed = { [weak self] in self?.revision += 1 }; exportBook = (id, x); return x
    }
    /// Days go by without anything being changed, so now and then it looks by itself.
    func refreshExport() { if let x = googleExport, x.isOn, !x.exporter.isBusy, now.timeIntervalSince(exportLooked) > 900 { exportLooked = now; Task { await x.exporter.run() } } }
    private func exportAnswer(_ what: String, _ q: Ask) async throws -> Answer {
        guard let a = offer, let x = googleExport else { return ["offered": false] }; let e = x.exporter, place = zone.identifier
        func set(_ body: (inout CalendarExportSettings) -> Void) { var s = e.settings; body(&s); e.set(s) }; let on = q.flag("on") ?? true
        switch what {
        case "calendar.export.begin":
            guard let back = q.text("redirect"), let u = URL(string: back), u.host == "127.0.0.1", u.scheme == "http" else { throw StoreError("The sign-in could not be started.") }
            let s = GoogleSignIn(a, redirect: back, hint: x.email, for: .export); signingInExport = s; return ["page": s.page.absoluteString]
        case "calendar.export.finish": guard let s = signingInExport, let u = q.text("back").flatMap(URL.init(string:)) else { throw StoreError(GoogleSignIn.closedText) }; signingInExport = nil; try await x.signedIn(s.finish(u), zone: place)
        case "calendar.export.pass": guard let p = q.text("pass"), !p.isEmpty else { throw StoreError(GoogleSignIn.closedText) }; try await x.signedIn(GoogleLogin(app: a, pass: p, ends: Date(timeIntervalSince1970: q.number("ends") ?? 0)), zone: place)
        case "calendar.export.kind": if let k = q.text("id").flatMap(CalendarExportSettings.Kind.init(rawValue:)) { set { if on { $0.kinds.insert(k) } else { $0.kinds.remove(k) } } }
        case "calendar.export.course": if let c = q.text("id").flatMap(UUID.init(uuidString:)) { set { if on { $0.without.remove(c) } else { $0.without.insert(c) } } }
        case "calendar.export.allDay": set { $0.allDay = on }
        case "calendar.export.take": await e.takeOver()
        case "calendar.export.leave": try await x.leave(takeOut: q.flag("out") ?? false)
        default: break
        }
        let s = e.settings
        return answer(["offered": true, "on": x.isOn, "email": x.email, "words": e.words, "again": e.trouble?.contains("sign in again") == true, "standing": e.standing.rawValue, "out": e.standing == .fine ? e.takenOut : 0, "allDay": s.allDay,
                       "kinds": CalendarExportSettings.Kind.allCases.map { ["id": $0.rawValue, "label": $0.label, "on": s.kinds.contains($0)] }, "courses": courses.map { ["id": $0.id.uuidString, "title": name($0), "on": !s.without.contains($0.id)] }])
    }

    /// Nil: not one of these.
    func calendarAnswer(_ what: String, _ q: Ask) async throws -> Answer? {
        if what == "calendar.export" || what.hasPrefix("calendar.export.") { return try await exportAnswer(what, q) }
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
