import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The student's devices that meet in a place which only keeps files, such as the hidden folder of their own Google Drive. The place checks nothing and may be read, emptied or
/// written to by somebody else, so everything that matters is decided here, by keys that only the devices hold. Nothing in it names Schoology: the ring belongs to the
/// person, and each Schoology account they ever had is one sealed space in it.
///
///     ring-<id>               which keys count now: their number (epoch), the master key boxed for the recovery code, and a seal that only the master key opens
///     m-<tag>-<device>        a member, sealed: its name and its own public key
///     k-<id>-<epoch>-<to>-<from>   new keys for one member, boxed by another one
///     s-<space>-…             the sealed files of one Schoology account (DeviceExchange)
///     l-<tag>-<space>         one Schoology account there is, sealed. A file for each, so that two devices that add one at the same moment never write over each other
///     l-<tag>                 the same as one list, as it was until 2027-01-02. Still read.
///     c-<id>-<epoch>-<device> a device that is about to write the ring's file with that epoch: the others wait
///     j-<number>-…            a device that is joining (RingMeeting.swift)
///     gone-<id>               everything here was deleted on purpose
///     moved-<id>              the devices meet in another place now, which one is sealed
///
/// The same rules in the extension: src/core/ring.js. Contracts/ring-vectors.json holds both to them. Why it is so: docs/device-ring.md.
public struct DeviceRing: Codable, Equatable, Sendable {
    public struct Peer: Codable, Equatable, Sendable, Identifiable {
        public var id: String, name: String, kind: String
        /// Its public key, as it was when this device first saw it. One that changes later is not believed.
        var key: String
    }
    public struct Member: Equatable, Sendable, Identifiable { public var id: String, name: String, kind: String, seen: String, isMe: Bool }
    struct Next: Codable, Equatable, Sendable { var master: Data, epoch: Int, removing: [String]; var lock: String?, code: String? }

    public let id: String, device: String
    public private(set) var epoch: Int, name: String, kind: String
    let made: Double
    private(set) var master: Data, lock: String, wrap: String, peers: [Peer]
    private let secret: Data
    /// New keys that are on their way: kept here before the place knows of them.
    private(set) var next: Next?
    /// Devices taken off here whose removal another change of keys has passed over.
    private(set) var unwanted: [String]?
    /// The change of keys this device made last. Should another one have written over it in the same moment, the removal is made again, and never forgotten.
    private struct Did: Codable, Equatable { var epoch: Int, gone: [Peer] }
    private var did: Did?
    /// Since when the ring's file cannot be followed although its number is the same: two devices are settling it between them.
    private var stuck: Date?
    /// The recovery code this device made with the newest keys, until the student has seen it.
    public internal(set) var code: String?

    public init?(kept: String) { guard let r = try? JSONDecoder().decode(Self.self, from: Data(kept.utf8)) else { return nil }; self = r }
    public var kept: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    init(id: String, device: String, epoch: Int, name: String, kind: String, made: Double, master: Data, lock: String, wrap: String, peers: [Peer], secret: Data) {
        self.id = id; self.device = device; self.epoch = epoch; self.name = Device.tidy(name); self.kind = kind; self.made = made; self.master = master; self.lock = lock; self.wrap = wrap; self.peers = peers.filter { $0.id != device }; self.secret = secret
    }
    var me: Peer { Peer(id: device, name: name, kind: kind, key: RingBox.pub(secret)) }
    /// Names of the others, for the question whether one is to be removed.
    public var others: [Peer] { peers }

    // MARK: The file that says which keys count

