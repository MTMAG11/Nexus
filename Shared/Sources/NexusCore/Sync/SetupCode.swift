import Foundation
import CryptoKit

/// "Set up on iPhone": what a Mac shows as a square code and a phone reads. It says which school and which Schoology account, and carries the
/// pairing key, so the phone can join the exchange once the student has signed in there as that same account. No password, cookie or sign-in of any
/// kind is in it, and it alone opens nothing: the shared files are in a folder only the student's devices see.
///
/// It is good for ten minutes and once per phone. It is plain text, not a link, so that no other app can be opened with the key in it.
public struct SetupCode: Equatable, Sendable {
    public static let lasts: TimeInterval = 600
    public var id: UUID, account: SyncAccount, school: String, key: PairingKey?, folder: String?, until: Date

    public enum Problem: Error, Equatable {
        case notOne, damaged, newer, expired, used
        public var text: String {
            switch self {
            case .notOne: "That isn’t a Nexus setup code."
            case .damaged: "That code is incomplete. Copy or scan all of it."
            case .newer: "That code is from a newer Nexus. Update this one."
            case .expired: "That code has expired. Show a new one on your Mac."
            case .used: "That code was used already. Show a new one on your Mac."
            }
        }
    }
    private struct Body: Codable { var i: UUID, h: String, u: String, n: String, k: Data?, f: String?, t: Int }
    private static let mark = "NEXUS-SETUP:"

    public init(account: SyncAccount, school: String, key: PairingKey?, folder: String?, now: Date = Date()) {
        id = UUID(); self.account = account; self.school = String(school.prefix(80)); self.key = key; self.folder = folder.map { String($0.prefix(80)) }; until = Date(timeIntervalSince1970: (now.timeIntervalSince1970 + Self.lasts).rounded())
    }
    private static func check(_ s: some StringProtocol) -> String { SHA256.hash(data: Data(s.utf8)).prefix(5).map { String(format: "%02X", $0) }.joined() }
    public var text: String {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        let b = (try? e.encode(Body(i: id, h: account.host, u: account.userId, n: school, k: key?.bytes, f: folder, t: Int(until.timeIntervalSince1970)))) ?? Data()
        let t = b.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "\(Self.mark)1:\(t):\(Self.check(t))"
    }
    /// `used`: the codes this phone has taken already.
    public init(text: String, used: Set<UUID> = [], now: Date = Date()) throws {
        let t = text.filter { !$0.isWhitespace }; guard t.hasPrefix(Self.mark), t.utf8.count < 4_000 else { throw Problem.notOne }
        let parts = t.dropFirst(Self.mark.count).split(separator: ":", omittingEmptySubsequences: false)
        guard let v = parts.first.flatMap({ Int($0) }) else { throw Problem.damaged }; guard v == 1 else { throw v > 1 ? Problem.newer : .damaged }
        guard parts.count == 3, Self.check(parts[1]) == parts[2] else { throw Problem.damaged }
        var b = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let x = try? JSONDecoder().decode(Body.self, from: d) else { throw Problem.damaged }
        let a = SyncAccount(host: x.h, userId: x.u); guard a.isValid, School.host(typed: a.host) == a.host, x.n.count <= 80, (x.f?.count ?? 0) <= 80 else { throw Problem.damaged }
        if let k = x.k { guard let p = PairingKey(bytes: k) else { throw Problem.damaged }; key = p }
        id = x.i; account = a; school = x.n; folder = x.f; until = Date(timeIntervalSince1970: TimeInterval(x.t))
        // A code cannot give itself a longer life than one is given; two minutes are allowed for clocks that differ.
        guard until > now.addingTimeInterval(-120), until < now.addingTimeInterval(Self.lasts + 120) else { throw Problem.expired }
        guard !used.contains(id) else { throw Problem.used }
    }
}
