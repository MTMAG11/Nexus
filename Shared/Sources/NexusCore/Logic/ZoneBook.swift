import Foundation

/// A place whose clock a school can follow. The extension's copy of these rules is NexusExtension/src/core/zones.js; Contracts/time-zone-vectors.json is run by both.
/// The list has names only. What a clock shows, and when it changes for summer, is always asked of the system for the moment in question.
public struct ZonePlace: Identifiable, Equatable, Sendable {
    public var id: String, city: String, country: String, name: String
    /// Standard time first, then summer time where there is one.
    public var abbreviations: [String]
    public var words: [String]
    public var zone: TimeZone { TimeZone(identifier: id) ?? .gmt }
    public func offset(_ now: Date) -> Int { zone.secondsFromGMT(for: now) }
    /// "GMT−8", "GMT+5:30".
    public func offsetText(_ now: Date) -> String { ZoneBook.text(offset(now)) }
    /// "PST" in winter and "PDT" in summer.
    public func abbreviation(_ now: Date) -> String? {
        guard abbreviations.count == 2 else { return abbreviations.first }
        return offset(now) == ZoneBook.yearly(zone, now).max() ? abbreviations[1] : abbreviations[0]
    }
    /// Under the city: "Pacific Time (PST) · United States".
    public func detail(_ now: Date) -> String {
        let a = abbreviation(now); return [name.isEmpty ? a ?? "" : a.map { "\(name) (\($0))" } ?? name, country].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    /// For one line: "Los Angeles, PST".
    public func short(_ now: Date) -> String { id.hasPrefix("Etc/") ? city : "\(city), \(abbreviation(now) ?? offsetText(now))" }
}

public enum ZoneBook {
    public static let all: [ZonePlace] = ZoneTable.rows.split(separator: "\n").compactMap { l in
        let c = l.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard c.count == 6, TimeZone(identifier: c[0]) != nil else { return nil }
        return ZonePlace(id: c[0], city: c[1], country: c[2], name: c[3], abbreviations: c[4].split(separator: " ").map(String.init), words: c[5].isEmpty ? [] : c[5].components(separatedBy: ", "))
    }
    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    private static let old = Dictionary(ZoneTable.old.split(separator: "\n").map { let p = $0.split(separator: ">").map(String.init); return (p[0], p[1]) }, uniquingKeysWith: { a, _ in a })

    /// The place of a stored name, also an old name (Asia/Calcutta) or a fixed offset (Etc/GMT+8).
    public static func find(_ id: String?) -> ZonePlace? {
        guard let id, let z = TimeZone(identifier: id) else { return nil }
        if let p = byID[id] ?? old[id].flatMap({ byID[$0] }) { return p }
        if id.hasPrefix("Etc/") || ["GMT", "UTC"].contains(id) { return fixed(id, z.secondsFromGMT(for: Date(timeIntervalSince1970: 0))) }
        return ZonePlace(id: id, city: id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id, country: "", name: "", abbreviations: [], words: [])
    }
    /// The first to offer: what fits this student, then where most people look.
    public static func suggested(_ first: [String?]) -> [ZonePlace] {
        var seen = Set<String>(); return (first.map(find) + all.prefix(13).map { $0 }).compactMap { $0 }.filter { seen.insert($0.id).inserted }
    }

    /// Cities, states, countries, "PST", "pacific", "GMT-8", "+5:30". The best answer first; equally good ones in the list's order.
    public static func search(_ query: String, now: Date) -> [ZonePlace] {
        let q = fold(query); guard !q.isEmpty else { return [] }
        if let o = offset(q) {
            let ranked = all.compactMap { p -> (Int, ZonePlace)? in p.offset(now) == o ? (0, p) : yearly(p.zone, now).contains(o) ? (1, p) : nil }
            return sorted(ranked) + (fixedID(o).map { [fixed($0, o)] } ?? [])
        }
        let zero = q == "utc" || q == "gmt" ? [fixed("Etc/UTC", 0)] : []
        return zero + sorted(all.compactMap { p in rank(p, q).map { ($0, p) } })
    }
    private static func sorted(_ l: [(Int, ZonePlace)]) -> [ZonePlace] { l.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.map(\.element.1) }
    private static func rank(_ p: ZonePlace, _ q: String) -> Int? {
        let city = fold(p.city), words = p.words.map(fold), abbreviations = p.abbreviations.map(fold), names = [fold(p.country), fold(p.name)]
        if abbreviations.contains(q) || city == q { return 0 }
        if city.hasPrefix(q) || words.contains(q) { return 1 }
        if words.contains(where: { $0.hasPrefix(q) }) { return 2 }
        if (names + abbreviations).contains(where: { $0.hasPrefix(q) }) { return 3 }
        let parts = ([city, fold(p.id)] + words + names + abbreviations + ["standard daylight summer time zone"]).joined(separator: " ").split(separator: " ")
        return q.split(separator: " ").allSatisfy { t in parts.contains { $0.hasPrefix(t) } } ? 4 : nil
    }
    static func fold(_ s: String) -> String {
        let s = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
        return s.map { "_/,().".contains($0) ? " " : $0 == "’" || $0 == "'" ? "" : String($0) }.joined().split(separator: " ").joined(separator: " ")
    }
    /// "gmt-8", "utc +5:30", "+0530", "-3". Nil for anything that is not an offset a clock can have.
    static func offset(_ q: String) -> Int? {
        guard let m = q.wholeMatch(of: #/(?:gmt|utc)? ?([+-]) ?(\d{1,2})(?::?(\d{2}))?/#), let h = Int(m.2), case let min = m.3.flatMap({ Int($0) }) ?? 0, h <= 14, min < 60 else { return nil }
        return (h * 3600 + min * 60) * (m.1 == "-" ? -1 : 1)
    }
    static func text(_ seconds: Int) -> String {
        guard seconds != 0 else { return "GMT" }
        let m = abs(seconds) / 60; return "GMT" + (seconds < 0 ? "−" : "+") + "\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60))
    }
    /// The offsets of the year around `now`: two where the clock changes for summer.
    static func yearly(_ z: TimeZone, _ now: Date) -> [Int] { [0, 91, 182, 273].map { z.secondsFromGMT(for: now.addingTimeInterval(Double($0) * 86_400)) } }
    /// The time zone database counts these the other way round: Etc/GMT+8 is eight hours behind.
    private static func fixedID(_ o: Int) -> String? { o == 0 ? "Etc/UTC" : o % 3600 == 0 && (-12...14).contains(o / 3600) ? "Etc/GMT\(o < 0 ? "+" : "-")\(abs(o) / 3600)" : nil }
    private static func fixed(_ id: String, _ o: Int) -> ZonePlace { ZonePlace(id: id, city: o == 0 ? "UTC" : text(o), country: "", name: "All year, no summer time", abbreviations: [], words: []) }
}
