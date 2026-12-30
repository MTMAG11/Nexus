import Foundation

/// A world is more than colours: the family of pictures its courses wear. The same tables and the same rule as the extension's
/// `worlds.js`; both run the examples in `Contracts/worlds.json`, so a course looks the same on every device in the same world.
public enum Worlds {
    public struct Family: Identifiable, Sendable {
        public let id: String, name: String, art: [String]
        /// Where to go on when there are more courses than pictures.
        let then: [String]
        init(_ id: String, _ name: String, _ art: [String], then: [String]) { self.id = id; self.name = name; self.art = art; self.then = then }
    }
    /// The living collections come after the families every product shares, so what those hand out stays the same everywhere.
    public static let families: [Family] = still + living
    static let living: [Family] = {
        let sets = ["popup", "nocturne", "marble", "glass", "chart", "print"]
        return sets.enumerated().map { n, s in .init(s, ArtLibrary.collectionName(s), ArtLibrary.all.filter { $0.collection == s }.map(\.name), then: Array(sets[(n + 1)...] + sets[..<n])) }
    }()
    static let still: [Family] = [
        .init("neon", "Neon city", ["noodle-bar", "last-train", "rooftop", "arcade-row", "night-shift", "neon-alley", "signal-tower", "sky-lanes", "wet-glass", "hologram", "data-core"], then: ["space", "retro"]),
        .init("pixel", "Pixel places", ["moon-village", "sky-islands", "galleon", "crystal-cave", "side-scroller", "dungeon"], then: ["neon", "retro"]),
        .init("space", "Deep space", ["ringed-giant", "spiral", "ice-moon", "event-horizon", "star-nursery", "totality"], then: ["neon", "horizon"]),
        .init("garden", "Gardens", ["lily-pond", "hanami", "meadow", "cathedral-wood", "dahlia", "understory"], then: ["horizon", "studio"]),
        .init("horizon", "Horizons", ["cloud-sea", "ridgelines", "open-sea", "last-dune", "northern-lake", "thunderhead"], then: ["garden", "studio"]),
        .init("cozy", "Indoors", ["rainy-sill", "tea-time", "hearth", "snow-globe", "knit", "lanterns"], then: ["garden", "horizon"]),
        .init("retro", "Old machines", ["mixtape", "chrome", "desktop-95", "vector-hills", "bulb-wall", "home-row"], then: ["pixel", "neon"]),
        .init("studio", "Studio shapes", ["still-life", "silk", "cut-paper", "arcade", "pendulums", "zen-garden"], then: ["horizon", "garden"]),
        .init("woodblock", "Floating world", ["red-fuji", "night-rain", "evening-snow", "moon-bridge", "whirlpools", "white-sails", "storm-below", "sudden-shower"], then: ["horizon", "garden"]),
    ]
    private static let wears: [String: String] = [
        "horizon": "nexus-light ocean glass cloud-sea ridgelines northern-lake last-dune",
        "space": "nexus-dark midnight lights-out event-horizon ringed-giant ice-moon star-nursery",
        "neon": "after-hours neon-alley data-core wet-glass signal-tower",
        "garden": "rose forest understory hanami dahlia meadow",
        "studio": "minimal pastel brutalist cut-paper arcade silk zen-garden",
        "pixel": "retro sky-islands crystal-cave side-scroller dungeon",
        "retro": "terminal y2k blueprint chrome vector-hills desktop-95 mixtape",
        "cozy": "paper rainy-sill hearth knit lanterns",
        "woodblock": "red-fuji moon-bridge",
    ]
    private static let of: [String: String] = Dictionary(uniqueKeysWithValues: wears.flatMap { f, ids in ids.split(separator: " ").map { (String($0), f) } })
    public static func family(_ id: String) -> Family? { families.first { $0.id == id } }

    /// The family a theme's courses wear: the one it names, the one Nexus gave it, or one that suits its ground.
    public static func familyOf(_ t: ThemeSpec) -> String { family(t.covers) != nil ? t.covers : of[t.id] ?? (t.base == .dark ? "space" : "horizon") }
    /// Every picture of a family in the order it is handed out, each once.
    public static func pictures(_ set: String) -> [String] {
        var out: [String] = [], seen: Set<String> = []
        func go(_ n: String) { guard let f = family(n), seen.insert(n).inserted else { return }; out += f.art }
        go(set); family(set)?.then.forEach(go); families.forEach { go($0.id) }
        var had: Set<String> = []; return out.filter { had.insert($0).inserted }
    }
    /// What each course wears: a world made from one picture leads with it, none twice while there are enough, and what the student chose
    /// somewhere is not handed out again. Worked out every time, never stored, so another world means other pictures.
    public static func dress(_ t: ThemeSpec, _ ids: [String], taken: Set<String> = []) -> [String: String] {
        let set = pictures(familyOf(t)), all = set.contains(t.id) ? [t.id] + set.filter { $0 != t.id } : set
        let free = all.filter { !taken.contains(ArtItem.id($0)) }, list = free.isEmpty ? all : free
        var out: [String: String] = [:]
        for (i, id) in ids.sorted().enumerated() { out[id] = ArtItem.id(list[i % list.count]) }
        return out
    }
}

public extension AppData {
    /// The pictures this theme gives the courses nobody chose one for, by course.
    func dress(_ theme: ThemeSpec) -> [UUID: String] {
        let shown = courses.filter { $0.hidden != true && !$0.archived }
        let taken = Set(shown.compactMap { c in hasOwnCover(c) ? c.cover : nil }.filter { $0.hasPrefix("lib:art-") || $0.hasPrefix("lib:live-") }.map { String($0.dropFirst(4)) })
        let worn = Worlds.dress(theme, shown.map(CourseScenes.key), taken: taken)
        return Dictionary(shown.filter { !hasOwnCover($0) }.compactMap { c in worn[CourseScenes.key(c)].map { (c.id, "lib:" + $0) } }) { a, _ in a }
    }
    /// The picture of a course without one of its own, as a library id. A hidden or archived course has the world's first.
    func scene(for c: Course, in theme: ThemeSpec) -> String { dress(theme)[c.id] ?? "lib:" + ArtItem.id(Worlds.pictures(Worlds.familyOf(theme)).first ?? "") }
}
