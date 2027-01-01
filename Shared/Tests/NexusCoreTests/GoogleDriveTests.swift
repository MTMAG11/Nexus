import XCTest
@testable import NexusCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// With the stand-in for Google on this computer (Cloud/test/google.mjs): started by Cloud/test/drive.mjs, which also has a browser on the other side.
@CoreActor final class GoogleDriveTests: XCTestCase {
    private final class Stay: NSObject, URLSessionTaskDelegate { func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) } }
    private func signIn(_ app: GoogleApp) async throws -> GoogleLogin {
        let g = GoogleSignIn(app), (_, r) = try await URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil).data(from: g.page); return try await g.finish(XCTUnwrap(URL(string: XCTUnwrap((r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location")))))
    }
    private func app() throws -> GoogleApp { try XCTUnwrap(GoogleApp.onThisComputer(XCTUnwrap(ProcessInfo.processInfo.environment["NEXUS_GOOGLE"]))) }
    func testOnlyThisComputerIsTakenForATest() { XCTAssertNil(GoogleApp.onThisComputer("https://evil.example")); XCTAssertNil(GoogleApp.onThisComputer("http://evil.example")); XCTAssertNotNil(GoogleApp.onThisComputer("http://127.0.0.1:8899")) }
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
        try await a.lookForCallers(); XCTAssertEqual(a.callers.count, 1); try await a.answer(a.callers[0].id); var said: RingMeeting.Step = .waiting
        for _ in 0..<50 { said = try await b.joining(); if case .compare = said { break } }; try await b.join(name: "iPhone", kind: "iphone"); let again = try await b.joining(); XCTAssertEqual(said, again)
        let asks = try await DriveTransport(app, GoogleKeeper(signIn(app))).names().filter { $0.hasSuffix("-ask") }; XCTAssertEqual(asks.count, 1)
        var shares = false; b.agreeHere { shares = b.isIn }; _ = try await a.answering(); a.agreeHere(); for _ in 0..<5 where a.isAnswering { _ = try await a.answering() }      // nobody asks b any more: its screen is closed
        XCTAssertTrue(a.callers.isEmpty, "let in, so it is asked about no more"); try await a.lookForCallers(); XCTAssertTrue(a.callers.isEmpty)
        for _ in 0..<200 where !b.isIn { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(b.isIn); for _ in 0..<100 where !shares { try await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(shares, "being let in goes on to sharing"); let names = try await a.members().map(\.name).sorted(); XCTAssertEqual(names, ["Mac", "iPhone"])
        // Who came in is said once and stays on the list to look at, until it is removed.
        XCTAssertEqual(a.arrivals(), "iPhone can now sync with your devices."); XCTAssertNil(a.arrivals()); XCTAssertEqual(a.joined.count, 1); let came = a.joined[0].id; await b.leave(); _ = try await a.members(); XCTAssertTrue(a.joined.isEmpty, "it left, so nothing is said about it"); try await a.remove(came); XCTAssertEqual(a.joined.count, 0); XCTAssertTrue(a.others.isEmpty)
        // One that is refused is gone from the screen before Google has answered.
        let c = DriveDevices(nil) { _ in }; _ = try await c.signedIn(signIn(app)); try await c.join(name: "Other", kind: "mac"); try await a.lookForCallers(); let id = try XCTUnwrap(a.callers.first?.id)
        let no = Task { await a.refuse(id) }; await Task.yield(); XCTAssertTrue(a.callers.isEmpty); await no.value; try await a.lookForCallers(); XCTAssertTrue(a.callers.isEmpty); try await a.erase()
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
