import XCTest
@testable import NexusCore

/// The account's codes and keys, held to what the extension works out from the same ones, and the whole way through a running service when there is one
/// (`NEXUS_SERVICE=http://localhost:8787`, from `node dev.mjs` in Cloud/).
final class NexusAccountTests: XCTestCase {
    private struct V: Decodable { struct L: Decodable { var account, link, secret, key, base: String }; var code, find, proof, wrapKey, master, wrapped, scope, space, syncKey, picture, pictureName, sealed, plain, linkText, linkWrapped, vault: String; var link: L }
    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242")
    private func vectors() throws -> V { try JSONDecoder().decode(V.self, from: Data(contentsOf: URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/account-vectors.json").standardizedFileURL)) }
    private typealias A = NexusAccount
    func testTheKeysAreTheExtensions() throws {
        let v = try vectors(), code = try XCTUnwrap(PairingKey(text: v.code)), k = A.recovery(code), master = try XCTUnwrap(A.unb64(v.master)), s = A.space(master, me)
        XCTAssertEqual([code.text, k.find, k.proof, A.b64(k.wrap), s.id, A.b64(s.key.bytes), me.scope], [v.code, v.find, v.proof, v.wrapKey, v.space, v.syncKey, v.scope])
        XCTAssertEqual(A.unwrap(k.wrap, v.wrapped, "wrap"), master); XCTAssertNil(A.unwrap(k.wrap, v.wrapped, "link")); XCTAssertNil(A.unwrap(master, v.wrapped, "wrap"))
        let x = DeviceExchange(account: me, key: s.key); XCTAssertEqual(x.pictureName(v.picture), v.pictureName)
        guard case .ok(let d) = x.open(try XCTUnwrap(A.unb64(v.sealed)), "device") else { return XCTFail("not opened") }; XCTAssertEqual(String(decoding: d, as: UTF8.self), v.plain)
    }
    func testLinksAndTheVault() throws {
        let v = try vectors(), l = try XCTUnwrap(A.Link(v.linkText)), master = try XCTUnwrap(A.unb64(v.master)); XCTAssertEqual([l.account, l.link, l.secret, A.b64(l.key), l.base, l.text], [v.link.account, v.link.link, v.link.secret, v.link.key, v.link.base, v.linkText]); XCTAssertEqual(A.unwrap(l.key, v.linkWrapped, "link"), master)
        XCTAssertNotNil(A.Link("Copy this:\n" + v.linkText.prefix(60) + "\n " + v.linkText.dropFirst(60))); for bad in ["", "NEXUS-LINK:1", String(v.linkText.dropLast(30)), v.linkText.replacingOccurrences(of: ":1:", with: ":2:")] { XCTAssertNil(A.Link(bad), bad) }
        XCTAssertTrue(String(decoding: try XCTUnwrap(A.unwrap(master, v.vault, "vault")), as: UTF8.self).contains("4242"))
    }
    /// Also `NEXUS_SERVICE=…`: what a device that was only let in may not do by itself, its own key that changes, and new keys after one was lost.
    @MainActor func testWhatALostDeviceCannotDo() async throws {
        guard let s = NexusService(ProcessInfo.processInfo.environment["NEXUS_SERVICE"]) else { throw XCTSkip("no service here") }
        let (a, code) = try await A.make(at: s, name: "Mac", kind: "mac"), lost = try await A.join(try await a.linkCode().text, at: s.base, name: "iPhone", kind: "phone"); try await a.schools(adding: me)
        for what in [{ _ = try await lost.linkCode() }, { _ = try await lost.newRecoveryCode() }, { try await lost.remove(a.device) }, { try await lost.erase() }] as [() async throws -> Void] { do { try await what(); XCTFail("allowed") } catch { XCTAssertTrue(A.needsCode(error), "\(error)") } }
        do { try await lost.prove(PairingKey().text); XCTFail("any code") } catch { XCTAssertFalse(A.needsCode(error)) }
        XCTAssertFalse(a.isDue()); XCTAssertTrue(a.isDue(now: Date().addingTimeInterval(8 * 86400)))
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(a.kept.utf8)) as? [String: Any]); old["turned"] = nil; let due = try XCTUnwrap(A(kept: String(decoding: JSONSerialization.data(withJSONObject: old), as: UTF8.self))); XCTAssertTrue(due.isDue())
        let t = try await due.tended(); XCTAssertNotEqual(t.token, a.token); XCTAssertFalse(t.isDue()); _ = try await a.members(); _ = try await t.members()
        // The answer got lost: what was kept before asking finds out by itself which keys count.
        let was = try t.place(for: me); try await was.server.transport().write("mac.nexus-sync", Data("sealed".utf8)); var before: A?; do { _ = try await t.newKeys(PairingKey().text) { before = $0 }; XCTFail("any code") } catch {}
        let undone = try await XCTUnwrap(before).tended(); XCTAssertEqual(undone.master, t.master)
        let n = try await undone.newKeys(code) { before = $0 }, found = try await XCTUnwrap(before).tended(); XCTAssertEqual(found.master, n.master); XCTAssertNotEqual(n.master, t.master); XCTAssertFalse(found.isDue())
        do { _ = try await lost.members(); XCTFail("still in") } catch let e as NexusService.Refused { XCTAssertEqual(e.code, "signed-out") }; let now = try n.place(for: me); XCTAssertNotEqual(now.key, was.key); let left = try await now.server.transport().names(); XCTAssertEqual(left, [])
        let again = try await A.recover(code, at: s, name: "iPad", kind: "ipad"); XCTAssertEqual(again.master, n.master); try await again.erase()
    }
    func testACodeForAnotherServiceIsRefused() async { let v = try? vectors(); do { _ = try await A.join(v?.linkText ?? "", at: "https://another.example", name: "x", kind: "mac"); XCTFail("taken") } catch { XCTAssertTrue("\((error as? StoreError)?.message ?? "")".contains("another service")) } }
    func testWhatLooksLikeASecretIsTakenOut() throws {
        struct C: Decodable { var `in`: String, out: String }; struct F: Decodable { var cases: [C] }
        let d = try Data(contentsOf: URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/scrub-vectors.json").standardizedFileURL); let all = try (try? JSONDecoder().decode(F.self, from: d))?.cases ?? JSONDecoder().decode([C].self, from: d); XCTAssertGreaterThan(all.count, 25)
        for c in all { XCTAssertEqual(Scrub.clean(c.in), c.out); XCTAssertEqual(Scrub.clean(c.out), c.out) }
    }
    func testOnlySafeAddresses() { for (t, ok) in [("https://a.example/~k/", true), ("http://localhost:8787", true), ("http://a.example", false), ("https://a.example/?x=1", false), ("https://me@a.example", false), ("file:///x", false), ("", false)] { XCTAssertEqual(NexusService.usable(t) != nil, ok, t) } }
    func testToTheExchangeItIsAServer() throws {
        let a = A(base: "https://a.example/~k", id: String(repeating: "a", count: 32), device: "0123456789ab", token: "nx1.\(String(repeating: "a", count: 32)).0123456789ab.\(String(repeating: "s", count: 43))", master: Data(repeating: 7, count: 32)), p = try a.place(for: me)
        XCTAssertTrue(p.server.isNexus); XCTAssertEqual(p.server.name, "Nexus account"); XCTAssertEqual(try p.server.transport().pace, 60); XCTAssertEqual(A(kept: a.kept), a); XCTAssertNotEqual(try a.place(for: SyncAccount(host: me.host, userId: "4243")).server, p.server)
        XCTAssertEqual(try SyncServer(address: "https://cloud.example/dav/files/", user: "me", password: "x").transport().pace, 0)
    }
    @MainActor func testThroughTheService() async throws {
        guard let s = NexusService(ProcessInfo.processInfo.environment["NEXUS_SERVICE"]) else { throw XCTSkip("no service here") }
        let (a, code) = try await A.make(at: s, name: "Mac", kind: "mac"); let found = try await a.schools(adding: me); XCTAssertEqual(found, [me])
        let link = try await a.linkCode().text, b = try await A.join(link, at: s.base, name: "iPhone", kind: "phone"); do { _ = try await A.join(link, at: s.base, name: "Other", kind: "phone"); XCTFail("twice") } catch {}
        let t = try a.place(for: me), u = try b.place(for: me); XCTAssertEqual(t.key, u.key); try await t.server.check(); try await t.server.transport().write("mac.nexus-sync", Data("sealed".utf8)); let got = try await u.server.transport().read("mac.nexus-sync"); XCTAssertEqual(got, Data("sealed".utf8)); let g = try await u.server.transport().glance(except: "x"); XCTAssertNotNil(g)
        let two = try await a.members(); XCTAssertEqual(two.devices.map(\.name).sorted(), ["Mac", "iPhone"]); let c = try await A.recover(code, at: s, name: "iPad", kind: "tablet"); let there = try await c.schools(); XCTAssertEqual(there, [me])
        try await a.remove(b.device); do { _ = try await u.server.transport().names(); XCTFail("still in") } catch {}
        let fresh = try await a.newRecoveryCode(); do { _ = try await A.recover(code, at: s, name: "X", kind: "mac"); XCTFail("old code") } catch {}; _ = try await A.recover(fresh, at: s, name: "Y", kind: "mac"); try await a.erase(); do { _ = try await c.members(); XCTFail("erased") } catch let e as NexusService.Refused { XCTAssertEqual(e.code, "signed-out") }
    }
}

/// Tasks between the extension and NexusCore: the same small values on both sides.
final class ExtensionTaskTests: XCTestCase {
    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), now = Date(timeIntervalSince1970: 1_800_000_000)
    private func linked() -> AppData { var d = AppData(); d.syncLink = SyncLink(account: me, now: now); return d }
    private func wire(_ id: UUID, _ f: [String: JSONValue], at: Double = 0) -> [WireValue] { f.map { WireValue(key: TaskSync.key(id), field: $0.key, value: $0.value, at: Stamp(ms: Int64(now.timeIntervalSince1970 * 1000 + at), by: "ext-0000abcd")) } }
    func testATaskFromTheExtensionAndBack() throws {
        var d = linked(); let id = UUID()
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: me, replica: "ext-0000abcd", link: false, values: wire(id, ["title": .string("Buy paper"), "due": .string("2027-01-20"), "deleted": .bool(false)])), in: &d, replica: "desk-1234abcd", now: now))
        let t = try XCTUnwrap(d.tasks.first); XCTAssertEqual([t.title, t.id.uuidString.lowercased()], ["Buy paper", id.uuidString.lowercased()]); XCTAssertFalse(t.hasTime)
        let was = d; d.tasks[0].notes = "A4"; d.tasks[0].completedAt = now; SharedSync.capture(before: was, after: &d, replica: "desk-1234abcd", now: now.addingTimeInterval(1))
        XCTAssertEqual(Set(d.sharedValues.filter { $0.at.by == "desk-1234abcd" }.map(\.wire.field)), ["notes", "done", "from"])
    }
    func testARepeatingTaskTickedInTheExtensionGoesOn() throws {
        var d = linked(), t = TaskItem(title: "Water plants", dueDate: DueDate.dateOnly(LocalDate("2027-01-15")!)); t.recurrence = RecurrenceRule(frequency: .daily); let was = d; d.tasks = [t]; SharedSync.capture(before: was, after: &d, replica: "desk-1234abcd", now: now.addingTimeInterval(-9))
        let tick = SyncBatch(account: me, replica: "ext-0000abcd", link: false, values: wire(t.id, ["done": .number(now.timeIntervalSince1970 * 1000)])); for _ in 0..<2 { XCTAssertTrue(SharedSync.receive(tick, in: &d, replica: "desk-1234abcd", now: now)) }
        XCTAssertEqual(d.tasks.count, 2); let next = try XCTUnwrap(d.tasks.first { $0.id == TaskSync.nextID(t.id) }); XCTAssertNil(next.completedAt); XCTAssertNotNil(d.tasks.first { $0.id == t.id }?.completedAt); XCTAssertTrue(d.sharedValues.contains { $0.wire.key == TaskSync.key(next.id) && $0.wire.field == "title" })
        // Another device that hears of both makes nothing of its own; a next one that was deleted stays away.
        var e = linked(); XCTAssertTrue(SharedSync.receive(SyncBatch(account: me, replica: "desk-1234abcd", link: false, values: d.sharedValues.map(\.wire)), in: &e, replica: "ios-1234abcd", now: now)); XCTAssertEqual(Set(e.tasks.map(\.id)), Set(d.tasks.map(\.id)))
        let had = e; e.tasks.removeAll { $0.id == next.id }; SharedSync.capture(before: had, after: &e, replica: "ios-1234abcd", now: now.addingTimeInterval(5)); XCTAssertFalse(TaskSync.continueRepeats(&e, now: now)); XCTAssertEqual(e.tasks.count, 1)
    }
    /// Run by Cloud/test/apps.mjs, which has a browser on the other side.
    @CoreActor func testWithABrowserOnTheOtherSide() async throws {
        guard let f = ProcessInfo.processInfo.environment["NEXUS_CROSS"] else { throw XCTSkip("no browser here") }
        let a = try await NexusAccount.join(String(contentsOfFile: f, encoding: .utf8), name: "Mac", kind: "mac"), schools = try await a.schools(); XCTAssertEqual(schools, [me]); let p = try a.place(for: me)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("cross-\(UUID().uuidString)", isDirectory: true); try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: home) }
        let store = try Store(url: home.appendingPathComponent("NexusDesk.store")); try store.mutate { try SharedSync.adopt(self.me, in: &$0, replica: store.replica, now: Date()) }
        let r = try await DeviceExchange(account: me, key: p.key, name: "Mac").run(store, via: p.server.transport(), home: home); XCTAssertEqual([r.devices, r.foreign, r.damaged], [1, 0, 0]); XCTAssertEqual(store.data.tasks.map(\.title), ["From the browser"]); XCTAssertTrue(store.data.sharedValues.contains { $0.wire.key == "app:look" && $0.wire.field == "theme" && $0.wire.value == .string("red-fuji") })
        try store.mutate { d in d.tasks[0].completedAt = Date(); d.tasks.append(TaskItem(title: "From the Mac", dueDate: DueDate.dateOnly(LocalDate("2027-02-03")!))) }; _ = try await DeviceExchange(account: me, key: p.key, name: "Mac").run(store, via: p.server.transport(), home: home)
    }
}
