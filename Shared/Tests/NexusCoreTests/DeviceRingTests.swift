import XCTest
@testable import NexusCore

/// The student's devices in a place that only keeps files. What the extension does with the same rules: Cloud/test/ring.test.mjs.
@CoreActor final class DeviceRingTests: XCTestCase {
    private typealias Memory = DeviceExchangeTests.Memory
    private struct Stopped: Error {}
    private let school = SyncAccount(host: "demo.schoology.com", userId: "4242")
    private func look(_ r: DeviceRing, _ t: Memory) async throws -> DeviceRing { let l = try await r.look(t); XCTAssertEqual(l.standing, .fine); return l.ring }
    private func join(_ a: DeviceRing, _ t: Memory, _ name: String) async throws -> DeviceRing {
        var g = RingGuest(name: name, kind: "iphone"), h = RingHost(); _ = try await g.step(t); try await h.look(t, t.names()); XCTAssertEqual(h.callers.map(\.name), [name]); try await h.answer(h.callers[0].id, as: a, t)
        guard case .compare(let x, _) = try await g.step(t).step, case .compare(let y, let who) = try await h.step(as: a, t) else { XCTFail("no digits"); throw Stopped() }; XCTAssertEqual(x, y); XCTAssertEqual(who, name)
        h.agree(); _ = try await h.step(as: a, t); let early = try await g.step(t); XCTAssertNil(early.ring, "not before its own student said so"); g.agree(); let r = try await g.step(t).ring; return try XCTUnwrap(r)
    }
    func testTheExtensionsVectors() throws {
        struct V: Decodable { struct K: Decodable { var secret: String, `public`: String }; struct R: Decodable { var code: String, secret: String, lock: String }; struct B: Decodable { var to: Int, from: Int?, what: String, plain: String, box: String }
            struct M: Decodable { var n: String, ask: RingMeeting.Ask, offer: RingMeeting.Offer, open: RingMeeting.Open, talk: String, digits: String, once: String, give: String }; struct F: Decodable { var master: String, tag: String, file: DeviceRing.File }; var keys: [K], recovery: R, boxes: [B], meeting: M, ring: F }
        let v = try JSONDecoder().decode(V.self, from: Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Contracts/ring-vectors.json"))), b = { (t: String) in NexusAccount.unb64(t)! }
        for k in v.keys { XCTAssertEqual(RingBox.pub(b(k.secret)), k.public) }
        let c = try XCTUnwrap(PairingKey(text: v.recovery.code)); XCTAssertEqual(RingBox.recovery(c), b(v.recovery.secret)); XCTAssertEqual(RingBox.pub(b(v.recovery.secret)), v.recovery.lock)
        for x in v.boxes { let s = b(v.keys[x.to].secret), f = x.from.map { v.keys[$0].public }; XCTAssertEqual(RingBox.open(b(x.box), with: s, from: f, what: x.what), Data(x.plain.utf8)); XCTAssertNil(RingBox.open(b(x.box), with: s, from: f, what: x.what + "1")); XCTAssertNil(RingBox.open(b(x.box), with: s, from: f == nil ? v.keys[0].public : nil, what: x.what)) }
        let m = v.meeting; XCTAssertEqual(RingMeeting.promise(m.n, (m.ask.name, m.ask.kind), m.open), m.ask.promise); let talk = RingMeeting.talk(m.n, m.ask, m.offer, m.open); XCTAssertEqual(NexusAccount.hex(talk), m.talk); XCTAssertEqual(RingMeeting.digits(talk), m.digits)
        XCTAssertEqual(DeviceRing.tag(b(v.ring.master), "members"), v.ring.tag); XCTAssertTrue(DeviceRing.opens(v.ring.file, b(v.ring.master))); var f = v.ring.file; f.epoch += 1; XCTAssertFalse(DeviceRing.opens(f, b(v.ring.master)))
    }
    func testJoiningTellingApartAndRemoving() async throws {
        let t = Memory(); var (a, code) = try await DeviceRing.make(t, name: "Mac", kind: "mac"); let b = try await join(a, t, "iPhone"); let l = try await a.look(t); XCTAssertEqual(l.new.map(\.name), ["iPhone"]); a = l.ring; let c = try await join(a, t, "Old phone"); a = try await look(a, t); var b2 = try await look(b, t)
        try await a.adding(school, name: "Demo High", t); let s = c.space(for: school, in: t); let x = DeviceExchange(account: school, key: s.key); try await s.place.write("lost.nexus-sync", x.seal(Data("what only it had".utf8), "device"))
        let was = a; a = try await a.removing([c.device], t) { _ in }; XCTAssertEqual(a.epoch, 2); b2 = try await look(b2, t); XCTAssertEqual(b2.epoch, 2); XCTAssertEqual(b2.master, a.master); XCTAssertNotEqual(a.master, was.master)
        let gone = try await c.look(t); XCTAssertEqual(gone.standing, .removed); let n = try await b2.list(t).map(\.name).sorted(); XCTAssertEqual(n, ["Mac", "iPhone"]); let kept = try await b2.schools(t); XCTAssertEqual(kept.map(\.name), ["Demo High"])
        let s2 = b2.space(for: school, in: t), y = DeviceExchange(account: school, key: s2.key), d = try await s2.place.read("lost.nexus-sync"); if case .ok(let p) = y.open(d, "device") { XCTAssertEqual(p, Data("what only it had".utf8)) } else { XCTFail("what it had is gone") }; XCTAssertNotEqual(s.key, s2.key)
        let back = try await DeviceRing.recover(code, t, name: "New", kind: "ipad"); XCTAssertEqual(back.master, a.master); let again = try XCTUnwrap(DeviceRing(kept: a.kept)); XCTAssertEqual(again, a)
    }
    /// Broken off at any point, by the connection or by the app being closed, it ends with one set of keys and everything kept.
    func testAChangeOfKeysBrokenOffAnywhere() async throws {
        for cut in stride(from: 1, through: 15, by: 1) {
            let t = Memory(); var (a, _) = try await DeviceRing.make(t, name: "Mac", kind: "mac"); let b = try await join(a, t, "iPhone"), c = try await { a = try await self.look(a, t); return try await self.join(a, t, "Lost") }(); a = try await look(a, t); let bb = try await look(b, t); try await a.adding(school, name: "S", t)
            let s = a.space(for: school, in: t); try await s.place.write("x.nexus-sync", DeviceExchange(account: school, key: s.key).seal(Data("kept".utf8), "device")); var held = a, n = 0
            t.during = { what in if !what.hasPrefix("read") { n += 1; if n == cut { throw Stopped() } } }; do { held = try await a.removing([c.device], t) { held = $0 } } catch {}; t.during = nil
            held = try XCTUnwrap(DeviceRing(kept: held.kept)); held = try await look(held, t); if held.epoch == 1 { held = try await held.removing([c.device], t) { held = $0 } }; let bbb = try await look(bb, t); XCTAssertEqual([held.epoch, bbb.epoch], [2, 2], "cut \(cut)"); XCTAssertEqual(held.master, bbb.master)
            let z = bbb.space(for: school, in: t); if case .ok(let p) = DeviceExchange(account: school, key: z.key).open(try await z.place.read("x.nexus-sync"), "device") { XCTAssertEqual(p, Data("kept".utf8)) } else { XCTFail("cut \(cut)") }; let st = try await c.look(t).standing; XCTAssertEqual(st, .removed)
        }
    }
    /// Two devices each remove another one at the same moment: one change goes first, the other follows it.
    func testTwoChangesAtOnce() async throws {
        let t = Memory(); var (a, _) = try await DeviceRing.make(t, name: "A", kind: "mac"); var b = try await join(a, t, "B"); a = try await look(a, t); let c = try await join(a, t, "C"); a = try await look(a, t); let d = try await join(a, t, "D"); a = try await look(a, t); b = try await look(b, t)
        var bKept = b; t.during = { what in if what.hasPrefix("write k-") { t.during = nil; b = try await b.removing([d.device], t) { bKept = $0 } } }
        var aKept = a; do { a = try await a.removing([c.device], t) { aKept = $0 } } catch {}; a = aKept; b = bKept; for _ in 0..<3 { a = try await look(a, t); b = try await look(b, t) }
        XCTAssertEqual(a.master, b.master); let n = try await a.list(t).map(\.name).sorted(); XCTAssertEqual(n, ["A", "B"]); for x in [c, d] { let s = try await x.look(t).standing; XCTAssertEqual(s, .removed) }
    }
    func testEmptiedErasedAndRolledBack() async throws {
        let t = Memory(); var (a, _) = try await DeviceRing.make(t, name: "A", kind: "mac"); var b = try await join(a, t, "B"); a = try await look(a, t); b = try await look(b, t); let old = t.files["ring-" + a.id]!
        do { _ = try await DeviceRing.make(t, name: "X", kind: "mac"); XCTFail("a second one") } catch is DeviceRing.Occupied {}
        a = try await a.removing([], t) { _ in }; t.files["ring-" + a.id] = old; a = try await look(a, t); let f = try await DeviceRing.read(a.id, t); XCTAssertEqual(f?.epoch, 2, "older keys written over newer ones are put right"); b = try await look(b, t); XCTAssertEqual(b.epoch, 2)
        t.files = [:]; let e = try await a.look(t).standing; XCTAssertEqual(e, .emptied); XCTAssertTrue(t.files.isEmpty, "nothing is put there unasked"); try await a.restore(t); b = try await look(b, t); try await a.erase(t); let g = try await b.look(t).standing; XCTAssertEqual(g, .erased)
        t.offline = true; do { _ = try await a.look(t); XCTFail("offline is not emptied") } catch {}
    }
    /// Somebody who can write in the place answers the new device himself: the digits differ, and whoever changes what was promised is turned away.
    func testAStrangerInBetween() async throws {
        let t = Memory(), (a, _) = try await DeviceRing.make(t, name: "Mac", kind: "mac"), (evil, _) = try await DeviceRing.make(Memory(), name: "Mac", kind: "mac"); var g = RingGuest(name: "iPhone", kind: "iphone"), h = RingHost(), e = RingHost(); _ = try await g.step(t); try await h.look(t, t.names()); try await e.look(t, t.names()); let id = h.callers[0].id
        try await h.answer(id, as: a, t); try await e.answer(id, as: evil, t); _ = try await g.step(t); let s = try await h.step(as: a, t); XCTAssertEqual(s, .elsewhere)
        var o = try JSONDecoder().decode(RingMeeting.Open.self, from: t.files["j-\(id)-open"]!); o.key = RingBox.pub(RingBox.secret()); t.files["j-\(id)-open"] = try JSONEncoder().encode(o); let r = try await e.step(as: evil, t); XCTAssertEqual(r, .refused)
        var late = RingGuest(name: "Late", kind: "mac"); _ = try await late.step(t); let over = try await late.step(t, now: Date().addingTimeInterval(601)).step; XCTAssertEqual(over, .over); XCTAssertFalse(t.files.keys.contains { $0.hasSuffix("-ask") && !$0.contains(id) })
    }
}
