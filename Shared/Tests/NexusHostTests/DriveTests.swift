import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import NexusCore
@testable import NexusHost

/// Windows and Android through the student's Google Drive, against a stand-in for Google that Cloud/test/drive.mjs runs.
@CoreActor final class DriveTests: HostCase {
    func testWithoutGoogleNothingIsOffered() async throws {
        let e = try engine(Machine()); try await ask(e, "account.local")
        guard ProcessInfo.processInfo.environment["NEXUS_GOOGLE"] == nil else { throw XCTSkip("There is a stand-in.") }
        let v = try await ask(e, "drive"); XCTAssertEqual(v["offered"] as? Bool, false); try await ask(e, "drive.begin", ["redirect": "http://127.0.0.1:1/"], fails: true)
    }
    func testWhatWasDeletedComesBack() async throws {
        let e = try engine(Machine()); try await ask(e, "account.local"); try await ask(e, "capture", ["text": "Bring the atlas"])
        let t = try XCTUnwrap(e.data.tasks.first { $0.title == "Bring the atlas" }); try e.change { d in if let i = d.tasks.firstIndex(where: { $0.id == t.id }) { d.tasks[i].deletedAt = self.now } }
        let l = try await ask(e, "deleted"), items = l["items"] as? [[String: Any]] ?? []; XCTAssertEqual(items.first?["title"] as? String, "Bring the atlas")
        try await ask(e, "deleted.restore", ["id": items.first?["id"] as? String ?? ""]); XCTAssertNil(e.data.tasks.first { $0.id == t.id }?.deletedAt)
    }
    func google(_ e: Engine, _ what: String = "drive") async throws -> [String: Any] {
        let b = try await ask(e, what + ".begin", ["redirect": "http://127.0.0.1:9/"]), page = try XCTUnwrap(URL(string: b["page"] as? String ?? ""))
        final class Stay: NSObject, URLSessionTaskDelegate { func urlSession(_: URLSession, task: URLSessionTask, willPerformHTTPRedirection: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) } }
        let (_, r) = try await URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil).data(from: page), back = try XCTUnwrap((r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"))
        return try await ask(e, what + ".finish", ["back": back])
    }
    /// Google Calendar through the engine: its own sign-in, on the days of the calendar, chosen one by one, and forgotten.
    func testGoogleCalendarHere() async throws {
        guard let there = ProcessInfo.processInfo.environment["NEXUS_GOOGLE"] else { throw XCTSkip("Needs the stand-in for Google.") }
        func say(_ what: String, _ args: [Any]) async throws { var r = URLRequest(url: URL(string: there + "/~do")!); r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: ["what": what, "args": args]); _ = try await URLSession.shared.data(for: r) }
        let m = Machine(), e = try engine(m); try await ask(e, "account.local"); let day = LocalDate(Date(), zone: e.zone), a = day.instant(minute: 600, in: e.zone), iso = ISO8601DateFormatter()
        let who = "host@example.org"; try await say("calendar", ["team", ["summary": "Team", "selected": true, "backgroundColor": "#0b8043"], who])
        try await say("event", ["team", ["id": "h1", "summary": "Practice", "htmlLink": "https://calendar.google.com/x", "start": ["dateTime": iso.string(from: a)], "end": ["dateTime": iso.string(from: a.addingTimeInterval(3600))]], who])
        try await say("event", ["", ["id": "h2", "summary": "Camp", "start": ["date": day.description], "end": ["date": day.adding(days: 1).description]], who])
        func shown() async throws -> [[String: Any]] { let r = try await ask(e, "days", ["from": day.description, "days": 2]); return (r["days"] as? [[String: Any]] ?? []).map { ($0["items"] as? [[String: Any]] ?? []) }.first ?? [] }
        let before = try await ask(e, "calendar.google"); XCTAssertEqual(before["on"] as? Bool, false); let v = try await google(e, "calendar.google"); XCTAssertEqual((v["calendars"] as? [[String: Any]])?.count, 2)
        var l = try await shown(); XCTAssertEqual(l.map { $0["title"] as? String }, ["Camp", "Practice"]); XCTAssertEqual(l.last?["link"] as? String, "https://calendar.google.com/x")
        try await ask(e, "calendar.google.show", ["id": "team", "on": false]); l = try await shown(); XCTAssertEqual(l.map { $0["title"] as? String }, ["Camp"])
        try await ask(e, "calendar.google.leave"); l = try await shown(); XCTAssertTrue(l.isEmpty); XCTAssertNil(e.secret(.days))
        // The other way, by a sign-in of its own.
        try await ask(e, "capture", ["text": "Bring the atlas tomorrow"]); var x = try await ask(e, "calendar.export"); XCTAssertEqual(x["on"] as? Bool, false); x = try await google(e, "calendar.export"); XCTAssertEqual(x["on"] as? Bool, true); XCTAssertNil(x["words"] as? String); XCTAssertNotNil(e.secret(.export)); XCTAssertEqual((x["kinds"] as? [[String: Any]])?.count, 6)
        XCTAssertEqual(e.googleExport?.exporter.kept?.book.written.count, 1); x = try await ask(e, "calendar.export.kind", ["id": "tasks", "on": false]); await e.googleExport?.exporter.run(); XCTAssertEqual(e.googleExport?.exporter.kept?.book.written.count, 0)
        x = try await ask(e, "calendar.export.leave", ["out": true]); XCTAssertEqual(x["on"] as? Bool, false); XCTAssertNil(e.secret(.export))
    }
    /// Two computers of one student and two Schoology accounts: the browser's answer, the digits, the work, a lost device, and the school that was left.
    func testTwoComputersThroughGoogleDrive() async throws {
        guard ProcessInfo.processInfo.environment["NEXUS_GOOGLE"] != nil else { throw XCTSkip("Needs the stand-in for Google.") }
        func link(_ e: Engine, _ user: String) throws { let who = SyncAccount(host: "school.schoology.com", userId: user); try e.store!.mutate { SharedSync.link(who, in: &$0, replica: e.store!.replica, now: Date()) }; try e.edit(e.book.currentID) { $0.school = who }; e.reload() }
        let ma = Machine(), mb = Machine(), a = try engine(ma), b = try engine(mb, device: "Tablet")
        for e in [a, b] { try await ask(e, "account.local") }; try link(a, "4242")
        let first = try await google(a); XCTAssertEqual(first["in"] as? Bool, true); let code = try XCTUnwrap(first["code"] as? String)
        XCTAssertFalse(try String(contentsOf: ma.root.appendingPathComponent("accounts.json"), encoding: .utf8).contains(code))
        try await ask(a, "capture", ["text": "Bring the atlas"]); try await ask(a, "sharing.now")

        // The second knows no school yet. It is let in by the digits alone.
        let second = try await google(b); XCTAssertEqual(second["there"] as? Bool, true); XCTAssertEqual(second["in"] as? Bool, false)
        var shown: [String: Any]?, theirs = ""
        for _ in 0..<60 where shown == nil { shown = try await ask(a, "drive.tend")["ask"] as? [String: Any]; let y = try await ask(b, "drive.step"); theirs = (y["numbers"] as? [[String: Any]])?.first?["digits"] as? String ?? theirs; XCTAssertNotEqual(y["in"] as? Bool, true) }
        let p = try XCTUnwrap(shown); XCTAssertEqual(p["name"] as? String, "Tablet"); let digits = try XCTUnwrap(p["digits"] as? String); XCTAssertEqual(theirs, digits); try await ask(a, "drive.yes", ["digits": "000 000x"], fails: true)
        // One yes, and what is kept is opened without another press: an empty Nexus would look as if nothing had happened.
        try await ask(a, "drive.yes", ["digits": digits]); for _ in 0..<60 where !b.data.tasks.contains(where: { $0.title == "Bring the atlas" }) { _ = try? await ask(b, "drive.step"); try await Task.sleep(for: .milliseconds(50)) }; XCTAssertTrue(b.data.tasks.contains { $0.title == "Bring the atlas" })
        let v = try await ask(b, "drive", ["full": true]); XCTAssertEqual((v["members"] as? [Any])?.count, 2); XCTAssertEqual(v["school"] as? String, "school")

        // A second account on the same computer shares with the same devices, and taking the first away leaves that alone.
        let old = try XCTUnwrap(b.book.currentID); try await b.add(HostAccount(kind: .local, name: "Next school")); let next = try XCTUnwrap(b.book.currentID)
        try b.keep(old.uuidString, .drive, next); try link(b, "77"); try b.edit(next) { $0.folder = "drive:" }; try await ask(b, "sharing.now"); try await b.remove(old); try await ask(b, "sharing.now")
        let after = try await ask(a, "drive", ["full": true]); XCTAssertEqual((after["members"] as? [Any])?.count, 2); XCTAssertEqual((after["schools"] as? [Any])?.count, 1)

        // Lost: taken off on the other one. It keeps what it has and gets nothing more.
        try await ask(b, "capture", ["text": "Keep me"]); let lost = try XCTUnwrap((after["members"] as? [[String: Any]])?.first { $0["me"] as? Bool == false }?["id"] as? String)
        try await ask(a, "drive.remove", ["id": lost]); try await ask(b, "sharing.now", fails: true); XCTAssertTrue(b.data.tasks.contains { $0.title == "Keep me" }); XCTAssertNil(b.book.current?.folder); XCTAssertFalse(mb.secrets.contains { $0.contains("ring") || $0.contains("drive") })
        try await ask(a, "sharing.now")
    }
}
