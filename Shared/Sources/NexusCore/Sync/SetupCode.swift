import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// "Set Up an iPhone": what one device shows as a square code and another reads. It says which school and which Schoology account, and carries a
/// secret that works once. The key the devices share is **not** in it: it is handed over through the shared folder, only to the device that answers with
/// this secret, and only while the device that showed the code still remembers it (`Joining`). So a picture of an old code opens nothing.
/// No password, cookie or sign-in of any kind is in it. It is plain text, not a link, so that no other app can be opened with it.
public struct SetupCode: Codable, Equatable, Sendable {
    public static let lasts: TimeInterval = 600
    public var id: UUID, account: SyncAccount, school: String, secret: Data, folder: String?, until: Date
    /// Where the folder is, when the device that shows the code keeps it itself: it follows the code, and an older Nexus says the code is damaged.
    public var place: SyncServer?
    private static let at = "NEXUS-AT:"
    /// `h`: only machine and port of each address, when all are `http://machine:port/user/`: the picture of a shorter code is easier for a camera.
    private struct There: Codable {
        var a: String?, h: [String]?, u: String, p: String
        init(_ s: SyncServer) {
            u = s.user; p = s.password; let end = "/\(s.user)/", short = s.addresses.compactMap { $0.hasPrefix("http://") && $0.hasSuffix(end) ? String($0.dropFirst(7).dropLast(end.count)) : nil }
            if short.count == s.addresses.count, short.count > 1 { h = short } else { a = s.address }
        }
        var server: SyncServer? { try? SyncServer(address: a ?? (h ?? []).map { "http://\($0)/\(u)/" }.joined(separator: " "), user: u, password: p) }
    }

    public enum Problem: Error, Equatable {
        case notOne, damaged, newer, older, expired, used
        public var text: String {
            switch self {
            case .notOne: "That isn’t a Nexus setup code."
            case .damaged: "That code is incomplete. Copy or scan all of it."
            case .newer: "That code is from a newer Nexus. Update this one."
            case .older: "That code is from an older Nexus. Update it on the other device."
            case .expired: "That code has expired. Show a new one on your other device."
            case .used: "That code was used already. Show a new one on your other device."
            }
        }
    }
    private struct Body: Codable { var i: UUID, h: String, u: String, n: String, s: Data, f: String?, t: Int }
    private static let mark = "NEXUS-SETUP:", version = 2

    public init(account: SyncAccount, school: String, folder: String?, now: Date = Date()) {
        id = UUID(); self.account = account; self.school = String(school.prefix(80)); secret = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        self.folder = folder.map { String($0.prefix(80)) }; until = Date(timeIntervalSince1970: (now.timeIntervalSince1970 + Self.lasts).rounded())
    }
    private static func check(_ s: some StringProtocol) -> String { SHA256.hash(data: Data(s.utf8)).prefix(5).map { String(format: "%02X", $0) }.joined() }
    private static func packed(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    private static func open(_ t: some StringProtocol) -> Data? { var b = t.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while b.count % 4 != 0 { b += "=" }; return Data(base64Encoded: b) }
    public var text: String {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        let b = (try? e.encode(Body(i: id, h: account.host, u: account.userId, n: school, s: secret, f: folder, t: Int(until.timeIntervalSince1970)))) ?? Data()
        let t = Self.packed(b)
        return "\(Self.mark)\(Self.version):\(t):\(Self.check(t))" + (place.map { " " + Self.at + Self.packed((try? e.encode(There($0))) ?? Data()) } ?? "")
    }
    /// `used`: the codes this device has taken already.
    public init(text: String, used: Set<UUID> = [], now: Date = Date()) throws {
        let whole = text.filter { !$0.isWhitespace }, cut = whole.range(of: Self.at), t = String(whole[..<(cut?.lowerBound ?? whole.endIndex)]); guard t.hasPrefix(Self.mark), t.utf8.count < 4_000 else { throw Problem.notOne }
        let parts = t.dropFirst(Self.mark.count).split(separator: ":", omittingEmptySubsequences: false)
        guard let v = parts.first.flatMap({ Int($0) }), v > 0 else { throw Problem.damaged }; guard v == Self.version else { throw v > Self.version ? Problem.newer : .older }
        guard parts.count == 3, Self.check(parts[1]) == parts[2] else { throw Problem.damaged }
        guard let d = Self.open(parts[1]), let x = try? JSONDecoder().decode(Body.self, from: d) else { throw Problem.damaged }
        let a = SyncAccount(host: x.h, userId: x.u); guard a.isValid, School.host(typed: a.host) == a.host, x.n.count <= 80, (x.f?.count ?? 0) <= 80, x.s.count == 32 else { throw Problem.damaged }
        id = x.i; account = a; school = x.n; secret = x.s; folder = x.f; until = Date(timeIntervalSince1970: TimeInterval(x.t))
        if let cut { guard whole.utf8.count < 6_000, let p = Self.open(whole[cut.upperBound...]).flatMap({ try? JSONDecoder().decode(There.self, from: $0) }), let s = p.server else { throw Problem.damaged }; place = s }
        // A code cannot give itself a longer life than one is given; two minutes are allowed for clocks that differ.
        guard until > now.addingTimeInterval(-120), until < now.addingTimeInterval(Self.lasts + 120) else { throw Problem.expired }
        guard !used.contains(id) else { throw Problem.used }
    }
}
