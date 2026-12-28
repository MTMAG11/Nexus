import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// How a new device gets the key the student's devices share. Both sides leave one small sealed file in the shared folder:
///
///     new device   j-<code>   its one-time public key and name, sealed with the code's secret
///     this device  a-<code>   the shared key, sealed for that public key and that secret together
///
/// Someone who only saw the code cannot open the answer, since it is sealed for the new device's own private key, which never leaves it. Someone who
/// only has the folder cannot ask, since asking needs the code's secret. The device that showed the code keeps that secret in memory only, answers one
/// asker, and forgets it: that is what makes a code expire, whatever a copy of it says about itself.
public struct JoinOffer: Sendable {
    /// Signing in on the phone and iCloud both take their time, so an answer is still given a while after the code stopped being shown.
    public static let answers: TimeInterval = 1800
    public let code: SetupCode
    /// Who took it. Set before the key is written, so that a second asker never gets one.
    public fileprivate(set) var joined: Device?
    fileprivate var asker: Data?
    fileprivate let ends: Date
    public init(_ code: SetupCode, now: Date = Date()) { self.code = code; ends = now.addingTimeInterval(Self.answers) }
    public func isOpen(_ now: Date = Date()) -> Bool { now < ends && now > ends.addingTimeInterval(-Self.answers - 120) }
}

/// Another device of the student's, as it named itself.
public struct Device: Codable, Equatable, Hashable, Sendable {
    public var replica: String, name: String
    public init(replica: String, name: String) { self.replica = replica; self.name = Self.tidy(name) }
    static func tidy(_ n: String) -> String { String(n.unicodeScalars.filter { $0.value >= 32 && $0.value != 127 }.map(Character.init).prefix(60)).trimmingCharacters(in: .whitespaces) }
}

/// A question that waits for its answer. It holds a private key, so it belongs in the keychain, and goes when it is answered.
public struct JoinRequest: Codable, Equatable, Sendable {
    public var code: SetupCode, me: Device, asked: Date
    var secret: Data
    public init(_ code: SetupCode, me: Device, now: Date = Date()) { self.code = code; self.me = me; asked = now; secret = Curve25519.KeyAgreement.PrivateKey().rawRepresentation }
    public func isOver(_ now: Date = Date()) -> Bool { now > code.until.addingTimeInterval(JoinOffer.answers) || now < asked.addingTimeInterval(-86_400) }
    public var text: String { ((try? JSONEncoder().encode(self)) ?? Data()).base64EncodedString() }
    public init?(text: String) { guard let d = Data(base64Encoded: text), let r = try? JSONDecoder().decode(Self.self, from: d) else { return nil }; self = r }
}

