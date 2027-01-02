import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// How a new device is let in: both screens show the same six digits, and the student says so on both. No code is typed or sent.
///
///     new device   j-<n>-ask     its name, and a promise (hash) of the keys it will show
///     member       j-<n>-offer   its own one-time key and number, once the student pressed on it there
///     new device   j-<n>-open    the keys it had promised
///     both         six digits, worked out from everything above
///     member       j-<n>-give    the ring's keys, sealed for the one-time keys of both, after the student said the digits are the same
///
/// Whoever can write in the place could put themselves between the two. They would have to choose their keys before they can know what the digits become, because the new
/// device has promised its own and the member answers only to a promise. So they have one guess in a million each time, and a wrong guess shows as two different numbers. It is the
/// comparison Bluetooth uses for the same purpose. Each side takes the other's word only after its own student has compared.
public enum RingMeeting {
    /// How long a question is answered after this device has first seen it.
    public static let lasts: TimeInterval = 600
    struct Ask: Codable { var v = 1; var promise: String, name: String, kind: String
        /// A new device asks a few times at once, so that several of the student's devices can answer it, each with digits of its own. What belongs together has the same group. Only for showing: nothing is believed because of it.
        var group: String? }
    struct Offer: Codable { var ring: String, device: String, name: String, kind: String, key: String, nonce: String }
    struct Open: Codable { var to: String, device: String, still: String, key: String, nonce: String }
    struct Give: Codable { var id: String, made: Double, epoch: Int, master: String, lock: String, wrap: String, peers: [DeviceRing.Peer] }
    static func name(_ n: String, _ what: String) -> String { "j-\(n)-\(what)" }
    /// Every part with its length in front, so that no two lists of parts read the same.
    static func sum(_ parts: [String]) -> Data { var d = Data(); for p in parts { let b = Data(p.utf8); withUnsafeBytes(of: UInt32(b.count).bigEndian) { d.append(contentsOf: $0) }; d.append(b) }; return Data(SHA256.hash(data: d)) }
    static func promise(_ n: String, _ a: (name: String, kind: String), _ o: Open) -> String { NexusAccount.b64(sum(["nexus-ring ask", n, a.name, a.kind, o.device, o.still, o.key, o.nonce])) }
    /// Everything both have said, as one number.
    static func talk(_ n: String, _ a: Ask, _ f: Offer, _ o: Open) -> Data { sum(["nexus-ring 1", n, a.promise, a.name, a.kind, f.ring, f.device, f.name, f.kind, f.key, f.nonce, o.device, o.still, o.key, o.nonce]) }
    static func digits(_ talk: Data) -> String { let h = SHA256.hash(data: Data("number".utf8) + talk), v = h.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }; let s = String(format: "%06d", Int(v % 1_000_000)); return s.prefix(3) + " " + s.suffix(3) }
    static func lock(_ secret: Data, _ theirs: String, _ talk: Data) -> SymmetricKey? { RingBox.meet(secret, theirs).map { HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: $0), salt: talk, info: Data("nexus-ring|give".utf8), outputByteCount: 32) } }
    static func get<T: Decodable>(_ t: SyncTransport, _ name: String, _ names: Set<String>) async -> T? { guard names.contains(name), let d = try? await t.read(name), d.count < DeviceRing.most else { return nil }; return try? JSONDecoder().decode(T.self, from: d) }
    static func clear(_ n: String, _ t: SyncTransport) async { for w in ["ask", "offer", "open", "give", "no"] { try? await t.remove(name(n, w)) } }

    public enum Step: Equatable, Sendable {
        /// The other one has not answered yet.
        case waiting
        /// Show these digits, and which device they have to be compared with.
        case compare(String, with: String)
        /// This side said yes; the other has not yet.
        case agreed(String, with: String)
        /// One side said that the numbers differ, or stopped.
        case refused
        /// Another device of the student's is answering this one.
        case elsewhere
        case over
    }
}

