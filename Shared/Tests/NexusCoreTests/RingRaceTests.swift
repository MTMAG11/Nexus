import XCTest
@testable import NexusCore

/// Several devices change their keys in the same moment. Every visit to the place waits for its turn, and a number decides whose turn it is, so each run is one exact order that can be had again.
@CoreActor final class RingRaceTests: XCTestCase {
    private typealias Memory = DeviceExchangeTests.Memory
    private let school = SyncAccount(host: "demo.schoology.com", userId: "4242")
    /// Who is waiting, and who goes next.
    @CoreActor private final class Turns {
        private var waiting: [(Int, CheckedContinuation<Void, Never>)] = [], live = 0, seed: UInt64
        init(_ s: UInt64) { seed = s &* 0x9E37_79B9_7F4A_7C15 | 1 }
        private func number(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        func wait(_ who: Int) async { await withCheckedContinuation { waiting.append((who, $0)) } }
        func run(_ work: [@CoreActor () async -> Void]) async {
            live = work.count; for w in work { Task { @CoreActor in await w(); self.live -= 1 } }
            while live > 0 { if waiting.count < live { await Task.yield(); continue }; waiting.sort { $0.0 < $1.0 }; waiting.remove(at: number(waiting.count)).1.resume(); await Task.yield() }
        }
    }
    /// One device's way to the place. `blind`: what the others are about to do reaches it too late, as a list that Google has not brought up to date.
    private struct Door: SyncTransport {
        var place: Memory, turns: Turns, who: Int, blind: Bool
        func names() async throws -> [String] { await turns.wait(who); let n = try await place.names(); return blind ? n.filter { !$0.hasPrefix("c-") } : n }
        func read(_ n: String) async throws -> Data { await turns.wait(who); return try await place.read(n) }
        func write(_ n: String, _ d: Data) async throws { await turns.wait(who); try await place.write(n, d) }
        func remove(_ n: String) async throws { await turns.wait(who); try await place.remove(n) }
    }
    @CoreActor private final class Phone { var ring: DeviceRing, out = false, codes: [String] = []; init(_ r: DeviceRing) { ring = r }
        func look(_ t: SyncTransport) async { do { let l = try await ring.look(t) { self.ring = $0 }; ring = l.ring; if l.standing == .removed { out = true } } catch {} }
        func change(_ off: [String], _ t: SyncTransport) async { do { ring = try await ring.removing(off, t) { self.ring = $0 } } catch {} }
    }
    private func join(_ a: Phone, _ t: Memory, _ name: String) async throws -> Phone {
        var g = RingGuest(name: name, kind: "iphone"), h = RingHost(); _ = try await g.step(t); try await h.look(t, t.names()); try await h.answer(h.callers[0].id, as: a.ring, t); _ = try await g.step(t); _ = try await h.step(as: a.ring, t); h.agree(); _ = try await h.step(as: a.ring, t); g.agree(); return Phone(try await XCTUnwrapped(g.step(t).ring))
    }
    private func XCTUnwrapped<T>(_ v: T?) throws -> T { try XCTUnwrap(v) }
    /// `a` and `b` change the keys, `c` only looks, x and y are lost ones. Returns how it ended, after everybody has looked a few times.
    private func race(_ seed: UInt64, blind: Bool, a offA: (_ b: String, _ x: String) -> [String], b offB: (_ a: String, _ y: String) -> [String]) async throws -> (a: Phone, b: Phone, c: Phone, x: Phone, y: Phone, t: Memory) {
        DriveTransport.second = 0; defer { DriveTransport.second = 1 }
        let t = Memory(), a = Phone(try await DeviceRing.make(t, name: "A", kind: "mac").ring); var all = [a]; for n in ["B", "C", "X", "Y"] { let p = try await join(a, t, n); all.append(p); for q in all { await q.look(t) } }
        let b = all[1], c = all[2], x = all[3], y = all[4]; try await a.ring.adding(school, name: "S", t); let s = a.ring.space(for: school, in: t); try await s.place.write("x.nexus-sync", DeviceExchange(account: school, key: s.key).seal(Data("kept".utf8), "device"))
        let turns = Turns(seed), door = { Door(place: t, turns: turns, who: $0, blind: blind) }, one = offA(b.ring.device, x.ring.device), two = offB(a.ring.device, y.ring.device)
        await turns.run([{ await a.change(one, door(0)); await a.look(door(0)) }, { await b.change(two, door(1)); await b.look(door(1)) }, { for _ in 0..<3 { await c.look(door(2)) } }])
        for _ in 0..<5 { for p in all where !p.out { await p.look(t) } }; return (a, b, c, x, y, t)
    }
    private func whole(_ p: Phone, _ t: Memory, _ why: String) async throws {
        let z = p.ring.space(for: school, in: t); if let d = try? await z.place.read("x.nexus-sync"), case .ok(let k) = DeviceExchange(account: school, key: z.key).open(d, "device") { XCTAssertEqual(k, Data("kept".utf8), why) } else { XCTFail("work is gone, \(why)") }
        let n = try await p.ring.schools(t).count; XCTAssertEqual(n, 1, why); XCTAssertNil(p.ring.next, why); XCTAssertNil(p.ring.unwanted, why); XCTAssertFalse(t.files.keys.contains { $0.hasPrefix("c-") }, "a claim was left, \(why)")
    }
    func testTwoRemovalsInEveryOrder() async throws {
        for blind in [false, true] { for seed in 1...60 as ClosedRange<UInt64> {
            let why = "seed \(seed) blind \(blind)", r = try await race(seed, blind: blind, a: { [$1] }, b: { [$1] }); XCTAssertEqual(r.a.ring.master, r.b.ring.master, why); XCTAssertEqual(r.a.ring.master, r.c.ring.master, why)
            XCTAssertTrue(r.x.out && r.y.out, "a removed device is back, \(why)"); XCTAssertFalse(r.a.out || r.b.out || r.c.out, why); let n = try await r.a.ring.list(r.t).map(\.name).sorted(); XCTAssertEqual(n, ["A", "B", "C"], why); try await whole(r.c, r.t, why)
        } }
    }
    func testARemovalAndANewCodeInEveryOrder() async throws {
        for blind in [false, true] { for seed in 1...60 as ClosedRange<UInt64> {
            let why = "seed \(seed) blind \(blind)", r = try await race(seed, blind: blind, a: { [$1] }, b: { _, _ in [] }); XCTAssertEqual(r.a.ring.master, r.b.ring.master, why); XCTAssertEqual(r.a.ring.master, r.c.ring.master, why); XCTAssertTrue(r.x.out, "a removed device is back, \(why)"); XCTAssertFalse(r.a.out || r.b.out || r.c.out || r.y.out, why); try await whole(r.c, r.t, why)
            // Whichever device still shows a code shows one that works.
            for p in [r.a, r.b] { if let k = p.ring.code { let back = try await DeviceRing.recover(k, r.t, name: "N", kind: "mac"); XCTAssertEqual(back.master, r.a.ring.master, why) } }; XCTAssertTrue(r.a.ring.code != nil || r.b.ring.code != nil, "nobody has the code, \(why)")
        } }
    }
    func testTheOneThatIsTakenOffChangesTheKeysItself() async throws {
        for blind in [false, true] { for seed in 1...60 as ClosedRange<UInt64> {
            let why = "seed \(seed) blind \(blind)", r = try await race(seed, blind: blind, a: { b, _ in [b] }, b: { _, _ in [] }); XCTAssertTrue(r.b.out, "the removed device stayed, \(why)"); XCTAssertFalse(r.a.out || r.c.out, why); XCTAssertEqual(r.a.ring.master, r.c.ring.master, why); try await whole(r.a, r.t, why)
        } }
    }
    func testEachTakesTheOtherOff() async throws {
        for blind in [false, true] { for seed in 1...60 as ClosedRange<UInt64> {
            let why = "seed \(seed) blind \(blind)", r = try await race(seed, blind: blind, a: { b, _ in [b] }, b: { a, _ in [a] }); XCTAssertNotEqual(r.a.out, r.b.out, "exactly one of the two stays, \(why)"); try await whole(r.a.out ? r.b : r.a, r.t, why)
        } }
    }
    func testAccountsAddedInTheSameMoment() async throws {
        for seed in 1...20 as ClosedRange<UInt64> { let t = Memory(), a = Phone(try await DeviceRing.make(t, name: "A", kind: "mac").ring), b = try await join(a, t, "B"), turns = Turns(seed), x = Door(place: t, turns: turns, who: 0, blind: false), y = Door(place: t, turns: turns, who: 1, blind: false)
            await turns.run([{ try? await a.ring.adding(SyncAccount(host: "one.schoology.com", userId: "1"), name: "One", x) }, { try? await b.ring.adding(SyncAccount(host: "two.schoology.com", userId: "2"), name: "Two", y) }]); let n = try await a.ring.schools(t).map(\.name).sorted(); XCTAssertEqual(n, ["One", "Two"]) }
    }
}
