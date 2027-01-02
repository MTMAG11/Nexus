import XCTest
@testable import NexusCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// With the stand-in for Google on this computer (Cloud/test/google.mjs): started by Cloud/test/drive.mjs, which also has a browser on the other side.
@CoreActor final class GoogleDriveTests: XCTestCase {
    private final class Stay: NSObject, URLSessionTaskDelegate { func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) } }
    private func signIn(_ app: GoogleApp, as who: String? = nil, for use: GoogleApp.Use = .drive) async throws -> GoogleLogin {
        let g = GoogleSignIn(app, hint: who, for: use), (_, r) = try await URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil).data(from: g.page); return try await g.finish(XCTUnwrap(URL(string: XCTUnwrap((r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location")))))
    }
    private func app() throws -> GoogleApp { guard let at = ProcessInfo.processInfo.environment["NEXUS_GOOGLE"] else { throw XCTSkip("no stand-in here") }; return try XCTUnwrap(GoogleApp.onThisComputer(at)) }
    func testOnlyThisComputerIsTakenForATest() async { XCTAssertNil(GoogleApp.onThisComputer("https://evil.example")); XCTAssertNil(GoogleApp.onThisComputer("http://evil.example")); XCTAssertNotNil(GoogleApp.onThisComputer("http://127.0.0.1:8899")) }
    func testAnAnswerThatIsNotOursOrARefusal() async throws {
        let g = GoogleSignIn(GoogleApp(client: "1-a.apps.googleusercontent.com")); XCTAssertTrue(g.page.absoluteString.contains("code_challenge_method=S256")); XCTAssertEqual(g.redirect, "com.googleusercontent.apps.1-a:/oauth2redirect"); let state = URLComponents(url: g.page, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
        for (q, say) in [("code=x&state=other", "did not belong"), ("error=access_denied&state=" + state, "didn’t finish"), ("error=admin_policy_enforced&state=" + state, "Your school")] { do { _ = try await g.finish(URL(string: g.redirect + "?" + q)!); XCTFail(q) } catch { XCTAssertTrue((error as? StoreError)?.message.contains(say) == true, q) } }
    }
    func testTheFolderInGoogleDrive() async throws {
        DriveTransport.second = 0.001; defer { DriveTransport.second = 1 }; let app = try app(), l = try await signIn(app), t = DriveTransport(app, GoogleKeeper(l)); let who = await t.email(); XCTAssertEqual(who, "swift@example.org")
        try await t.write("x-a", Data("1".utf8)); try await t.write("x-a", Data("2".utf8)); let big = Data(repeating: 7, count: 5_200_000); try await t.write("x-big", big); let u = DriveTransport(app, GoogleKeeper(l)); let n = try await u.names().filter { $0.hasPrefix("x-") }.sorted(), a = try await u.read("x-a"), b = try await u.read("x-big"); XCTAssertEqual(n, ["x-a", "x-big"]); XCTAssertEqual(a, Data("2".utf8)); XCTAssertEqual(b, big)
        let g = await u.glance(except: "x-a"); try await t.write("x-a", Data("3".utf8)); let g2 = await u.glance(except: "x-a"), g3 = await u.glance(except: ""); XCTAssertEqual(g, g2); XCTAssertNotEqual(g, g3); let now = try await u.read("x-a"); XCTAssertEqual(now, Data("3".utf8)); for x in n { try await u.remove(x) }; let left = try await t.names(); XCTAssertFalse(left.contains { $0.hasPrefix("x-") })
        // A pass that ran out is renewed once; a lasting key that Google took back is said.
        nonisolated(unsafe) var kept = 0; var old = l; old.access = "gone"; let k = DriveTransport(app, GoogleKeeper(old) { _ in kept += 1 }); _ = try await k.names(); XCTAssertEqual(kept, 1); old.refresh = "taken back"; do { _ = try await DriveTransport(app, GoogleKeeper(old)).names(); XCTFail() } catch { XCTAssertEqual(error as? DriveTrouble, .signedOut) }
    }
    /// The screen of a new device may ask twice at once, or be left and opened again: the other one sees a single question, and it can be answered while the screen is closed.
    func testAskingAgainIsTheSameQuestion() async throws {
        DriveTransport.second = 0.01; defer { DriveTransport.second = 1 }; let app = try app(), a = DriveDevices(nil) { _ in }, b = DriveDevices(nil) { _ in }
        _ = try await a.signedIn(signIn(app)); _ = try await a.make(name: "Mac", kind: "mac"); let there = try await b.signedIn(signIn(app)); XCTAssertTrue(there)
        async let one: Void = b.join(name: "iPhone", kind: "iphone"), two: Void = b.join(name: "iPhone", kind: "iphone"); _ = try await (one, two)
        func prompt(_ d: DriveDevices) async throws -> DriveDevices.Prompt { for _ in 0..<60 { _ = await d.tend(); _ = try? await b.joining(); if let p = d.prompt { return p } }; throw StoreError("nobody asked") }
        let asks = try await DriveTransport(app, GoogleKeeper(signIn(app))).names().filter { $0.hasSuffix("-ask") }; XCTAssertEqual(asks.count, DriveDevices.doors, "asked once, at a few doors")
        let p = try await prompt(a), said = try await b.joining(); XCTAssertEqual(p.name, "iPhone"); guard case .compare(let d, "Mac") = said else { return XCTFail("\(said)") }; XCTAssertEqual(d, p.digits); try await b.join(name: "iPhone", kind: "iphone"); let again = try await b.joining(); XCTAssertEqual(said, again)
        // It has work of its own, so it is asked too: nothing happens before both have said yes, and it goes on while its screen is closed.
        var shares = false; let letting = Task { await a.letIn() }; try await Task.sleep(for: .milliseconds(200)); XCTAssertFalse(b.isIn); b.agreeHere(d) { shares = b.isIn }; let ok = await letting.value; XCTAssertTrue(ok); XCTAssertNil(a.prompt, "let in, so it is asked about no more"); _ = await a.tend(); XCTAssertNil(a.prompt)
        for _ in 0..<200 where !b.isIn { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(b.isIn); for _ in 0..<100 where !shares { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(shares, "being let in goes on to sharing"); let names = try await a.members().map(\.name).sorted(); XCTAssertEqual(names, ["Mac", "iPhone"])
        // Who came in is said once and stays on the list to look at, until it is removed.
        XCTAssertEqual(a.arrivals(), "iPhone can now sync with your devices."); XCTAssertNil(a.arrivals()); XCTAssertEqual(a.joined.count, 1); let came = a.joined[0].id; await b.leave(); _ = try await a.members(); XCTAssertTrue(a.joined.isEmpty, "it left, so nothing is said about it"); try await a.remove(came); XCTAssertEqual(a.joined.count, 0); XCTAssertTrue(a.others.isEmpty)
        // Nothing is on this one yet, so one press is enough, and any of the student's devices can give it: both show a number of their own.
        let c = DriveDevices(nil) { _ in }; _ = try await c.signedIn(signIn(app)); try await c.join(name: "Laptop", kind: "windows", isEmpty: true); for _ in 0..<60 where a.prompt == nil { _ = await a.tend(); try await Task.sleep(for: .milliseconds(20)) }; let first = await a.letIn(); XCTAssertTrue(first)
        for _ in 0..<200 where !c.isIn { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(c.isIn); _ = try await a.members(); _ = try await c.members()
        let e = DriveDevices(nil) { _ in }; _ = try await e.signedIn(signIn(app)); try await e.join(name: "Tablet", kind: "android", isEmpty: true); for _ in 0..<60 where a.prompt == nil || c.prompt == nil { _ = await a.tend(); _ = await c.tend(); try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotNil(a.prompt); XCTAssertNotNil(c.prompt); XCTAssertNotEqual(a.prompt?.digits, c.prompt?.digits); XCTAssertEqual(Set(e.numbers.map(\.digits)), Set([a.prompt?.digits, c.prompt?.digits].compactMap { $0 })); XCTAssertFalse(e.isIn, "its own sign-in to Google is not enough")
        let second = await c.letIn(); XCTAssertTrue(second); for _ in 0..<200 where !e.isIn { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(e.isIn); for _ in 0..<60 where a.prompt != nil { _ = await a.tend() }; XCTAssertNil(a.prompt, "answered on another one")
        // No is no at all of its doors, and gone from the screen before Google has answered.
        let f = DriveDevices(nil) { _ in }; _ = try await f.signedIn(signIn(app)); try await f.join(name: "Other", kind: "mac", isEmpty: true); for _ in 0..<60 where a.prompt == nil { _ = await a.tend(); try await Task.sleep(for: .milliseconds(20)) }; XCTAssertNotNil(a.prompt)
        let no = Task { await a.keepOut() }; await Task.yield(); XCTAssertNil(a.prompt); await no.value; _ = await a.tend(); _ = await a.tend(); XCTAssertNil(a.prompt); for _ in 0..<100 { let s = try await f.joining(); if s == .refused || s == .over { break }; try await Task.sleep(for: .milliseconds(20)) }; XCTAssertFalse(f.isIn); try await a.erase()
    }
    /// A student who leaves their school takes their devices to their own Google account. The other one is asked to sign in there, and nothing is lost in between.
    func testMovingToAnotherGoogleAccount() async throws {
        DriveTransport.second = 0.01; defer { DriveTransport.second = 1 }; let app = try app(), a = DriveDevices(nil) { _ in }, b = DriveDevices(nil) { _ in }, school = SyncAccount(host: "demo.schoology.com", userId: "77")
        _ = try await a.signedIn(signIn(app, as: "old@example.org")); let code = try await a.make(name: "Mac", kind: "mac"); XCTAssertEqual(a.unseenCode, code); _ = try await b.signedIn(signIn(app, as: "old@example.org")); try await b.recover(code, name: "iPhone", kind: "iphone"); let p = try await a.ready(for: school, name: "S"); try await p.place.write("x", Data("1".utf8)); _ = try await b.ready(for: school, name: "S")
        a.codeSeen(); XCTAssertNil(a.unseenCode); _ = try await a.signedIn(signIn(app, as: "new@example.org")); XCTAssertEqual(a.canMoveTo, "new@example.org"); XCTAssertEqual(a.email, "old@example.org", "nothing changes before the student says so"); let all = try await a.move(); XCTAssertTrue(all); XCTAssertEqual(a.email, "new@example.org")
        do { _ = try await b.members(); XCTFail() } catch { XCTAssertEqual(error as? DriveDevices.Trouble, .moved) }; XCTAssertEqual(b.hint, "new@example.org"); XCTAssertTrue(b.words?.contains("new@example.org") == true); XCTAssertFalse(b.trouble!.isOver)
        _ = try await b.signedIn(signIn(app, as: "new@example.org")); XCTAssertNil(b.canMoveTo); let q = try await b.ready(for: school, name: "S"), d = try await q.place.read("x"); XCTAssertEqual(d, Data("1".utf8)); let m = try await a.members(); XCTAssertEqual(m.count, 2)
        let c = DriveDevices(nil) { _ in }; _ = try await c.signedIn(signIn(app, as: "third@example.org")); _ = try await c.make(name: "Other", kind: "mac"); do { _ = try await a.signedIn(signIn(app, as: "third@example.org")); XCTFail() } catch { XCTAssertTrue((error as? StoreError)?.message.contains("already has other") == true) }; XCTAssertEqual(a.email, "new@example.org"); try await c.erase(); try await a.erase()
    }
    /// Google Calendar: what was chosen, only what is new, a copy for when there is no connection, and nothing but reading.
    func testGoogleCalendar() async throws {
        let app = try app(), who = "days@example.org", dir = FileManager.default.temporaryDirectory.appendingPathComponent("days-\(UUID().uuidString)"), file = dir.appendingPathComponent("calendar.json"); defer { try? FileManager.default.removeItem(at: dir) }
        func say(_ what: String, _ args: [Any]) async throws { var r = URLRequest(url: URL(string: app.drive + "/~do")!); r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: ["what": what, "args": args]); _ = try await URLSession.shared.data(for: r) }
        let now = Date(), iso = ISO8601DateFormatter(); func at(_ h: Double) -> [String: String] { ["dateTime": iso.string(from: now.addingTimeInterval(h * 3600))] }; let today = LocalDate(now, zone: .current)
        func event(_ id: String, _ t: String, _ a: [String: String], _ z: [String: String], _ more: [String: Any] = [:]) -> [String: Any] { ["id": id, "summary": t, "start": a, "end": z].merging(more) { $1 } }
        try await say("calendar", ["team", ["summary": "Team", "selected": true, "backgroundColor": "#0b8043"], who]); try await say("calendar", ["quiet", ["summary": "Other"], who])
        try await say("event", ["", event("e1", "Dentist", at(2), at(3)), who]); try await say("event", ["team", event("e2", "Practice", at(4), at(5), ["location": "Gym"]), who]); try await say("event", ["quiet", event("e3", "Not chosen", at(4), at(5)), who])
        try await say("event", ["", event("e4", "Camp", ["date": today.description], ["date": today.adding(days: 2).description]), who]); try await say("event", ["", event("e5", "Said no", at(1), at(2), ["attendees": [["self": true, "responseStatus": "declined"]]]), who])
        var text: String?; let c = GoogleCalendars(nil, file: file) { text = $0 }, from = now.addingTimeInterval(-86_400), to = now.addingTimeInterval(3 * 86_400); func titles(_ c: GoogleCalendars) -> [String] { c.events(from: from, to: to).map(\.title) }
        do { _ = try await c.signedIn(signIn(app, as: who)); XCTFail("the folder's permission is not the calendar's") } catch {}; XCTAssertFalse(c.isOn); XCTAssertNil(text)
        try await c.signedIn(signIn(app, as: who, for: .calendar)); XCTAssertEqual(c.email, who); XCTAssertEqual(titles(c), ["Camp", "Dentist", "Practice"]); XCTAssertEqual(c.chosen, [who, "team"]); XCTAssertEqual(c.sources.count, 3)
        let camp = try XCTUnwrap(c.events(from: from, to: to).first?.onClock(TimeZone(identifier: "Asia/Tokyo")!, device: .current)); XCTAssertTrue(camp.allDay); XCTAssertEqual(LocalDate(camp.start, zone: TimeZone(identifier: "Asia/Tokyo")!), today); XCTAssertEqual(LocalDate(camp.end.addingTimeInterval(-1), zone: TimeZone(identifier: "Asia/Tokyo")!), today.adding(days: 1))
        // Changed, moved away, new: only that is asked for, and a second look finds nothing to draw.
        try await say("event", ["", event("e1", "Dentist", at(6), at(7)), who]); try await say("event", ["team", ["id": "e2", "status": "cancelled"], who]); try await say("event", ["team", event("e6", "Match", at(8), at(9)), who]); await c.refresh(force: true)
        XCTAssertEqual(titles(c), ["Camp", "Dentist", "Match"]); let v = c.version; await c.refresh(force: true); XCTAssertEqual(c.version, v); try await say("forget", []); await c.refresh(force: true); XCTAssertEqual(titles(c), ["Camp", "Dentist", "Match"]); XCTAssertNil(c.trouble)
        // One calendar that Google has trouble with does not hold up the others.
        try await say("calendar", ["team", ["broken": true], who]); try await say("event", ["", event("e7", "New", at(10), at(11)), who]); await c.refresh(force: true); XCTAssertEqual(titles(c), ["Camp", "Dentist", "Match", "New"]); XCTAssertEqual(c.trouble, .busy)
        try await say("calendar", ["team", ["broken": false], who]); await c.refresh(force: true); XCTAssertNil(c.trouble); XCTAssertNil(c.words)
        c.choose(["quiet"]); await c.refresh(force: true); XCTAssertEqual(titles(c), ["Not chosen"]); await c.refresh(); XCTAssertEqual(titles(c), ["Not chosen"])
        // Started again without a connection: what was there last. Then the calendar is taken away at Google.
        let d = GoogleCalendars(text, file: file) { text = $0 }; XCTAssertEqual(titles(d), ["Not chosen"]); XCTAssertEqual(d.chosen, ["quiet"]); try await say("uncalendar", ["quiet", who]); await d.refresh(force: true); XCTAssertEqual(titles(d), []); XCTAssertEqual(d.sources.count, 2)
        try d.leave(); XCTAssertNil(text); XCTAssertFalse(FileManager.default.fileExists(atPath: file.path)); XCTAssertFalse(d.isOn)
    }
    /// Schoolwork into Google Calendar: a calendar of its own, the student's own events out of reach, the same one from another device, and out again.
    func testSchoolworkInGoogleCalendar() async throws {
        let app = try app(), who = "export-\(UUID().uuidString.prefix(6).lowercased())@example.org", now = Date(); var cal = Calendar(identifier: .gregorian); cal.timeZone = .gmt; let clock = cal
        func ask(_ what: String, _ args: [Any]) async throws { var r = URLRequest(url: URL(string: app.drive + "/~do")!); r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: ["what": what, "args": args]); _ = try await URLSession.shared.data(for: r) }
        let iso = ISO8601DateFormatter(); try await ask("event", ["", ["id": "own", "summary": "Dentist", "start": ["dateTime": iso.string(from: now.addingTimeInterval(7200))], "end": ["dateTime": iso.string(from: now.addingTimeInterval(9000))]], who])
        func work(_ t: String, _ d: Double) -> Assignment { var a = Assignment(title: t); a.schoologyID = t; a.dueDate = now.addingTimeInterval(d * 86_400); a.hasTime = true; return a }
        var d = AppData(); d.assignments = [work("Cells", 2), work("Poster", 3), work("Map", 4)]; d.tasks = [TaskItem(title: "Atlas", dueDate: DueDate.dateOnly(LocalDate(now, zone: .gmt).adding(days: 1)))]
        var text: String?, other: String?; let a = GoogleExport(nil, file: nil, here: { (d, Date(), clock) }) { text = $0 }, b = GoogleExport(nil, file: nil, here: { (d, Date(), clock) }) { other = $0 }
        // Seen as the student sees it, with the sign-in that only reads.
        let see = GoogleCalendars(nil, file: FileManager.default.temporaryDirectory.appendingPathComponent("see-\(UUID())")) { _ in }, g = DriveTransport(app, GoogleKeeper(try await signIn(app, as: who, for: .export)))
        func there() async throws -> [String: [String: Any]] {
            let (_, l) = try await g.look("/calendar/v3/users/me/calendarList", [:]); var out: [String: [String: Any]] = [:]
            for c in (try JSONSerialization.jsonObject(with: l) as! [String: Any])["items"] as! [[String: Any]] where (c["summary"] as? String) == "Nexus" { let (_, e) = try await g.look("/calendar/v3/calendars/\(DriveTransport.escaped(c["id"] as! String))/events", ["timeMin": iso.string(from: now.addingTimeInterval(-9e6)), "timeMax": iso.string(from: now.addingTimeInterval(9e6))]); for i in (try JSONSerialization.jsonObject(with: e) as! [String: Any])["items"] as! [[String: Any]] { out[i["summary"] as! String] = i } }; return out
        }
        do { try await a.signedIn(signIn(app, as: who, for: .calendar), zone: "UTC"); XCTFail("reading is not writing") } catch {}; XCTAssertFalse(a.isOn); XCTAssertNil(text)
        try await a.signedIn(signIn(app, as: who, for: .export), zone: "UTC"); XCTAssertEqual(a.email, who); XCTAssertNotNil(text); var e = try await there(); XCTAssertEqual(e.keys.sorted(), ["Atlas", "Cells", "Map", "Poster"]); XCTAssertNotNil((e["Atlas"]?["start"] as? [String: Any])?["date"]); XCTAssertNil(a.exporter.words)
        let (c, _) = try await g.tell("DELETE", "/calendar/v3/calendars/\(DriveTransport.escaped(who))/events/own", nil); XCTAssertEqual(c, 404, "the student's own calendar is out of reach")
        // A deadline moves, one is taken out by hand, and the other device steps in.
        d.assignments[0].dueDate = now.addingTimeInterval(6 * 86_400); let n = a.exporter.calendarID!, poster = e["Poster"]!["id"] as! String; _ = try await g.tell("DELETE", "/calendar/v3/calendars/\(DriveTransport.escaped(n))/events/\(poster)", nil); await a.exporter.run()
        e = try await there(); XCTAssertEqual(e.keys.sorted(), ["Atlas", "Cells", "Map"]); XCTAssertEqual(((e["Cells"]?["start"] as? [String: Any])?["dateTime"] as? String).flatMap(iso.date)?.timeIntervalSince1970.rounded(), now.addingTimeInterval(6 * 86_400).timeIntervalSince1970.rounded(.down)); XCTAssertEqual(a.exporter.takenOut, 1)
        try await b.signedIn(signIn(app, as: who, for: .export), zone: "UTC"); XCTAssertEqual(b.exporter.calendarID, n, "one calendar for all devices"); await b.exporter.takeOver(); await a.exporter.run(); XCTAssertEqual(a.exporter.standing, .other); e = try await there(); XCTAssertEqual(e.keys.sorted(), ["Atlas", "Cells", "Map", "Poster"])
        // Reading Google's calendars shows none of it a second time.
        try await see.signedIn(signIn(app, as: who, for: .calendar)); see.choose(Set(see.sources.map(\.id))); await see.refresh(force: true); XCTAssertEqual(see.events(from: now.addingTimeInterval(-86_400), to: now.addingTimeInterval(9 * 86_400)).map(\.title), ["Dentist"]); try see.leave()
        try await a.leave(takeOut: true); e = try await there(); XCTAssertEqual(e.count, 4); try await b.leave(takeOut: true); e = try await there(); XCTAssertEqual(e.count, 0); XCTAssertNil(other); XCTAssertNil(text)
    }
    /// The same event in two calendars, in Nexus itself and as a deadline is shown once; two that only look alike are two.
    func testAnEventIsShownOnce() async {
        let t = Date(timeIntervalSince1970: 1_798_000_000); func e(_ id: String, _ title: String, _ h: Double = 0, uid: String? = nil, cal: String = "a") -> ExternalEvent { var x = ExternalEvent(id: id, title: title, start: t.addingTimeInterval(h * 3600), end: t.addingTimeInterval(h * 3600 + 3600), allDay: false, calendarID: cal); x.uid = uid; return x }
        let apple = [e("1", "Practice", uid: "u1"), e("2", "Dentist")], google = [e("google:1", "Practice (moved room)", uid: "u1", cal: "b"), e("google:2", "dentist", cal: "b"), e("google:3", "Dentist", 2, cal: "b"), e("google:4", "Practice", 168, uid: "u1", cal: "b")]
        XCTAssertEqual(ExternalEvent.once(apple, google).map(\.id), ["1", "2", "google:3", "google:4"])
        var d = AppData(); d.events = [EventItem(title: "Dentist", start: t, end: t.addingTimeInterval(3600))]; var cal = Calendar(identifier: .gregorian); cal.timeZone = .gmt
        XCTAssertEqual(Agenda.items(d, external: ExternalEvent.once(apple, google), from: t.addingTimeInterval(-60), to: t.addingTimeInterval(7200), calendar: cal).map(\.title).sorted(), ["Dentist", "Practice"])
    }
    /// A browser made the ring. This device asks to be let in, and the script lets it in there; then work goes both ways.
    func testWithABrowserInGoogleDrive() async throws {
        let app = try app(), l = try await signIn(app), t = DriveTransport(app, GoogleKeeper(l)), say = URL(fileURLWithPath: try XCTUnwrap(ProcessInfo.processInfo.environment["NEXUS_CROSS"])); var g = RingGuest(name: "Mac", kind: "mac"), ring: DeviceRing?
        for _ in 0..<400 { let s = try await g.step(t); if case .compare(let d, _) = s.step { try Data(d.utf8).write(to: say); g.agree() }; if let r = s.ring { ring = r; break }; XCTAssertNotEqual(s.step, .refused); try await Task.sleep(for: .milliseconds(100)) }
        let first = try await XCTUnwrap(ring).look(t); XCTAssertEqual(first.standing, .fine); let schools = try await first.ring.schools(t); XCTAssertEqual(schools.count, 1); let a = schools[0].account, home = FileManager.default.temporaryDirectory.appendingPathComponent("ring-\(UUID())"); try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); defer { AppPaths.home = nil; try? FileManager.default.removeItem(at: home) }; AppPaths.home = home
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite")); try s.mutate { $0.preferences.schoolTimeZone = "America/Los_Angeles"; $0.syncLink = SyncLink(account: a, now: Date()) }
        let p = first.ring.space(for: a, in: t), x = DeviceExchange(account: a, key: p.key, name: "Mac"); _ = try await x.run(s, via: p.place, home: home); XCTAssertEqual(s.data.tasks.map(\.title), ["From the browser"])
        try s.mutate { d in d.tasks[0].completedAt = Date(); d.tasks.append(TaskItem(title: "From the Mac", dueDate: DueDate.dateOnly(LocalDate(year: 2027, month: 2, day: 3)))) }; _ = try await x.run(s, via: p.place, home: home)
    }
}
