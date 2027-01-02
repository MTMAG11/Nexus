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
    func testTheExtensionsVectors() async throws {
        struct V: Decodable { struct K: Decodable { var secret: String, `public`: String }; struct R: Decodable { var code: String, secret: String, lock: String }; struct B: Decodable { var to: Int, from: Int?, what: String, plain: String, box: String }
            struct M: Decodable { var n: String, ask: RingMeeting.Ask, offer: RingMeeting.Offer, open: RingMeeting.Open, talk: String, digits: String, once: String, give: String }; struct F: Decodable { var master: String, tag: String, file: DeviceRing.File }; var keys: [K], recovery: R, boxes: [B], meeting: M, ring: F }
        let v = try JSONDecoder().decode(V.self, from: Data(contentsOf: URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/ring-vectors.json"))), b = { (t: String) in NexusAccount.unb64(t)! }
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
        do { _ = try await DeviceRing.recover(code, t, name: "New", kind: "ipad"); XCTFail("the code the lost one may have known") } catch {}; let fresh = try XCTUnwrap(a.code); XCTAssertEqual(try XCTUnwrap(DeviceRing(kept: a.kept)).code, fresh, "kept until it was seen")
        let back = try await DeviceRing.recover(fresh, t, name: "New", kind: "ipad"); XCTAssertEqual(back.master, a.master); let again = try XCTUnwrap(DeviceRing(kept: a.kept)); XCTAssertEqual(again, a)
    }
    /// A removed device that kept everything it ever had: every key, its own secret, the recovery codes and the old files. Nothing written afterwards opens with any of it.
    func testARemovedDeviceOpensNothingNew() async throws {
        let t = Memory(); var (a, first) = try await DeviceRing.make(t, name: "Mac", kind: "mac"); var c = try await join(a, t, "Lost"); let made = try await c.newCode(t) { c = $0 }; c = made.ring; a = try await look(a, t); XCTAssertEqual(a.epoch, 2); let b = try await join(a, t, "iPhone"); c = try await look(c, t); a = try await look(a, t)
        try await a.adding(school, name: "S", t); let s0 = a.space(for: school, in: t); try await s0.place.write("x", DeviceExchange(account: school, key: s0.key).seal(Data("before".utf8), "device")); let old = t.files
        a = try await a.removing([c.device], t) { _ in }; let b2 = try await look(b, t); XCTAssertEqual(b2.master, a.master); let s = a.space(for: school, in: t); try await s.place.write("y", DeviceExchange(account: school, key: s.key).seal(Data("after".utf8), "device"))
        XCTAssertTrue(Set(t.files.keys).intersection(old.keys).allSatisfy { $0.hasPrefix("ring-") || $0.hasPrefix("k-") }, "nothing sealed with the old keys is left")
        let now = t.files, keys = [c.master, NexusAccount.space(c.master, school).key.bytes], secret = try XCTUnwrap(Mirror(reflecting: c).children.first { $0.label == "secret" }?.value as? Data)
        for (n, d) in now {
            let text = String(decoding: d, as: UTF8.self), last = n.split(separator: "-").last.map(String.init) ?? ""
            for k in keys { let x = DeviceExchange(account: school, key: try XCTUnwrap(PairingKey(bytes: k))); for what in ["device", last] { if case .ok = x.open(d, what) { XCTFail(n) } }; for what in ["schools", "ring", "moved", "gone", "member|\(last)"] { XCTAssertNil(NexusAccount.unwrap(k, text, what), n) } }
            if n.hasPrefix("k-") { for p in [nil, a.me.key, b.me.key, c.me.key] { XCTAssertNil(RingBox.open(d, with: secret, from: p, what: n.replacingOccurrences(of: "k-", with: "keys|").replacingOccurrences(of: "-", with: "|")), n) } }
            if n.hasPrefix("ring-") { let f = try JSONDecoder().decode(DeviceRing.File.self, from: d); XCTAssertFalse(DeviceRing.opens(f, c.master)); for code in [first, made.code] { let r = try XCTUnwrap(PairingKey(text: code).flatMap(RingBox.recovery)); XCTAssertNil(RingBox.open(try XCTUnwrap(NexusAccount.unb64(f.wrap)), with: r, what: "recovery|\(f.id)|\(f.epoch)")) } }
        }
        // It writes its old files over the new ones: put right, and nobody follows it.
        for (n, d) in old { t.files[n] = d }; a = try await look(a, t); let b3 = try await look(b2, t); XCTAssertEqual([a.epoch, b3.epoch], [3, 3]); XCTAssertEqual(a.master, b3.master)
    }
    /// One that was asleep while another came in believes the new one's keys: whoever let it in says so. The same after the recovery code was used.
    func testAsleepWhileSomebodyCameIn() async throws {
        let t = Memory(); var (a, code) = try await DeviceRing.make(t, name: "Mac", kind: "mac"); let asleep = try await join(a, t, "iPhone"); a = try await look(a, t); var c = try await join(a, t, "New"); c = try await c.newCode(t) { _ in }.ring
        var l = try await asleep.look(t); XCTAssertEqual(l.standing, .fine); XCTAssertEqual(l.ring.master, c.master); XCTAssertTrue(l.isRecoded); a = try await look(a, t); XCTAssertEqual(a.master, c.master); let b = l.ring
        code = try XCTUnwrap(c.code); var d = try await DeviceRing.recover(code, t, name: "Back", kind: "mac"); d = try await d.removing([c.device], t) { _ in }; l = try await b.look(t); XCTAssertEqual(l.standing, .fine); XCTAssertEqual(l.ring.master, d.master); XCTAssertEqual(l.gone.map(\.name), ["New"]); let st = try await c.look(t).standing; XCTAssertEqual(st, .removed)
    }
    /// To the Drive of another Google account, also broken off anywhere, and with the old one out of reach.
    func testMovingToAnotherPlace() async throws {
        for cut in 0...12 {
            let t = Memory(), u = Memory(); var (a, _) = try await DeviceRing.make(t, name: "Mac", kind: "mac"); var b = try await join(a, t, "iPhone"); a = try await look(a, t); b = try await look(b, t); try await a.adding(school, name: "S", t); let s = a.space(for: school, in: t); try await s.place.write("x", DeviceExchange(account: school, key: s.key).seal(Data("kept".utf8), "device"))
            var n = 0; for p in [t, u] { p.during = { w in if !w.hasPrefix("read") { n += 1; if n == cut { throw Stopped() } } } }; do { a = try await a.move(from: t, to: u, called: "new@example.org") { _ in } } catch {}; t.during = nil; u.during = nil
            if try await !a.isHere(u) { a = try await a.move(from: t, to: u, called: "new@example.org") { _ in } } else { try await a.left(t, for: "new@example.org") }
            let l = try await b.look(t); XCTAssertEqual(l.standing, .moved, "cut \(cut)"); XCTAssertEqual(l.to, "new@example.org"); XCTAssertEqual(t.files.count, 1); a = try await look(a, u); b = try await look(b, u); let z = b.space(for: school, in: u)
            if case .ok(let p) = DeviceExchange(account: school, key: z.key).open(try await z.place.read("x"), "device") { XCTAssertEqual(p, Data("kept".utf8)) } else { XCTFail("cut \(cut)") }
        }
        let u = Memory(); var (a, _) = try await DeviceRing.make(Memory(), name: "Mac", kind: "mac"); a = try await a.move(from: nil, to: u, called: "x") { _ in }; _ = try await look(a, u); do { _ = try await DeviceRing.make(u, name: "X", kind: "mac"); XCTFail() } catch is DeviceRing.Occupied {}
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