    struct File: Codable { var v = 1; var id: String, made: Double, epoch: Int, lock: String, wrap: String, check: String }
    private struct Check: Codable, Equatable { var id: String, made: Double, epoch: Int, lock: String }
    static let most = 200_000
    static func fileName(_ id: String) -> String { "ring-" + id }
    static func isID(_ s: some StringProtocol) -> Bool { s.count == 32 && s.allSatisfy { $0.isASCII && ($0.isNumber || ("a"..."f").contains($0)) } }
    static func seal(_ key: Data, _ v: some Encodable, _ what: String) throws -> String { let e = JSONEncoder(); e.outputFormatting = .sortedKeys; return try NexusAccount.wrap(key, e.encode(v), what) }
    static func unseal<T: Decodable>(_ key: Data, _ t: String?, _ what: String) -> T? { NexusAccount.unwrap(key, t, what).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private static func file(id: String, made: Double, epoch: Int, lock: String, wrap: String, master: Data) throws -> Data {
        let c = try seal(master, Check(id: id, made: made, epoch: epoch, lock: lock), "ring"), e = JSONEncoder(); e.outputFormatting = .sortedKeys; return try e.encode(File(id: id, made: made, epoch: epoch, lock: lock, wrap: wrap, check: c))
    }
    /// True only when whoever wrote it held this master key, and nothing in it was changed.
    static func opens(_ f: File, _ master: Data) -> Bool { let c: Check? = unseal(master, f.check, "ring"); return c == Check(id: f.id, made: f.made, epoch: f.epoch, lock: f.lock) }
    struct Newer: Error {}
    static func read(_ id: String, _ t: SyncTransport) async throws -> File? {
        let d = try await t.read(fileName(id)); guard d.count < most else { return nil }; struct V: Decodable { var v: Int }
        if let v = try? JSONDecoder().decode(V.self, from: d), v.v > 1 { throw Newer() }
        guard let f = try? JSONDecoder().decode(File.self, from: d), f.id == id, f.epoch > 0, f.epoch < 1_000_000 else { return nil }; return f
    }
    /// The ring that is in this place: the oldest, should two devices have begun at the same moment.
    static func find(_ t: SyncTransport) async throws -> File? {
        var all: [File] = []; for n in try await t.names().sorted() where n.hasPrefix("ring-") && isID(n.dropFirst(5)) { if let f = try await read(String(n.dropFirst(5)), t) { all.append(f) } }
        return all.min { ($0.made, $0.id) < ($1.made, $1.id) }
    }
    /// Whether the student has devices here already. Throws when the place cannot be asked: that is never "no".
    public static func isThere(_ t: SyncTransport) async throws -> Bool { do { return try await find(t) != nil } catch is Newer { throw StoreError(newerText) } }
    public static let newerText = "Another device has a newer Nexus. Update this one."

    // MARK: Beginning, and coming back with the recovery code

    /// The first device. Throws `Occupied` when there are devices here already, also when another one began at the same moment.
    public struct Occupied: Error {}
    public static func make(_ t: SyncTransport, name: String, kind: String, now: Date = Date()) async throws -> (ring: DeviceRing, code: String) {
        guard try await !isThere(t) else { throw Occupied() }
        let (code, pub) = RingBox.recovery(), master = PairingKey().bytes, id = RingBox.random(16), made = (now.timeIntervalSince1970 * 1000).rounded()
        let wrap = try NexusAccount.b64(RingBox.seal(master, for: pub, what: "recovery|\(id)|1"))
        var r = DeviceRing(id: id, device: RingBox.random(6), epoch: 1, name: name, kind: kind, made: made, master: master, lock: pub, wrap: wrap, peers: [], secret: RingBox.secret())
        try await t.write(fileName(id), file(id: id, made: made, epoch: 1, lock: pub, wrap: wrap, master: master))
        if let first = try await find(t), first.id != id { try await t.remove(fileName(id)); throw Occupied() }
        r.code = code.text; try await r.sayHello(t, now: now); return (r, code.text)
    }
    public static func recover(_ text: String, _ t: SyncTransport, name: String, kind: String, now: Date = Date()) async throws -> DeviceRing {
        guard let code = PairingKey(text: text) else { throw StoreError("That code has a mistake in it. Check it letter by letter.") }
        let found: File?; do { found = try await find(t) } catch is Newer { throw StoreError(newerText) }
        guard let f = found else { throw StoreError("There are no Nexus devices in this place.") }
        guard let s = RingBox.recovery(code), let m = NexusAccount.unb64(f.wrap).flatMap({ RingBox.open($0, with: s, what: "recovery|\(f.id)|\(f.epoch)") }), m.count == 32, RingBox.pub(s) == f.lock, opens(f, m) else { throw StoreError("This code does not belong to the devices in this place.") }
        var r = DeviceRing(id: f.id, device: RingBox.random(6), epoch: f.epoch, name: name, kind: kind, made: f.made, master: m, lock: f.lock, wrap: f.wrap, peers: [], secret: RingBox.secret())
        r.peers = try await r.members(t, t.names()).map(\.0); try await r.sayHello(t, now: now)
        guard try await r.counts(t) else { try? await r.leave(t); throw StoreError(busyText) }        // the keys changed while this was under way
        try? await r.give(r.peers, r.peers + [r.me], from: byCode, s, t); return r
    }
    /// A new recovery code. The keys change with it: whoever has the old code, and an old copy of the ring's file (Google keeps them for a while), opens nothing that comes after.
    public func newCode(_ t: SyncTransport, now: Date = Date(), keep: (DeviceRing) throws -> Void) async throws -> (ring: DeviceRing, code: String) {
        guard next == nil else { throw StoreError(Self.busyText) }
        let r = try await removing([], t, now: now, keep: keep); guard let c = r.code else { throw StoreError(Self.busyText) }; return (r, c)
    }
    /// The student has the code now, so it is kept nowhere any more.
    public func codeSeen() -> DeviceRing { var r = self; r.code = nil; return r }
    static let busyText = "Your devices are being changed right now. Try again in a minute."
    /// Whether the keys this device has are the ones that count at this moment.
    func counts(_ t: SyncTransport) async throws -> Bool { guard let f = try await Self.read(id, t) else { return false }; return f.epoch == epoch && Self.opens(f, master) }
    private func put(_ t: SyncTransport) async throws { try await t.write(Self.fileName(id), Self.file(id: id, made: made, epoch: epoch, lock: lock, wrap: wrap, master: master)) }

    // MARK: Who is in it

    private struct Card: Codable { var id: String, name: String, kind: String, key: String, seen: String }
    static func tag(_ master: Data, _ what: String) -> String { NexusAccount.hex(NexusAccount.derive(master, what).prefix(8)) }
    private static func cardName(_ master: Data, _ device: String) -> String { "m-\(tag(master, "members"))-\(device)" }
    private static func day(_ d: Date) -> String { LocalDate(d, zone: TimeZone(identifier: "UTC")!).description }
    func sayHello(_ t: SyncTransport, now: Date = Date()) async throws { try await Self.write(me, seen: Self.day(now), master, t) }
    private static func write(_ p: Peer, seen: String, _ master: Data, _ t: SyncTransport) async throws { try await t.write(cardName(master, p.id), Data(seal(master, Card(id: p.id, name: p.name, kind: p.kind, key: p.key, seen: seen), "member|\(p.id)").utf8)) }
    func members(_ t: SyncTransport, _ names: [String]) async throws -> [(Peer, String)] {
        var out: [(Peer, String)] = []; let head = Self.cardName(master, "")
        for n in names.sorted() where n.hasPrefix(head) {
            let d = String(n.dropFirst(head.count)); guard RingBox.isDevice(d), let raw = try? await t.read(n), raw.count < 8_000, let c: Card = Self.unseal(master, String(decoding: raw, as: UTF8.self), "member|\(d)"), c.id == d, RingBox.isKey(c.key) else { continue }
            out.append((Peer(id: d, name: Device.tidy(c.name), kind: String(c.kind.prefix(20)), key: c.key), String(c.seen.prefix(10)))); if out.count >= 50 { break }
        }
        return out
    }
    public func list(_ t: SyncTransport) async throws -> [Member] {
        let all = try await members(t, t.names()).map { Member(id: $0.0.id, name: $0.0.name, kind: $0.0.kind, seen: $0.1, isMe: $0.0.id == device) }
        return (all.contains(where: \.isMe) ? all : [Member(id: device, name: name, kind: kind, seen: "", isMe: true)] + all).sorted { $0.isMe && !$1.isMe }
    }
    public func renamed(_ n: String, _ t: SyncTransport, now: Date = Date()) async throws -> DeviceRing { var r = self; r.name = Device.tidy(n); try await r.sayHello(t, now: now); return r }

    // MARK: How it stands

    public enum Standing: Equatable, Sendable {
        case fine
        /// This device was taken off, or the keys were changed by somebody it does not know. Nothing here is lost.
        case removed
        /// Nothing of the ring is there any more, and nobody said that it was meant. `restore` puts it back.
        case emptied
        /// Everything was deleted on purpose, on another device.
        case erased
        /// They meet in another place now: in `Look.to`, when this device could read it.
        case moved
        case newer
    }
    public struct Look: Sendable { public var standing: Standing, ring: DeviceRing, new: [Peer] = []; public var names: [String] = []
        /// Devices that another one took off, and whether the recovery code was changed elsewhere.
        public var gone: [Peer] = [], isRecoded = false, to: String? }
    /// Asked before every exchange. Takes new keys from members it knows, puts back a file that an older set of keys wrote over, and ends a change of keys that was broken off.
    /// `ring` in the answer is to be kept before anything else is asked.
    public func look(_ t: SyncTransport, now: Date = Date(), keep: (DeviceRing) throws -> Void = { _ in }) async throws -> Look {
        var r = self, new: [Peer] = []; let names = try await t.names()
        if names.contains(Self.movedName(id)) {
            let raw = try await t.read(Self.movedName(id)), to: String? = [master, next?.master].compactMap { $0 }.lazy.compactMap { m -> String? in Self.unseal(m, String(decoding: raw, as: UTF8.self), "moved") }.first
            if to != nil || !names.contains(Self.fileName(id)) { var l = Look(standing: .moved, ring: self); l.to = to; return l }        // one that cannot be read counts only when the ring itself is gone
        }
        guard names.contains(Self.fileName(id)) else {
            let marker = "gone-" + id; if names.contains(marker) { let raw = try await t.read(marker); if [master, next?.master].compactMap({ $0 }).contains(where: { m in let s: String? = Self.unseal(m, String(decoding: raw, as: UTF8.self), "gone"); return s == id }) { return Look(standing: .erased, ring: self) } }
            return Look(standing: .emptied, ring: self)
        }
        let found: File?; do { found = try await Self.read(id, t) } catch is Newer { return Look(standing: .newer, ring: self) }
        guard let f = found else { throw StoreError("What your devices keep could not be read just now. It is tried again.") }
        if f.epoch < epoch { try await put(t) }        // an older set of keys wrote over it: a device that was removed still could
        else if f.epoch == epoch, Self.opens(f, master) { r.stuck = nil; if f.lock != lock || f.wrap != wrap { r.lock = f.lock; r.wrap = f.wrap } }
        else if let n = r.next, f.epoch == n.epoch, Self.opens(f, n.master) {
            let places = ((try? await schools(t)) ?? []).map(\.account); r = r.taking(n.master, f, peers.filter { !n.removing.contains($0.id) }); r.code = n.code; r.did = Did(epoch: n.epoch, gone: peers.filter { n.removing.contains($0.id) }); try keep(r)
            try? await Self.sweep(master, t, places)        // it was broken off after the keys counted and before the old files went
        }
        else if let followed = try await r.follow(f, names, t) {
            let was = r.next, off = (was?.removing ?? []) + (unwanted ?? []) + (did?.gone.map(\.id) ?? []); r = followed; let places = ((try? await r.schools(t)) ?? []).map(\.account); try? await Self.sweep(master, t, places)      // also what a device wrote with the old keys in the moment they changed
            if let was { try? await Self.sweep(was.master, t, places) }
            let left = off.filter { id in r.peers.contains { $0.id == id } }; r.unwanted = left.isEmpty ? nil : left; try keep(r)
        }
        else if f.epoch == epoch, let mine = did, mine.epoch == epoch, !mine.gone.isEmpty {
            // A device taken off here wrote its own change over this one in the same moment. If it meant to keep this device, the removal counts. If each took the other off, one of the two stays, the same one for both.
            guard try await wasKept(f, by: mine.gone, t) || lock < f.lock else { return Look(standing: .removed, ring: self) }; try await put(t)
        }
        else if f.epoch == epoch, did?.epoch != epoch, now.timeIntervalSince(stuck ?? now) < 600 { if stuck == nil { r.stuck = now; try keep(r) }; throw StoreError(Self.busyText) }
        else { return Look(standing: .removed, ring: self) }
        // Who is new. Asked before the keys change, so that one that came in a moment ago gets them too.
        func greet(_ cards: [(Peer, String)]) { let off = Set((r.next?.removing ?? []) + (r.unwanted ?? [])); for (p, _) in cards where p.id != device && !off.contains(p.id) { if let i = r.peers.firstIndex(where: { $0.id == p.id }) { if r.peers[i].key == p.key { r.peers[i].name = p.name } } else { r.peers.append(p); new.append(p) } } }
        if r.next != nil || r.unwanted != nil { greet(try await r.members(t, t.names())); if let n = r.next { r = try await r.finish(n, t, now: now, keep: keep) } else if let u = r.unwanted { r = try await r.removing(u, t, now: now, keep: keep) } }
        let cards = try await r.members(t, r.epoch == epoch ? names : t.names()); greet(cards)
        if cards.first(where: { $0.0.id == device })?.1 != Self.day(now) { try await r.sayHello(t, now: now) }
        if r != self { try keep(r) }
        let mine = Set((next?.removing ?? []) + (unwanted ?? []) + (did?.gone.map(\.id) ?? [])), gone = r.epoch == epoch ? [] : peers.filter { p in !mine.contains(p.id) && !r.peers.contains { $0.id == p.id } }
        return Look(standing: .fine, ring: r, new: new, names: names, gone: gone, isRecoded: r.lock != lock && r.code == nil)
    }
    private func taking(_ m: Data, _ f: File, _ p: [Peer]) -> DeviceRing { var r = self; if f.lock != lock { r.code = nil }; r.master = m; r.epoch = f.epoch; r.lock = f.lock; r.wrap = f.wrap; r.peers = p.filter { $0.id != device }; r.next = nil; r.unwanted = nil; r.did = nil; r.stuck = nil; return r }
    /// Puts everything back after the place was emptied. The sealed files follow with the next exchange, from each device's own data.
    public func restore(_ t: SyncTransport, now: Date = Date()) async throws { guard try await Self.find(t) == nil else { throw Occupied() }; try await put(t); try await sayHello(t, now: now) }

    // MARK: Another place, such as the Drive of another Google account

    static func movedName(_ id: String) -> String { "moved-" + id }
    /// Whether this very ring is there: the devices moved, and another one was first.
    public func isHere(_ t: SyncTransport) async throws -> Bool { try await t.names().contains(Self.fileName(id)) }
    /// Takes everything to `new`. Nothing counts there before the ring's own file is written, and nothing old goes before that, so it may be broken off and begun again.
    /// `old` is nil when the old place cannot be opened any more: then the others bring what they have once they follow. `to` is what the others are told, sealed.
    public func move(from old: SyncTransport?, to new: SyncTransport, called to: String, now: Date = Date(), keep: (DeviceRing) throws -> Void) async throws -> DeviceRing {
        guard try await Self.find(new) == nil else { throw Occupied() }; var r = self, taken: [String] = []
        if let old {
            let l = try await look(old, now: now, keep: keep)
            switch l.standing { case .fine: r = l.ring; case .emptied: break; case .newer: throw StoreError(Self.newerText); default: throw StoreError("This device isn’t one of them any more.") }
            if l.standing == .fine { for n in try await old.names() where Self.isOurs(n) && !["ring-", "j-", "c-", "gone-", "moved-"].contains(where: n.hasPrefix) { try await new.write(n, old.read(n)); taken.append(n) } }
        }
        for n in try await new.names() where n == "gone-" + id || n == Self.movedName(id) { try await new.remove(n) }
        let there = try await Set(new.names()); guard taken.allSatisfy(there.contains) else { throw StoreError("Not everything arrived in the other Google account. Nothing was changed. Try again.") }
        try await r.sayHello(new, now: now); try await r.put(new); if let old { try? await r.left(old, for: to) }; return r
    }
    /// Says in the old place where they went, and empties it. Done by whoever moves, and again by any that follows, should it have been broken off.
    public func left(_ old: SyncTransport, for to: String) async throws {
        let names = try await old.names(); if !names.contains(Self.movedName(id)) { guard let f = try await Self.read(id, old), Self.opens(f, master) else { return }; try await old.write(Self.movedName(id), Data(Self.seal(master, to, "moved").utf8)) }
        for n in names.filter({ $0.hasPrefix("ring-") }) + names.filter({ !$0.hasPrefix("ring-") }) where Self.isOurs(n) && !n.hasPrefix("gone-") && !n.hasPrefix("moved-") { try await old.remove(n) }
    }

    // MARK: New keys, for when a device was lost

    /// Keys for one member, and who the members are. Of the same epoch as the ring, it says who came in: the member has the keys already, but may not have been there to see it,
    /// and would not believe new keys from somebody it never met.
    private struct Gift: Codable { var master: String, epoch: Int, peers: [Peer], lock: String? }
    /// In the place of a device's name: whoever had the recovery code.
    private static let byCode = "000000000000"
    private static func giftName(_ id: String, _ e: Int, _ to: String, _ from: String) -> String { "k-\(id)-\(e)-\(to)-\(from)" }
    private static func giftUse(_ id: String, _ e: Int, _ to: String, _ from: String) -> String { "keys|\(id)|\(e)|\(to)|\(from)" }
    private func give(_ who: [Peer], _ all: [Peer], from: String, _ key: Data, _ t: SyncTransport) async throws {
        let gift = try JSONEncoder().encode(Gift(master: NexusAccount.b64(master), epoch: epoch, peers: all, lock: lock)); for p in who { try await t.write(Self.giftName(id, epoch, p.id, from), RingBox.seal(gift, for: p.key, from: key, what: Self.giftUse(id, epoch, p.id, from))) }
    }
    /// Tells the others who was let in here, and this device itself, which has not seen the new one's card yet.
    func vouch(for new: Peer, _ t: SyncTransport) async { try? await give(peers.filter { $0.id != new.id } + [me], peers.filter { $0.id != new.id } + [new, me], from: device, secret, t) }
    /// The keys that count now, from members this device knew before. One that was away for several changes takes them one after the other.
    private func follow(_ f: File, _ names: [String], _ t: SyncTransport) async throws -> DeviceRing? {
        var r = self
        for e in epoch...max(epoch, f.epoch) {
            var again = true; while again {
                again = false
                for p in r.peers + [Peer(id: Self.byCode, name: "", kind: "", key: r.lock), me] {
                    let n = Self.giftName(id, e, device, p.id); guard names.contains(n) else { continue }
                    let raw = try await t.read(n); guard raw.count < Self.most, let d = RingBox.open(raw, with: secret, from: p.key, what: Self.giftUse(id, e, device, p.id)), let g = try? JSONDecoder().decode(Gift.self, from: d), g.epoch == e, let m = NexusAccount.unb64(g.master), m.count == 32 else { continue }
                    if r.epoch == e, m == r.master { let more = g.peers.filter { x in x.id != device && RingBox.isKey(x.key) && !r.peers.contains { $0.id == x.id } }; if !more.isEmpty { r.peers += more; again = true; break }; continue }
                    guard p.id != Self.byCode, p.id != device else { continue }; if Self.opens(f, m) { return r.taking(m, f, g.peers) }
                    if e > r.epoch { r.master = m; r.peers = g.peers.filter { $0.id != device }; r.epoch = e; r.lock = g.lock ?? r.lock; again = true; break }
                }
            }
        }
        return nil
    }
    /// Whether one of these wrote the file and gave this device its keys as well.
    private func wasKept(_ f: File, by who: [Peer], _ t: SyncTransport) async throws -> Bool {
        let names = Set(try await t.names()); for p in who { let n = Self.giftName(id, f.epoch, device, p.id); guard names.contains(n) else { continue }; let raw = try await t.read(n)
            if raw.count < Self.most, let d = RingBox.open(raw, with: secret, from: p.key, what: Self.giftUse(id, f.epoch, device, p.id)), let g = try? JSONDecoder().decode(Gift.self, from: d), let m = NexusAccount.unb64(g.master), Self.opens(f, m) { return true } }
        return false
    }
    private struct Claim: Codable { var device: String, at: Double }
    private static func claimName(_ id: String, _ e: Int, _ device: String) -> String { "c-\(id)-\(e)-\(device)" }
    /// The place cannot say "only if nobody else has": so each says what it is about to do, then looks who else has said so. Of two that see each other the lower name goes first. One that
    /// is older than two minutes was broken off. A device that is being taken off is not waited for, or it could put its own removal off for ever.
    private func turn(_ n: Next, _ t: SyncTransport, now: Date) async throws {
        let head = "c-\(id)-\(n.epoch)-", mine = head + device, began = Date()
        for k in 0..<8 {
            let at = now.addingTimeInterval(Date().timeIntervalSince(began)); try await t.write(mine, Data(Self.seal(master, Claim(device: device, at: at.timeIntervalSince1970 * 1000), "claim|\(n.epoch)|\(device)").utf8)); var others: [String] = []
            for x in try await t.names() where x.hasPrefix(head) && x != mine {
                let d = String(x.dropFirst(head.count)); guard peers.contains(where: { $0.id == d }), !n.removing.contains(d), let raw = try? await t.read(x), raw.count < 4_000, let c: Claim = Self.unseal(master, String(decoding: raw, as: UTF8.self), "claim|\(n.epoch)|\(d)"), c.device == d, abs(c.at / 1000 - at.timeIntervalSince1970) < 120 else { continue }; others.append(d)
            }
            if others.isEmpty { return }; if others.contains(where: { $0 < device }) { try await t.remove(mine) }
            if k < 7 { try await Task.sleep(for: .seconds(DriveTransport.second)) }; guard try await counts(t) else { break }
        }
        try? await t.remove(mine); throw StoreError(Self.sameTime)
    }
    private static let sameTime = "Another device changed the keys at the same moment. It is tried again."
    /// Takes devices off: everything gets new keys, which the devices that stay receive by themselves. What a removed device knows opens nothing that comes after.
    /// What it had shared stays, since it may be the only copy. The recovery code changes too: the removed device may have known it, or made it itself.
    public func removing(_ ids: [String], _ t: SyncTransport, now: Date = Date(), keep: (DeviceRing) throws -> Void) async throws -> DeviceRing {
        guard next == nil else { return try await finish(next!, t, now: now, keep: keep) }
        guard let f = try await Self.read(id, t), f.epoch == epoch, Self.opens(f, master) else { throw StoreError(Self.busyText) }
        let (code, lock) = RingBox.recovery(); var r = self; r.next = Next(master: PairingKey().bytes, epoch: epoch + 1, removing: ids, lock: lock, code: code.text); r.unwanted = nil; try keep(r); return try await r.finish(r.next!, t, now: now, keep: keep)
    }
    /// May be done again from the start at any point: nothing counts before the ring's own file is written, and nothing old goes before that.
    private func finish(_ n: Next, _ t: SyncTransport, now: Date, keep: (DeviceRing) throws -> Void) async throws -> DeviceRing {
        let names = try await t.names(), cards = try await members(t, names), stay = cards.filter { c in c.0.id != device && !n.removing.contains(c.0.id) && peers.contains { $0.id == c.0.id && $0.key == c.0.key } }
        for s in try await schools(t) { try await Self.carry(s.account, from: master, to: n.master, names, t); try await Self.note(s, n.master, t) }
        let all = stay.map(\.0) + [me], lock = n.lock ?? lock, gift = try JSONEncoder().encode(Gift(master: NexusAccount.b64(n.master), epoch: n.epoch, peers: all, lock: lock))
        for (p, seen) in stay { try await Self.write(p, seen: seen, n.master, t); try await t.write(Self.giftName(id, n.epoch, p.id, device), RingBox.seal(gift, for: p.key, from: secret, what: Self.giftUse(id, n.epoch, p.id, device))) }
        try await Self.write(me, seen: Self.day(now), n.master, t)
        // Somebody else may have changed the keys meanwhile: theirs count then, and this is taken up again after them (`look`).
        try await turn(n, t, now: now); let claim = Self.claimName(id, n.epoch, device), card = Self.cardName(master, "")
        // One that was let in since this began has to get the new keys as well.
        guard try await counts(t), try await t.names().allSatisfy({ !$0.hasPrefix(card) || names.contains($0) }) else { try? await t.remove(claim); throw StoreError(Self.sameTime) }
        let w = try NexusAccount.b64(RingBox.seal(n.master, for: lock, what: "recovery|\(id)|\(n.epoch)")); var e = DeviceRing(id: id, device: device, epoch: n.epoch, name: name, kind: kind, made: made, master: n.master, lock: lock, wrap: w, peers: stay.map(\.0), secret: secret); e.code = n.code; e.did = Did(epoch: n.epoch, gone: peers.filter { n.removing.contains($0.id) })
        do { try await e.put(t) } catch { try? await t.remove(claim); throw error }; try keep(e); try? await t.remove(claim)
        try? await Self.sweep(master, t, ((try? await e.schools(t)) ?? []).map(\.account))
        for x in names where n.removing.contains(where: { x.hasPrefix("k-\(id)-") && x.split(separator: "-").dropFirst(3).first.map(String.init) == $0 }) { try? await t.remove(x) }
        return e
    }
    /// What was sealed with a set of keys that no longer counts.
    private static func sweep(_ master: Data, _ t: SyncTransport, _ places: [SyncAccount]) async throws {
        let list = listName(master), cards = cardName(master, ""); var heads = [cards, list + "-"] + places.map { spaceHead(master, $0) }; if let raw = try? await t.read(list), let l: List = unseal(master, String(decoding: raw, as: UTF8.self), "schools") { heads += l.schools.map { spaceHead(master, $0.account) } }
        for n in try await t.names() where n == list || heads.contains(where: n.hasPrefix) { try await t.remove(n) }
    }
    /// The sealed files of one Schoology account, sealed again with the new keys.
    private static func carry(_ a: SyncAccount, from old: Data, to new: Data, _ names: [String], _ t: SyncTransport) async throws {
        let head = spaceHead(old, a), to = spaceHead(new, a), x = DeviceExchange(account: a, key: NexusAccount.space(old, a).key), y = DeviceExchange(account: a, key: NexusAccount.space(new, a).key), there = Set(names)
        for n in names where n.hasPrefix(head) {
            let short = String(n.dropFirst(head.count)), isPicture = short.hasPrefix("p-")
            guard case .ok(let plain) = x.open(try await t.read(n), isPicture ? short : "device") else { continue }        // not whole: its device writes it again
            let now = isPicture ? y.pictureName(AssetStore.id(of: String(decoding: plain, as: UTF8.self)) ?? "") : short; if isPicture, there.contains(to + now) { continue }
            try await t.write(to + now, y.seal(plain, isPicture ? now : "device"))
        }
    }

    // MARK: What it holds

    /// A Schoology account the student has or had. It stays when they leave the school, so its work can still be opened on a new device.
    public struct Kept: Codable, Equatable, Sendable { public var account: SyncAccount, name: String }
    private struct List: Codable { var v = 1; var schools: [Kept] }
    private static func listName(_ master: Data) -> String { "l-" + tag(master, "schools") }
    public func schools(_ t: SyncTransport) async throws -> [Kept] {
        let list = Self.listName(master), names = try await t.names().sorted(); var all: [Kept] = []
        if names.contains(list), let l: List = Self.unseal(master, String(decoding: try await t.read(list), as: UTF8.self), "schools") { all = l.schools }
        for n in names.filter({ $0.hasPrefix(list + "-") }).prefix(60) { let raw = try await t.read(n); if raw.count < 8_000, let k: Kept = Self.unseal(master, String(decoding: raw, as: UTF8.self), "school"), n == Self.schoolName(master, k.account), !all.contains(where: { $0.account == k.account }) { all.append(k) } }
        return all.filter(\.account.isValid).prefix(40).map { Kept(account: $0.account, name: Device.tidy($0.name)) }
    }
    private static func schoolName(_ master: Data, _ a: SyncAccount) -> String { "\(listName(master))-\(NexusAccount.space(master, a).id)" }
    private static func note(_ k: Kept, _ master: Data, _ t: SyncTransport) async throws { try await t.write(schoolName(master, k.account), Data(seal(master, k, "school").utf8)) }
    public func adding(_ a: SyncAccount, name: String, _ t: SyncTransport) async throws {
        guard try await !schools(t).contains(where: { $0.account == a }) else { return }; try await Self.note(Kept(account: a, name: Device.tidy(name)), master, t)
    }
    private static func spaceHead(_ master: Data, _ a: SyncAccount) -> String { "s-\(NexusAccount.space(master, a).id)-" }
    /// The sealed files of one Schoology account, and the key they are sealed with.
    public func space(for a: SyncAccount, in t: SyncTransport) -> (place: SyncTransport, key: PairingKey) { (RingSpace(place: t, head: Self.spaceHead(master, a)), NexusAccount.space(master, a).key) }

    // MARK: Leaving

    /// This device is no longer one of them. What it gave stays with the others.
    public func leave(_ t: SyncTransport) async throws { try await t.remove(Self.cardName(master, device)) }
    /// Deletes all of it, for every device, and says that it was meant.
    public func erase(_ t: SyncTransport) async throws {
        try await t.write("gone-" + id, Data(Self.seal(master, id, "gone").utf8)); for n in try await t.names() where Self.isOurs(n) && !n.hasPrefix("gone-") { try await t.remove(n) }
    }
    /// Only for a student who has neither another device nor the code: what is there cannot be opened by anybody any more.
    public static func clear(_ t: SyncTransport) async throws { for n in try await t.names() where isOurs(n) { try await t.remove(n) } }
    static func isOurs(_ n: String) -> Bool { ["ring-", "m-", "k-", "s-", "l-", "j-", "c-", "gone-", "moved-"].contains(where: n.hasPrefix) }
}

/// One Schoology account's files among the others in the same place.
struct RingSpace: SyncTransport {
    var place: SyncTransport, head: String
    func names() async throws -> [String] { try await place.names().filter { $0.hasPrefix(head) }.map { String($0.dropFirst(head.count)) } }
    func read(_ name: String) async throws -> Data { try await place.read(head + name) }
    func write(_ name: String, _ data: Data) async throws { try await place.write(head + name, data) }
    func remove(_ name: String) async throws { try await place.remove(head + name) }
    func glance(except mine: String) async -> String? { await place.glance(except: head + mine) }
    var pace: Double { place.pace }
}

/// Boxes that one key pair closes for another: P-256, HKDF-SHA256 and AES-256-GCM, which the browser's own cryptography has too. With `from`, only that sender can have
/// closed it. The public key made for this one box goes in front.
enum RingBox {
    static func random(_ n: Int) -> String { NexusAccount.hex(PairingKey().bytes.prefix(n)) }
    static func secret() -> Data { P256.KeyAgreement.PrivateKey().rawRepresentation }
    static func pub(_ s: Data) -> String { ((try? P256.KeyAgreement.PrivateKey(rawRepresentation: s))?.publicKey.x963Representation).map(NexusAccount.b64) ?? "" }
    static func key(_ t: String) -> P256.KeyAgreement.PublicKey? { NexusAccount.unb64(t).flatMap { try? P256.KeyAgreement.PublicKey(x963Representation: $0) } }
    static func isKey(_ t: String) -> Bool { key(t) != nil }
    static func isDevice(_ t: String) -> Bool { t.range(of: "^[a-f0-9]{12}$", options: .regularExpression) != nil }
    static func recovery(_ c: PairingKey) -> Data? { let s = NexusAccount.derive(c.bytes, "recovery"); return (try? P256.KeyAgreement.PrivateKey(rawRepresentation: s)) == nil ? nil : s }
    /// A code and the public key that goes with it. Nearly every number is a key; one that is not is thrown away.
    static func recovery() -> (PairingKey, String) { while true { let c = PairingKey(); if let s = recovery(c) { return (c, pub(s)) } } }
    static func meet(_ s: Data, _ p: String) -> Data? { guard let k = try? P256.KeyAgreement.PrivateKey(rawRepresentation: s), let q = key(p), let x = try? k.sharedSecretFromKeyAgreement(with: q) else { return nil }; return x.withUnsafeBytes { Data($0) } }
    private static func lock(_ secrets: Data, _ parts: [String], _ what: String) -> SymmetricKey { HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secrets), salt: Data(SHA256.hash(data: Data(parts.joined(separator: "|").utf8))), info: Data("nexus-ring|\(what)".utf8), outputByteCount: 32) }
    static func seal(_ plain: Data, for to: String, from s: Data? = nil, what: String) throws -> Data { try seal(plain, for: to, from: s, what: what, once: secret()) }
    static func seal(_ plain: Data, for to: String, from s: Data?, what: String, once e: Data) throws -> Data {
        let mine = pub(e); guard var x = meet(e, to), let front = NexusAccount.unb64(mine) else { throw StoreError("The keys could not be sealed.") }
        if let s { guard let y = meet(s, to) else { throw StoreError("The keys could not be sealed.") }; x += y }
        guard let box = try AES.GCM.seal(plain, using: lock(x, [mine, to, s.map(pub) ?? ""], what), authenticating: Data(what.utf8)).combined else { throw StoreError("The keys could not be sealed.") }; return front + box
    }
    static func open(_ d: Data, with s: Data, from p: String? = nil, what: String) -> Data? {
        guard d.count > 65 + 28 else { return nil }; let front = NexusAccount.b64(Data(d.prefix(65))); guard var x = meet(s, front) else { return nil }
        if let p { guard let y = meet(s, p) else { return nil }; x += y }
        return (try? AES.GCM.SealedBox(combined: Data(d.dropFirst(65)))).flatMap { try? AES.GCM.open($0, using: lock(x, [front, pub(s), p ?? ""], what), authenticating: Data(what.utf8)) }
    }
}