/// The device that wants in. It lives in memory only: closing the app ends it, and nothing of it is worth keeping.
public struct RingGuest: Sendable {
    /// Tells this question from any other.
    let n = RingBox.random(16)
    private let once = RingBox.secret(), still = RingBox.secret(), nonce = RingBox.random(32), device = RingBox.random(6), name: String, kind: String, began: Date
    private var hasAsked = false, hasOpened = false, agreed = false, offer: RingMeeting.Offer?, group: String?
    public init(name: String, kind: String, group: String? = nil, now: Date = Date()) { self.name = Device.tidy(name); self.kind = kind; self.group = group; began = now }
    private var open: RingMeeting.Open { .init(to: offer.map { NexusAccount.b64(RingMeeting.sum([$0.device, $0.key, $0.nonce])) } ?? "", device: device, still: RingBox.pub(still), key: RingBox.pub(once), nonce: nonce) }
    private var ask: RingMeeting.Ask { .init(promise: RingMeeting.promise(n, (name, kind), open), name: name, kind: kind, group: group) }
    private var talk: Data? { offer.map { RingMeeting.talk(n, ask, $0, open) } }
    /// The student has compared the digits here.
    public mutating func agree() { if offer != nil { agreed = true } }
    /// One look. The ring is there once both have said yes.
    public mutating func step(_ t: SyncTransport, seen: [String]? = nil, now: Date = Date()) async throws -> (step: RingMeeting.Step, ring: DeviceRing?) {
        guard now.timeIntervalSince(began) < RingMeeting.lasts, now > began.addingTimeInterval(-60) else { await stop(t); return (.over, nil) }
        if !hasAsked { try await t.write(RingMeeting.name(n, "ask"), JSONEncoder().encode(ask)); hasAsked = true; return (.waiting, nil) }
        let names: Set<String>; if let seen { names = Set(seen) } else { names = Set(try await t.names()) }; if names.contains(RingMeeting.name(n, "no")) { await RingMeeting.clear(n, t); return (.refused, nil) }
        if offer == nil {
            guard let o: RingMeeting.Offer = await RingMeeting.get(t, RingMeeting.name(n, "offer"), names), RingBox.isKey(o.key), DeviceRing.isID(o.ring), RingBox.isDevice(o.device) else { return (.waiting, nil) }
            offer = o             // the first answer is the one that counts; what is written there later is not looked at
        }
        guard let o = offer, let talk else { return (.waiting, nil) }
        if !hasOpened { try await t.write(RingMeeting.name(n, "open"), JSONEncoder().encode(open)); hasOpened = true }
        let digits = RingMeeting.digits(talk), who = Device.tidy(o.name); guard agreed else { return (.compare(digits, with: who), nil) }
        guard names.contains(RingMeeting.name(n, "give")) else { return (.agreed(digits, with: who), nil) }
        let raw = try await t.read(RingMeeting.name(n, "give"))
        guard raw.count < DeviceRing.most, let k = RingMeeting.lock(once, o.key, talk), let b = try? AES.GCM.SealedBox(combined: raw), let d = try? AES.GCM.open(b, using: k, authenticating: talk), let g = try? JSONDecoder().decode(RingMeeting.Give.self, from: d), g.id == o.ring, let m = NexusAccount.unb64(g.master), m.count == 32 else { await stop(t); return (.refused, nil) }
        let r = DeviceRing(id: g.id, device: device, epoch: g.epoch, name: name, kind: kind, made: g.made, master: m, lock: g.lock, wrap: g.wrap, peers: g.peers, secret: still)
        try await r.sayHello(t, now: now); await RingMeeting.clear(n, t)
        guard try await r.counts(t) else { try? await r.leave(t); return (.over, nil) }        // the keys changed while the student compared: these open nothing any more, so it is asked again
        return (.agreed(digits, with: who), r)
    }
    /// The numbers differ, or the student gave up.
    public func stop(_ t: SyncTransport) async { if hasAsked { if offer != nil { try? await t.write(RingMeeting.name(n, "no"), Data("{}".utf8)) }; for w in ["ask", "offer", "open", "give"] { try? await t.remove(RingMeeting.name(n, w)) } } }
}

