import XCTest
import Foundation
@testable import NexusCore
@testable import NexusHost

/// Two programs that share a folder, as a Windows computer and an Android phone would: one opens it by its path, the other through its own system.
@CoreActor final class SharingTests: HostCase {
    let school = SyncAccount(host: "school.schoology.com", userId: "1001")
    private func ref(_ e: Engine, _ title: String) -> String? { (e.work + e.filed).first { $0.title == title }?.id.word }
    private func isDone(_ e: Engine, _ title: String) -> Bool? { (e.work + e.filed).first { $0.title == title }?.isDone }

    /// A computer that already has an account and work, and a phone that joined it with a setup code.
    private func pair() async throws -> (Engine, Engine, Machine, Machine) {
        let a = Machine(), b = Machine(), folder = a.root.appendingPathComponent("Shared folder ü", isDirectory: true); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); b.shared = folder
        let pc = try engine(a, device: "Laptop"), phone = try engine(b, device: "Phone")
        try await ask(pc, "account.local", ["name": "My school"])
        try pc.store!.mutate { d in SharedSync.link(self.school, in: &d, replica: pc.store!.replica, now: self.now) }; try pc.edit(pc.book.currentID) { $0.school = self.school }; pc.reload()
        try await ask(pc, "capture", ["text": "Read chapter 4 tomorrow"]); try await ask(pc, "event.save", ["title": "Choir", "start": "2026-11-18T16:00", "end": "2026-11-18T17:00"])
        try await ask(pc, "sharing.begin", ["folder": folder.path, "name": "Nexus"]); try await ask(pc, "sharing.now")
        let code = try await ask(pc, "sharing.code")["code"] as! String
        try await ask(phone, "sharing.join", ["code": code]); XCTAssertEqual(phone.data.syncLink?.account, school)
        try await ask(phone, "sharing.begin", ["folder": "host:tree", "name": "Nexus"])
        // The phone asks, the laptop answers, the phone reads the answer. Each may need a second look.
        var joined: String?; for _ in 0..<6 where joined == nil { try await ask(phone, "sharing.round"); try await ask(pc, "sharing.round"); joined = try await ask(phone, "sharing.round")["joined"] as? String }
        XCTAssertEqual(joined, "Laptop"); return (pc, phone, a, b)
    }
    private func both(_ x: Engine, _ y: Engine) async throws { try await ask(x, "sharing.now"); try await ask(y, "sharing.now"); try await ask(x, "sharing.now") }

    func testAPhoneJoinsAndBothSeeTheSame() async throws {
        let (pc, phone, a, _) = try await pair(); XCTAssertEqual(isDone(phone, "Read chapter 4"), false); XCTAssertTrue(phone.data.events.contains { $0.title == "Choir" })
        try await ask(phone, "done", ["ref": ref(phone, "Read chapter 4")!]); try await both(phone, pc); XCTAssertEqual(isDone(pc, "Read chapter 4"), true)
        // What lies in the folder can be read by nobody without the key.
        let f = a.root.appendingPathComponent("Shared folder ü"); for n in try FileManager.default.contentsOfDirectory(atPath: f.path) { let d = try Data(contentsOf: f.appendingPathComponent(n)); for w in ["chapter", "Choir", "school.schoology", "1001"] { XCTAssertNil(d.range(of: Data(w.utf8)), "\(w) in \(n)") } }
        // The key and nothing else is with the secrets.
        XCTAssertFalse(a.secrets.isEmpty); XCTAssertTrue(a.secrets.allSatisfy { $0.hasPrefix("nexus.pairing-") })
    }
    func testChangesMadeWithoutAConnectionMeetLater() async throws {
        let (pc, phone, _, b) = try await pair(), folder = b.shared; b.shared = nil
        try await ask(phone, "capture", ["text": "Call the library"]); let r = try await ask(phone, "sharing.now", fails: true); XCTAssertEqual(r["error"] as? String, "The folder is away."); XCTAssertNotNil(ref(phone, "Call the library"), "kept here")
        try await ask(pc, "capture", ["text": "Return the book"]); try await ask(pc, "sharing.now")
        b.shared = folder; try await both(phone, pc)
        for e in [pc, phone] { XCTAssertNotNil(ref(e, "Call the library")); XCTAssertNotNil(ref(e, "Return the book")) }; XCTAssertNil(phone.sharingProblem)
    }
    func testTheLaterOfTwoChangesWinsOnBoth() async throws {
        let (pc, phone, _, _) = try await pair(), r = ref(pc, "Read chapter 4")!, id = String(r.dropFirst(2))
        try await ask(pc, "task.save", ["id": id, "title": "Read chapter 5"]); try await Task.sleep(for: .milliseconds(20)); try await ask(phone, "task.save", ["id": id, "title": "Read chapter 6"])
        try await both(pc, phone); for e in [pc, phone] { XCTAssertNotNil(ref(e, "Read chapter 6")); XCTAssertNil(ref(e, "Read chapter 5")) }
    }
    func testWhatIsDeletedStaysDeleted() async throws {
        let (pc, phone, _, _) = try await pair(); try await ask(pc, "delete", ["ref": ref(pc, "Read chapter 4")!]); try await both(pc, phone); XCTAssertNil(ref(phone, "Read chapter 4"))
        try await both(phone, pc); XCTAssertNil(ref(pc, "Read chapter 4"))
    }
    func testAnotherAccountInTheSameFolderIsLeftAlone() async throws {
        let (pc, _, a, _) = try await pair(), c = Machine(), other = try engine(c, device: "Sister"), folder = a.root.appendingPathComponent("Shared folder ü").path
        try await ask(other, "account.local"); try other.store!.mutate { d in SharedSync.link(SyncAccount(host: "school.schoology.com", userId: "2002"), in: &d, replica: other.store!.replica, now: self.now) }; other.reload()
        try await ask(other, "capture", ["text": "Secret plan"]); try await ask(other, "sharing.begin", ["folder": folder]); try await ask(other, "sharing.now"); try await ask(pc, "sharing.now")
        XCTAssertNil(ref(pc, "Secret plan")); XCTAssertNil(ref(other, "Read chapter 4"))
    }
    func testAUsedCodeAndTheSampleStudentAreRefused() async throws {
        let (pc, _, _, b) = try await pair(), s = try await sample(Machine()); try await ask(s, "sharing.begin", ["folder": "/tmp"], fails: true)
        let code = try await ask(pc, "sharing.code")["code"] as! String, again = try engine(b, device: "Phone"); try await ask(again, "sharing.join", ["code": code]); try await ask(again, "sharing.join", ["code": code], fails: true)
        try await ask(again, "sharing.join", ["code": "not a code"], fails: true)
    }

    /// With NEXUS_DAV set to a folder of a WebDAV server (Tests/webdav.py), the same through a server.
    func testThroughAServer() async throws {
        guard let at = ProcessInfo.processInfo.environment["NEXUS_DAV"] else { throw XCTSkip("NEXUS_DAV names no server") }
        let t = try WebDAVTransport(folder: at + "/Nexus-\(UUID().uuidString.prefix(6))", user: "ada", password: "p:w ü"); var n = try await t.names(); XCTAssertEqual(n, [])
        try await t.write("a b.nexus", Data("one".utf8)); try await t.write("a b.nexus", Data("two".utf8)); n = try await t.names(); XCTAssertEqual(n, ["a b.nexus"]); let d = try await t.read("a b.nexus"); XCTAssertEqual(d, Data("two".utf8))
        let g = await t.glance(except: "x"); try await t.write("a b.nexus", Data("three".utf8)); let h = await t.glance(except: "x"); XCTAssertNotEqual(g, h); let mine = await t.glance(except: "a b.nexus"); XCTAssertEqual(mine, "")
        try await t.remove("a b.nexus"); try await t.remove("a b.nexus"); n = try await t.names(); XCTAssertEqual(n, [])
        do { let d = try await WebDAVTransport(folder: at + "/away", user: "ada", password: "p:w ü").read("x"); XCTFail("followed: \(String(decoding: d, as: UTF8.self))") } catch { XCTAssertEqual((error as? StoreError)?.message, "The server refused (302).") }
        let own = try SyncServer(address: " \(at)/Nexus-x ", user: "ada", password: "p:w ü"); try await own.check(); XCTAssertEqual(SyncServer(kept: own.kept), own); XCTAssertEqual(own.name, "127.0.0.1"); let left = try await own.transport().names(); XCTAssertTrue(left.isEmpty, "the trial leaves nothing: \(left)")
        do { try await SyncServer(address: at, user: "ada", password: "wrong").check(); XCTFail("let in") } catch { XCTAssertEqual((error as? StoreError)?.message, "The server did not accept the name or password.") }
        do { _ = try await WebDAVTransport(folder: at, user: "ada", password: "wrong").names(); XCTFail("let in") } catch { XCTAssertEqual((error as? StoreError)?.message, "The server did not accept the name or password.") }
        let e = try engine(Machine()); try await ask(e, "account.local"); try e.store!.mutate { d in SharedSync.link(self.school, in: &d, replica: e.store!.replica, now: self.now) }; e.reload()
        try await ask(e, "sharing.begin", ["folder": at + "/Exchange", "user": "ada", "password": "p:w ü"]); try await ask(e, "sharing.now")
        XCTAssertFalse(String(decoding: try Data(contentsOf: e.root.appendingPathComponent("accounts.json")), as: UTF8.self).contains("p:w"))
    }
    /// With NEXUS_MEET, this is the computer that another machine, running another build on another system, meets through a server (scripts/meet.sh).
    func testAnotherMachineOnAnotherSystem() async throws {
        let env = ProcessInfo.processInfo.environment; guard let at = env["NEXUS_MEET"], let note = env["NEXUS_MEET_CODE"] else { throw XCTSkip("NEXUS_MEET names no server") }
        let e = try engine(Machine(), at: Date(), device: "Computer"); try await ask(e, "account.local", ["name": "My school"]); try e.store!.mutate { d in SharedSync.link(self.school, in: &d, replica: e.store!.replica, now: self.now) }; try e.edit(e.book.currentID) { $0.school = self.school }; e.reload()
        for t in ["Read chapter 4", "To be deleted", "Name to be changed"] { try await ask(e, "capture", ["text": t]) }; try await ask(e, "task.save", ["id": String(ref(e, "Read chapter 4")!.dropFirst(2)), "notes": "Größe, 日本語, 👩‍🔬"])
        try await ask(e, "sharing.begin", ["folder": at, "user": "ada", "password": "p:w ü"]); try await ask(e, "sharing.now"); let code = try await ask(e, "sharing.code")["code"] as! String; try Data(code.utf8).write(to: URL(fileURLWithPath: note))
        func until(_ what: String, _ true_: () -> Bool) async throws { for _ in 0..<120 where !true_() { _ = try? await ask(e, "sharing.round"); try await ask(e, "sharing.now"); try await Task.sleep(for: .milliseconds(400)) }; XCTAssertTrue(true_(), what) }
        try await until("the phone's own task") { self.ref(e, "Written on the phone") != nil }
        XCTAssertEqual(isDone(e, "Read chapter 4"), true); XCTAssertNil(ref(e, "To be deleted")); XCTAssertNotNil(ref(e, "Changed on the phone")); XCTAssertEqual(e.data.tasks.first { $0.title == "Read chapter 4" }?.notes, "Größe, 日本語, 👩‍🔬")
        // Both change the same task; the later change is this one.
        try await ask(e, "task.save", ["id": String(ref(e, "Written on the phone")!.dropFirst(2)), "title": "Answered by the computer"]); try await ask(e, "sharing.now")
        try await until("the phone saw it") { self.ref(e, "Seen on the phone") != nil }
    }
    func testOnlySafeAddresses() async {
        for a in ["http://files.example.org/x", "ftp://a/b", "https://me:pw@a.org/x", "x"] { XCTAssertThrowsError(try WebDAVTransport(folder: a, user: "", password: ""), a) }
        for a in ["https://files.example.org/x", "http://192.168.1.4/x", "http://localhost:80/x", "http://nas.local/x"] { XCTAssertNoThrow(try WebDAVTransport(folder: a, user: "", password: ""), a) }
        XCTAssertFalse(WebDAVTransport.isNear("10.evil.example.org")); XCTAssertFalse(WebDAVTransport.isNear("172.32.0.1"))
    }
    func testAServersAnswerIsReadWhateverItsNamespace() async {
        let x = #"<d:multistatus xmlns:d="DAV:"><d:response><d:href>/x/</d:href></d:response><d:response><d:href>/x/a%20b.nexus</d:href><d:getetag>"1"</d:getetag></d:response></d:multistatus>"#
        XCTAssertEqual(WebDAVTransport.elements("href", in: x).compactMap(WebDAVTransport.name), ["a b.nexus"]); XCTAssertEqual(WebDAVTransport.elements("response", in: x).count, 2)
    }

    // The plain C interface, called as a program in C# or Kotlin calls it.
    func testThePlainInterface() async throws {
        // From a thread that may wait. On Apple's systems the engine works on the main one, so asking from there would wait for itself.
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in Thread.detachNewThread { done.resume(with: Result { try Self.plain() }) } }
    }
    nonisolated private static func plain() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-c-\(UUID().uuidString)").path; defer { try? FileManager.default.removeItem(atPath: root) }
        func call(_ o: [String: Any]) throws -> [String: Any] {
            let d = try JSONSerialization.data(withJSONObject: o); var n: Int32 = 0
            let p = d.withUnsafeBytes { nexusCall($0.bindMemory(to: UInt8.self).baseAddress, Int32(d.count), &n) }; defer { nexusFree(p) }
            return try JSONSerialization.jsonObject(with: Data(bytes: p!, count: Int(n))) as! [String: Any]
        }
        nexusBegin({ _, op, _, _, _, sink in if op.map({ String(cString: $0) }) == "secret.get" { return 1 }; nexusGive(sink, nil, 0); return 0 }, nil)
        XCTAssertEqual(try call(["do": "start", "root": root, "device": "Test", "zone": "Europe/Berlin", "locale": "en_US"])["ok"] as? Bool, true)
        XCTAssertEqual(try call(["do": "account.sample"])["ok"] as? Bool, true); XCTAssertNotNil(try call(["do": "today"])["line"])
        DispatchQueue.concurrentPerform(iterations: 40) { i in XCTAssertEqual(try? call(["do": i % 2 == 0 ? "tasks" : "capture", "text": "Task \(i)"])["ok"] as? Bool, true) }
    }
}
