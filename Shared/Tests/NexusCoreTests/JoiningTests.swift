import XCTest
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
@testable import NexusCore

/// Two devices, and somebody else, meeting over one folder with a setup code.
@CoreActor final class JoiningTests: XCTestCase {
    private typealias Folder = DeviceExchangeTests.Memory
    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), key = PairingKey(), start = Date(timeIntervalSince1970: 1_800_000_000)
    private let mac = Device(replica: "desk-1", name: "Mac"), phone = Device(replica: "phone-1", name: "iPhone"), thief = Device(replica: "phone-9", name: "iPhone")
    private func code(_ at: Date? = nil) -> SetupCode { SetupCode(account: me, school: "Demo", folder: "Nexus", now: at ?? start) }
    /// What the new device has is what it read, not what the other one holds.
    private func read(_ c: SetupCode, by d: Device) throws -> JoinRequest { JoinRequest(try SetupCode(text: c.text, now: start), me: d, now: start) }

    func testAScannedCodeBringsTheKeyAndLeavesNothing() async throws {
        let t = Folder(), c = code(); var offers = [JoinOffer(c, now: start)]; let r = try read(c, by: phone)
        var none = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(none, [])
        let first = try await Joining.look(r, via: t); XCTAssertEqual(first, .waiting); XCTAssertEqual(t.files.count, 1, "asked by looking")
        let new = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start.addingTimeInterval(700)); XCTAssertEqual(new, [phone], "a little after it stopped being shown"); XCTAssertEqual(offers[0].joined, phone)
        for f in t.files.values { for secret in [key.bytes, c.secret, Data("iPhone".utf8), Data("4242".utf8)] { XCTAssertNil(f.range(of: secret)) } }
        let got = try await Joining.look(r, via: t); XCTAssertEqual(got, .key(key, from: mac)); XCTAssertTrue(t.files.isEmpty)
        none = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start.addingTimeInterval(701)); XCTAssertEqual(none, [])
        XCTAssertNil(Data(base64Encoded: Data(c.text.utf8), options: .ignoreUnknownCharacters)?.range(of: key.bytes)); XCTAssertFalse(c.text.contains(key.text.prefix(9)))
    }
    /// The review's question: a copy of the code after its time. The clock of whoever holds the copy does not matter.
    func testAnOldCopyIsNeverAnswered() async throws {
        let t = Folder(), c = code(); var offers = [JoinOffer(c, now: start)]; try await Joining.ask(try read(c, by: thief), via: t)
        let late = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start.addingTimeInterval(JoinOffer.answers + 1)); XCTAssertEqual(late, []); XCTAssertTrue(offers.isEmpty, "the secret is gone"); XCTAssertEqual(t.files.count, 1)
        var restarted: [JoinOffer] = []; let none = try await Joining.answer(&restarted, with: key, as: mac, via: t, now: start); XCTAssertEqual(none, [], "nor after Nexus was closed")
    }
    /// A copy used in time: only one of the two gets the key, and the other learns of it.
    func testACodeWorksForOneDeviceOnly() async throws {
        let t = Folder(), c = code(); var offers = [JoinOffer(c, now: start)]; let mine = try read(c, by: phone), theirs = try read(c, by: thief)
        try await Joining.ask(theirs, via: t); _ = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(offers[0].joined, thief)
        let seen = try await Joining.look(mine, via: t); XCTAssertEqual(seen, .taken)
        try await Joining.ask(mine, via: t); let again = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(again, []); let still = try await Joining.look(mine, via: t); XCTAssertEqual(still, .taken)
        // Everything that was ever in the folder, and the code itself, without the asker's own private key: no key.
        var copy = mine; copy.secret = Curve25519.KeyAgreement.PrivateKey().rawRepresentation; let nothing = try await Joining.look(copy, via: t); XCTAssertEqual(nothing, .taken)
    }
    /// The answer cannot be written the first time. Somebody else who asks meanwhile is still not the one.
    func testABrokenAnswerIsTriedAgainForTheSameDevice() async throws {
        let t = Folder(), c = code(); var offers = [JoinOffer(c, now: start)]; let mine = try read(c, by: phone); try await Joining.ask(mine, via: t)
        t.during = { if $0.hasPrefix("write a-") { throw Folder.Offline() } }
        do { _ = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTFail() } catch {}; XCTAssertNil(offers[0].joined)
        t.during = nil; try await Joining.ask(try read(c, by: thief), via: t); let no = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(no, [])
        try await Joining.ask(mine, via: t); let yes = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(yes, [phone])
    }
    /// Cut short, changed, sealed for another code or another account, or simply rubbish: no answer, and nothing breaks.
    func testRubbishIsNotAnswered() async throws {
        let t = Folder(), c = code(); var offers = [JoinOffer(c, now: start)]; let r = try read(c, by: phone); try await Joining.ask(r, via: t); let name = Joining.askName(c), whole = t.files[name]!
        var other = c; other.account = SyncAccount(host: "demo.schoology.com", userId: "5353"); try await Joining.ask(JoinRequest(other, me: thief), via: t); let foreign = t.files[name]!
        var forged = c; forged.secret = Data(repeating: 1, count: 32); try await Joining.ask(JoinRequest(forged, me: thief), via: t); let guessed = t.files[name]!
        for bad in [Data(), Data("junk".utf8), whole.prefix(whole.count / 2), whole.dropLast(), foreign, guessed, whole + Data(repeating: 0, count: 5_000), { var x = whole; x[20] ^= 1; return x }()] { t.files[name] = Data(bad); let n = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(n, []) }
        try await Joining.ask(JoinRequest(c, me: mac), via: t); let own = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(own, [], "not its own")
        t.files[name] = whole; let n = try await Joining.answer(&offers, with: key, as: mac, via: t, now: start); XCTAssertEqual(n, [phone])
        t.files[Joining.answerName(c)] = Data("NX".utf8); let early = try await Joining.look(r, via: t); XCTAssertEqual(early, .waiting, "still arriving")
    }
    func testAQuestionSurvivesAClosedApp() async throws {
        let r = try read(code(), by: phone), back = try XCTUnwrap(JoinRequest(text: r.text)); XCTAssertEqual(back, r); XCTAssertNil(JoinRequest(text: "x"))
        XCTAssertFalse(r.isOver(start.addingTimeInterval(2_000))); XCTAssertTrue(r.isOver(start.addingTimeInterval(2_500))); XCTAssertEqual(Device(replica: "a", name: "  My\u{0}\n" + String(repeating: "x", count: 90)).name.count, 58)
    }

    // MARK: Shutting devices out

    private func device(_ n: String) throws -> (Store, URL) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("join-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        let s = try Store(url: home.appendingPathComponent("nexus.sqlite")); try s.mutate { $0.syncLink = SyncLink(account: self.me, now: Date()); $0.tasks = [TaskItem(title: n)] }; return (s, home)
    }
    /// A lost phone still has the old key and the folder. From then on it learns nothing, and nothing it writes is read.
    func testAShutOutDeviceLearnsNothingMore() async throws {
        let t = Folder(), old = DeviceExchange(account: me, key: key, name: "Mac"), (desk, dh) = try device("desk"), (lost, lh) = try device("lost"), theirs = DeviceExchange(account: me, key: key, name: "Old iPhone")
        XCTAssertTrue(GradeShare.write(GradeSnapshot(v: 1, at: 5, courses: ["7101": CourseGrade(period: "", letter: "B", pct: 85, at: 5, src: "schoology", series: [], changes: [])], account: me), to: lh.appendingPathComponent("Grades"))); try DeviceExchange.shareGrades(true, home: lh)
        try await _ = theirs.run(lost, via: t, home: lh); let seen = try await old.run(desk, via: t, home: dh); XCTAssertEqual(seen.seen.map(\.name), ["Old iPhone"]); XCTAssertEqual(seen.seen.map(\.replica), [lost.replica]); XCTAssertNotNil(DeviceExchange.grades(home: dh, account: me))
        let fresh = DeviceExchange(account: me, key: PairingKey(), name: "Mac"); try await DeviceExchange.shutOut(from: desk, via: t, home: dh); XCTAssertTrue(t.files.isEmpty); XCTAssertNil(DeviceExchange.grades(home: dh, account: me), "it could never take them back")
        XCTAssertTrue(desk.data.tasks.contains { $0.title == "lost" }, "what it had shared stays")
        try desk.mutate { $0.tasks.append(TaskItem(title: "secret")) }; _ = try await fresh.run(desk, via: t, home: dh)
        let after = try await theirs.run(lost, via: t, home: lh); XCTAssertEqual(after.devices, 0); XCTAssertEqual(after.foreign, 1); XCTAssertFalse(lost.data.tasks.contains { $0.title == "secret" })
        let back = try await fresh.run(desk, via: t, home: dh); XCTAssertEqual(back.devices, 0); XCTAssertEqual(back.foreign, 1); XCTAssertNil(DeviceExchange.grades(home: dh, account: me))
        // It is found again: one new code, and it is back with everything, its grades too.
        _ = try await fresh.run(lost, via: t, home: lh); let again = try await fresh.run(desk, via: t, home: dh); XCTAssertEqual(again.devices, 1); XCTAssertNotNil(DeviceExchange.grades(home: dh, account: me)); _ = try await fresh.run(lost, via: t, home: lh); XCTAssertTrue(lost.data.tasks.contains { $0.title == "secret" })
    }

    /// A Mac that was never connected to Chrome joins with a code from the phone, unless what it holds is another school's.
    func testAMacWithoutAnAccountTakesTheCodes() async throws {
        let (s, _) = try device("Mine"); try s.mutate { $0.syncLink = nil; var a = Assignment(title: "Essay"); var i = SchoologyInfo(); i.host = "Demo.schoology.com"; a.school = i; $0.assignments = [a] }
        try s.mutate { try SharedSync.adopt(self.me, in: &$0, replica: s.replica, now: Date()) }; XCTAssertEqual(s.data.syncLink?.account, me); XCTAssertTrue(s.data.sharedValues.contains { TaskSync.isTask($0.key) }, "what was here is offered to the others")
        let linked = s.data.syncLink; try s.mutate { try SharedSync.adopt(self.me, in: &$0, replica: s.replica, now: Date()) }; XCTAssertEqual(s.data.syncLink, linked)
        XCTAssertThrowsError(try s.mutate { try SharedSync.adopt(SyncAccount(host: "demo.schoology.com", userId: "9"), in: &$0, replica: s.replica, now: Date()) }); XCTAssertEqual(s.data.syncLink, linked)
        try s.mutate { $0.syncLink = nil }; XCTAssertThrowsError(try s.mutate { try SharedSync.adopt(SyncAccount(host: "other.schoology.com", userId: "4242"), in: &$0, replica: s.replica, now: Date()) }); XCTAssertNil(s.data.syncLink)
    }
}