/// What a member keeps while somebody asks to be let in. Nobody is given anything before the student said yes here.
public struct RingHost: Sendable {
    public struct Caller: Equatable, Identifiable, Sendable { public var id: String, name: String, kind: String; var seen: Date, group: String }
    public private(set) var callers: [Caller] = []
    private var asks: [String: RingMeeting.Ask] = [:], current: String?, once = Data(), offer: RingMeeting.Offer?, open: RingMeeting.Open?, agreed = false, done: Set<String> = []
    public init() {}
    /// Whether somebody is being answered right now.
    public var isBusy: Bool { current != nil }
    /// Who asks. What is older than it may be is cleared away.
    public mutating func look(_ t: SyncTransport, _ names: [String], now: Date = Date()) async {
        let asked = names.filter { $0.hasPrefix("j-") && $0.hasSuffix("-ask") }.map { String($0.dropFirst(2).dropLast(4)) }.filter(DeviceRing.isID)
        for n in asked.prefix(12) where asks[n] == nil && !done.contains(n) {
            guard let a: RingMeeting.Ask = await RingMeeting.get(t, RingMeeting.name(n, "ask"), Set(names)), a.v == 1 else { continue }
            asks[n] = a; callers.append(Caller(id: n, name: Device.tidy(a.name), kind: String(a.kind.prefix(20)), seen: now, group: a.group.flatMap { DeviceRing.isID($0) ? $0 : nil } ?? n))
        }
        for c in callers where now.timeIntervalSince(c.seen) >= RingMeeting.lasts { done.insert(c.id); await RingMeeting.clear(c.id, t) }
        callers.removeAll { done.contains($0.id) || !asked.contains($0.id) && $0.id != current }
        let all = Set(names); if current == nil { callers.removeAll { all.contains(RingMeeting.name($0.id, "offer")) } }       // another device answers it
    }
    /// The same device asks anew, because Nexus was closed there and opened again: what is being answered here is nobody's any more.
    var isOutdated: Bool { guard let c = callers.first(where: { $0.id == current }), !agreed else { return false }; return callers.contains { $0.group != c.group && $0.name == c.name && $0.kind == c.kind && $0.seen > c.seen } }
    /// Gives it a key for this once, so that the digits can be worked out. Nothing of the ring is given before `agree`.
    public mutating func answer(_ id: String, as ring: DeviceRing, _ t: SyncTransport) async throws {
        guard asks[id] != nil, current == nil else { return }; once = RingBox.secret(); let o = RingMeeting.Offer(ring: ring.id, device: ring.device, name: ring.name, kind: ring.kind, key: RingBox.pub(once), nonce: RingBox.random(32))
        try await t.write(RingMeeting.name(id, "offer"), JSONEncoder().encode(o)); current = id; offer = o; open = nil; agreed = false
    }
    public mutating func agree() { if open != nil { agreed = true } }
    /// One look at the one that is being answered. Once the student has said yes, it is given the keys: then `.agreed`, and this is over.
    public mutating func step(as ring: DeviceRing, _ t: SyncTransport, seen: [String]? = nil, now: Date = Date()) async throws -> RingMeeting.Step {
        guard let n = current, let a = asks[n], let o = offer else { return .over }
        let names: Set<String>; if let seen { names = Set(seen) } else { names = Set(try await t.names()) }; if names.contains(RingMeeting.name(n, "no")) { await end(t); return .refused }
        if open == nil, !names.contains(RingMeeting.name(n, "ask")), !names.contains(RingMeeting.name(n, "open")) { await end(t); return .over }       // it has gone, or another device let it in
        if let c = callers.first(where: { $0.id == n }), now.timeIntervalSince(c.seen) >= RingMeeting.lasts { await stop(t); return .over }
        if open == nil {
            guard let p: RingMeeting.Open = await RingMeeting.get(t, RingMeeting.name(n, "open"), names) else { return .waiting }
            guard p.to == NexusAccount.b64(RingMeeting.sum([o.device, o.key, o.nonce])) else { let was = n; forget(); done.insert(was); return .elsewhere }
            // It has to be what was promised before this device had said anything.
            guard RingBox.isKey(p.key), RingBox.isKey(p.still), RingBox.isDevice(p.device), RingMeeting.promise(n, (a.name, a.kind), p) == a.promise else { await stop(t); return .refused }
            open = p
        }
        let p = open!, talk = RingMeeting.talk(n, a, o, p), digits = RingMeeting.digits(talk), who = Device.tidy(a.name); guard agreed else { return .compare(digits, with: who) }
        guard let k = RingMeeting.lock(once, p.key, talk) else { await stop(t); return .refused }
        let g = RingMeeting.Give(id: ring.id, made: ring.made, epoch: ring.epoch, master: NexusAccount.b64(ring.master), lock: ring.lock, wrap: ring.wrap, peers: ring.peers + [ring.me])
        try await t.write(RingMeeting.name(n, "give"), AES.GCM.seal(JSONEncoder().encode(g), using: k, authenticating: talk).combined!); await ring.vouch(for: DeviceRing.Peer(id: p.device, name: who, kind: String(a.kind.prefix(20)), key: p.still), t); done.insert(n); forget(); return .agreed(digits, with: who)
    }
    /// The numbers differ, or the student gave up.
    public mutating func stop(_ t: SyncTransport) async { guard let n = current else { return }; try? await t.write(RingMeeting.name(n, "no"), Data("{}".utf8)); done.insert(n); forget() }
    /// Not one of the student's.
    public mutating func refuse(_ id: String, _ t: SyncTransport) async { try? await t.write(RingMeeting.name(id, "no"), Data("{}".utf8)); done.insert(id); callers.removeAll { $0.id == id } }
    private mutating func end(_ t: SyncTransport) async { if let n = current { await RingMeeting.clear(n, t); done.insert(n) }; forget() }
    private mutating func forget() { if let n = current { callers.removeAll { $0.id == n }; asks[n] = nil }; current = nil; offer = nil; open = nil; agreed = false; once = Data() }
}
