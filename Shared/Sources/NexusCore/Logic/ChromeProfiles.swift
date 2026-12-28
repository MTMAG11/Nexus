#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// Which Google Chrome profile Nexus Desk opens web links in. Only the profile list Chrome keeps in its "Local State" file is read
/// (folder, shown name, and a fingerprint of the signed-in account so the same profile can be recognised). No cookies, history,
/// passwords or tokens are opened.
public struct ChromeProfile: Equatable, Identifiable, Sendable {
    public var directory: String
    public var name: String
    /// Tells two profiles with the same name apart in a list.
    public var detail: String?
    /// A hash of Chrome's account id for the profile, when it is signed in.
    public var account: String?
    public var id: String { directory }

    public init(directory: String, name: String, detail: String? = nil, account: String? = nil) {
        self.directory = directory; self.name = name; self.detail = detail; self.account = account
    }
    public var title: String { detail.map { "\(name) (\($0))" } ?? name }
}

/// What is remembered between launches.
public struct ChromeSelection: Equatable, Sendable {
    public var directory: String
    public var name: String
    public var account: String?
    public init(directory: String, name: String, account: String?) { self.directory = directory; self.name = name; self.account = account }
    public init(_ profile: ChromeProfile) { self.init(directory: profile.directory, name: profile.name, account: profile.account) }
}

public enum ChromeProfiles {
    public enum Resolution: Equatable, Sendable {
        case ready(ChromeProfile)
        /// No profile is in that folder any more.
        case missing
        /// The folder now holds a profile that cannot be shown to be the chosen one.
        case changed(ChromeProfile)
    }

    public static func parse(localState: Data) -> [ChromeProfile] {
        guard let root = try? JSONSerialization.jsonObject(with: localState) as? [String: Any],
              let cache = (root["profile"] as? [String: Any])?["info_cache"] as? [String: Any] else { return [] }
        var list: [ChromeProfile] = cache.compactMap { directory, value in
            guard isSafe(directory), let info = value as? [String: Any], info["is_ephemeral"] as? Bool != true,
                  let name = info["name"] as? String, !name.isEmpty else { return nil }
            let gaia = info["gaia_id"] as? String ?? ""
            return ChromeProfile(directory: directory, name: name, detail: info["gaia_name"] as? String,
                                 account: gaia.isEmpty ? nil : SHA256.hash(data: Data(gaia.utf8)).map { String(format: "%02x", $0) }.joined())
        }
        // A second line only where it is needed: two profiles that would otherwise read the same.
        let counts = Dictionary(list.map { ($0.name, 1) }, uniquingKeysWith: +)
        for i in list.indices {
            let other = list[i].detail.flatMap { $0.isEmpty ? nil : $0 }
            list[i].detail = counts[list[i].name]! > 1 ? (other ?? list[i].directory) : nil
        }
        return list.sorted { ($0.name.lowercased(), $0.directory) < ($1.name.lowercased(), $1.directory) }
    }

    /// Chrome creates a new, empty profile for a folder name it does not know, so only listed folders are ever passed to it.
    static func isSafe(_ directory: String) -> Bool {
        !directory.isEmpty && !directory.hasPrefix("-") && !directory.hasPrefix(".") && !directory.contains("/")
            && directory != "Guest Profile" && directory != "System Profile"
    }

    public static func resolve(_ selection: ChromeSelection, in profiles: [ChromeProfile]) -> Resolution {
        guard let found = profiles.first(where: { $0.directory == selection.directory }) else { return .missing }
        // A signed-in profile is recognised by its account whatever it is called; otherwise only by its name.
        let same = selection.account.map { $0 == found.account } ?? (found.name == selection.name)
        return same ? .ready(found) : .changed(found)
    }

    /// Only web addresses are routed; mail and file links keep going where the Mac sends them.
    public static func routes(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme?.lowercased() ?? "") }

    public static func arguments(directory: String, url: URL, userDataDirectory: String? = nil) -> [String] {
        (userDataDirectory.map { ["--user-data-dir=\($0)"] } ?? []) + ["--profile-directory=\(directory)", url.absoluteString]
    }
}