public enum Joining {
    public static let suffix = ".nexus-join"
    static let magic = Data("NXJ2".utf8), most = 4_000
    private struct Ask: Codable { var key: Data; var device: Device }
    private struct Answer: Codable { var key: Data; var from: Device }
    static func askName(_ c: SetupCode) -> String { "j-" + c.id.uuidString.lowercased() + suffix }
    static func answerName(_ c: SetupCode) -> String { "a-" + c.id.uuidString.lowercased() + suffix }
    private static func bound(_ c: SetupCode, _ what: String) -> Data { Data("nexus-join|\(what)|\(c.account.scope)|\(c.id.uuidString)".utf8) }
    private static func derive(_ material: Data, _ c: SetupCode, _ what: String) -> SymmetricKey { HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: material), salt: Data(c.id.uuidString.utf8), info: bound(c, what), outputByteCount: 32) }
    /// The code's secret and the two one-time keys together: neither the code nor the folder alone gives it.
    private static func meet(_ mine: Curve25519.KeyAgreement.PrivateKey, _ theirs: Data, _ c: SetupCode) throws -> SymmetricKey {
        let shared = try mine.sharedSecretFromKeyAgreement(with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: theirs))
        return derive(shared.withUnsafeBytes { Data($0) } + c.secret, c, "answer")
    }
    private static func seal(_ d: Data, _ k: SymmetricKey, _ c: SetupCode, _ what: String) throws -> Data {
        guard let b = try AES.GCM.seal(d, using: k, authenticating: bound(c, what)).combined else { throw StoreError("The code could not be answered.") }; return b
    }
    private static func open(_ d: Data, _ k: SymmetricKey, _ c: SetupCode, _ what: String) -> Data? { (try? AES.GCM.SealedBox(combined: d)).flatMap { try? AES.GCM.open($0, using: k, authenticating: bound(c, what)) } }

    // MARK: The new device

    public static func ask(_ r: JoinRequest, via t: SyncTransport) async throws {
        let mine = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: r.secret)
        let d = try JSONEncoder().encode(Ask(key: mine.publicKey.rawRepresentation, device: r.me))
        try await t.write(askName(r.code), magic + seal(d, derive(r.code.secret, r.code, "ask"), r.code, "ask"))
    }
    public enum Reply: Equatable, Sendable {
        case waiting
        case key(PairingKey, from: Device)
        /// There is an answer, and it was sealed for somebody else: another device used this code first.
        case taken
    }
    /// Asks again when the question is not there any more, or never got there.
    public static func look(_ r: JoinRequest, via t: SyncTransport) async throws -> Reply {
        let names = try await t.names()
        guard names.contains(answerName(r.code)) else { if !names.contains(askName(r.code)) { try await ask(r, via: t) }; return .waiting }
        guard let raw = try? await t.read(answerName(r.code)), raw.count > magic.count + 32 else { return .waiting }      // still arriving
        guard raw.count < most, raw.prefix(magic.count) == magic else { return .waiting }
        let theirs = Data(raw.dropFirst(magic.count).prefix(32)), box = Data(raw.dropFirst(magic.count + 32))
        guard let k = try? meet(.init(rawRepresentation: r.secret), theirs, r.code), let d = open(box, k, r.code, "answer"), let a = try? JSONDecoder().decode(Answer.self, from: d), let key = PairingKey(bytes: a.key) else {
            // Files arrive whole, so one that cannot be opened is not for this device.
            return .taken
        }
        try? await t.remove(askName(r.code)); try? await t.remove(answerName(r.code))
        return .key(key, from: Device(replica: a.from.replica, name: a.from.name))
    }

    // MARK: The device that showed the code

    /// Answers whoever asked with one of these codes, and lets go of codes that are over. Returns the devices that were given the key just now.
    @CoreActor public static func answer(_ offers: inout [JoinOffer], with key: PairingKey, as me: Device, via t: SyncTransport, now: Date = Date()) async throws -> [Device] {
        offers.removeAll { !$0.isOpen(now) }
        guard offers.contains(where: { $0.joined == nil }) else { return [] }
        let names = Set(try await t.names()); var new: [Device] = []
        for i in offers.indices where offers[i].joined == nil {
            let c = offers[i].code
            guard names.contains(askName(c)), let raw = try? await t.read(askName(c)), raw.count < most, raw.prefix(magic.count) == magic,
                  let d = open(Data(raw.dropFirst(magic.count)), derive(c.secret, c, "ask"), c, "ask"), let a = try? JSONDecoder().decode(Ask.self, from: d), SharedSync.isReplica(a.device.replica), a.device.replica != me.replica else { continue }
            // The first to ask is the only one, also when writing the answer fails and is tried again.
            if let first = offers[i].asker, first != a.key { continue }
            offers[i].asker = a.key
            let mine = Curve25519.KeyAgreement.PrivateKey(), k = try meet(mine, a.key, c)
            let box = try seal(try JSONEncoder().encode(Answer(key: key.bytes, from: me)), k, c, "answer")
            try await t.write(answerName(c), magic + mine.publicKey.rawRepresentation + box)
            let who = Device(replica: a.device.replica, name: a.device.name); offers[i].joined = who; new.append(who)
        }
        return new
    }
}
