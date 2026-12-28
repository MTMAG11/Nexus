import Foundation

// Choosing from the library: what a search finds, which courses a theme dresses, and what applying changes. One set of rules for the iPhone and the
// Mac, the same as the extension's (views-library.js, views-studio.js).

/// Where a picture is moved and enlarged inside its frame: x and y in percent, as the extension stores them.
public struct ArtFocus: Equatable, Sendable {
    public var x = 50.0, y = 50.0, zoom = 1.0
    public init(x: Double = 50, y: Double = 50, zoom: Double = 1) { self.x = min(100, max(0, x)); self.y = min(100, max(0, y)); self.zoom = min(3, max(1, zoom)) }
    public init(_ style: JSONValue?) {
        guard case .object(let o)? = style else { self.init(); return }
        func n(_ k: String, _ d: Double) -> Double { if case .number(let v)? = o[k], v.isFinite { return v }; return d }
        self.init(x: n("x", 50), y: n("y", 50), zoom: n("zoom", 1))
    }
    /// The style with this focus in it, keeping what else it says. Nil when nothing differs from an untouched picture.
    public func style(_ had: JSONValue? = nil) -> JSONValue? {
        var o: [String: JSONValue] = ["fit": .string("cover"), "brightness": .number(1), "overlay": .number(0)]
        if case .object(let h)? = had { o.merge(h) { $1 } } else if self == ArtFocus() { return nil }
        o["x"] = .number(x.rounded()); o["y"] = .number(y.rounded()); o["zoom"] = .number((zoom * 100).rounded() / 100)
        return .object(o)
    }
    /// The frame of a picture that fills a box: left and top of the picture, and its size.
    public func frame(picture: CGSize, in box: CGSize) -> CGRect {
        guard picture.width > 0, picture.height > 0, box.width > 0, box.height > 0 else { return CGRect(origin: .zero, size: box) }
        let s = max(box.width / picture.width, box.height / picture.height) * zoom, w = picture.width * s, h = picture.height * s
        return CGRect(x: (box.width - w) * x / 100, y: (box.height - h) * y / 100, width: w, height: h)
    }
}

public extension ThemeSpec {
    /// The artwork a theme is made with, if it is one of those.
    var art: ArtItem? { background.enabled && background.kind == "library" ? ArtLibrary.find(background.media) : nil }
}

public extension ArtLibrary {
    /// By library id: `art-neon-alley`, with or without `lib:`.
    static func find(_ ref: String?) -> ArtItem? {
        guard let ref else { return nil }; let id = ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : ref
        return byID[id]
    }
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func collectionName(_ id: String) -> String { collections.first { $0.id == id }?.name ?? "" }
    /// Every word of the search is in the text, in any order.
    static func matches(_ text: String, _ query: String) -> Bool { let t = text.lowercased(); return query.lowercased().split(separator: " ").allSatisfy { t.contains($0) } }
    static func search(_ query: String = "", collection: String? = nil) -> [ArtItem] {
        all.filter { (collection == nil || $0.collection == collection) && matches("\($0.title) \(collectionName($0.collection)) \($0.tags)", query) }
    }
    /// Built-in themes, those made with artwork first. `collection` "nexus" means the plain ones.
    static func themes(_ query: String = "", collection: String? = nil, dark: Bool? = nil) -> [ThemeSpec] {
        let list = Themes.builtin.filter { $0.art != nil } + Themes.builtin.filter { $0.art == nil }
        return list.filter { t in
            let a = t.art
            return (collection == nil || (a?.collection ?? "nexus") == collection) && (dark == nil || (t.base == .dark) == dark)
                && matches("\(t.name) \(a.map { "\($0.title) \(collectionName($0.collection)) \($0.tags)" } ?? "nexus") \(t.base.rawValue)", query)
        }
    }
    /// The pictures a theme gives to courses that have none of their own, all from its collection.
    static func dress(_ theme: ThemeSpec, _ courses: [Course]) -> [UUID: String] {
        guard let a = theme.art else { return [:] }
        let set = all.filter { $0.collection == a.collection }, start = set.firstIndex(of: a) ?? 0
        var out: [UUID: String] = [:]
        for (i, c) in courses.filter({ $0.hidden != true && !$0.archived && ($0.cover ?? "").isEmpty }).enumerated() { out[c.id] = "lib:" + set[(start + 1 + i) % set.count].id }
        return out
    }
}

public extension LookState {
    func isStarred(_ key: String) -> Bool { starred?.contains(key) == true }
    mutating func star(_ key: String) { var s = starred ?? []; if let i = s.firstIndex(of: key) { s.remove(at: i) } else { s.insert(key, at: 0) }; starred = s.isEmpty ? nil : Array(s.prefix(200)) }
}

public extension AppData {
    /// Puts a theme on. One made with artwork brings its own accent, so an accent chosen for every theme gives way to it.
    mutating func wear(_ theme: ThemeSpec?, dressing covers: Bool = false) {
        var l = preferences.look ?? LookState()
        l.theme = theme?.id ?? "system"; if theme?.art != nil { l.accent = nil }
        preferences.look = l
        guard covers, let theme else { return }
        for (id, ref) in dress(theme) { if let i = courses.firstIndex(where: { $0.id == id }) { courses[i].cover = ref; courses[i].coverArt = nil; courses[i].coverStyle = nil } }
    }
    /// The picture the extension's dashboard gives a course nobody chose one for, when it has told (stamped 0, see docs/sync.md).
    func usualCover(of c: Course) -> String? {
        guard let account = syncLink?.account, let ids = c.schoologyIDs, !ids.isEmpty else { return nil }
        let keys = Set(ids.compactMap { LookSync.courseKey(host: account.host, number: $0) })
        for v in sharedValues where v.field == "cover" && v.at.ms == 0 && v.account == account.scope && keys.contains(v.key) { if case .string(let s) = v.value { return s } }
        return nil
    }
    /// Somebody chose these courses' pictures, and it may be the very one they had without choosing. That it was only the usual one is forgotten here;
    /// `LookSync.capture` then stamps the choice like any other, so nothing usual and no theme takes its place, on any device.
    mutating func choseCovers(of ids: Set<UUID>) {
        guard let account = syncLink?.account else { return }
        let keys = Set(courses.filter { ids.contains($0.id) && $0.cover?.isEmpty == false }.flatMap { $0.schoologyIDs ?? [] }.compactMap { LookSync.courseKey(host: account.host, number: $0) })
        sharedValues.removeAll { $0.field == "cover" && $0.at.ms == 0 && $0.account == account.scope && keys.contains($0.key) }
    }
    /// Whether somebody chose this course's picture. The usual one is not a choice: a theme may bring another, and plain colours may replace it.
    func hasOwnCover(_ c: Course) -> Bool { guard let s = c.cover, !s.isEmpty else { return false }; return usualCover(of: c) != s }
    /// The pictures a theme would give to courses without one of their own.
    func dress(_ theme: ThemeSpec) -> [UUID: String] { ArtLibrary.dress(theme, courses.map { c in var x = c; if !hasOwnCover(c) { x.cover = nil }; return x }) }
    /// Puts a picture (`lib:…` or `asset:…`) on courses and, if wanted, behind every page of the theme in use.
    mutating func place(_ ref: String, on ids: Set<UUID>, focus: ArtFocus = ArtFocus(), behindPages: Bool = false, systemIsDark: Bool = false) {
        for i in courses.indices where ids.contains(courses[i].id) { courses[i].cover = ref; courses[i].coverArt = nil; courses[i].coverStyle = focus.style() }
        choseCovers(of: ids)
        guard behindPages else { return }
        var l = preferences.look ?? LookState(); let now = Themes.resolve(look: l, presets: presets, systemIsDark: systemIsDark)
        var tw: [String: JSONValue] = [:], b: [String: JSONValue] = [:]
        if case .object(let o)? = l.tweaks[now.id] { tw = o }; if case .object(let o)? = tw["background"] { b = o }
        b["enabled"] = .bool(true); b["opacity"] = .number(now.background.enabled ? now.background.opacity : now.base == .dark ? 0.25 : 0.16)
        if ref.hasPrefix("lib:") { b["kind"] = .string("library"); b["media"] = .string(String(ref.dropFirst(4))) } else { b["kind"] = .string("picture"); l.backgroundArt = ref }
        tw["background"] = .object(b); l.tweaks[now.id] = .object(tw); preferences.look = l
    }
    mutating func keepPicture(_ p: OwnPicture) { var l = preferences.pictures ?? []; l.removeAll { $0.id == p.id }; l.insert(p, at: 0); preferences.pictures = l }
}

/// The scenes courses have before anybody chooses a picture: the same in the extension, on the phone and on the Mac.
public enum CourseScenes {
    public static let groups: [(String, [(String, String)])] = [
        ("School", [("chalkboard", "Chalkboard"), ("lab-bench", "Lab bench"), ("school-bus", "School bus"), ("globe-desk", "Turning globe")]),
        ("Animals", [("snow-fox", "Snow fox"), ("whale", "Whale"), ("ducklings", "Ducklings"), ("butterflies", "Butterflies")]),
        ("City", [("rainy-street", "Neon rain"), ("rooftops", "Rooftop night"), ("sunset-bridge", "Bridge at sunset"), ("snowy-town", "Snow in town"), ("night-train", "Night train")]),
        ("Cozy rooms", [("study-desk", "Study desk"), ("fireplace", "Fireplace"), ("sleeping-cat", "Sleeping cat"), ("candle-library", "Candlelit shelves"), ("cafe-window", "Café window")]),
        ("Night sky and space", [("shooting-stars", "Shooting stars"), ("moon-clouds", "Moon and clouds"), ("aurora", "Aurora"), ("fireflies", "Fireflies"), ("lighthouse", "Lighthouse"), ("stargazer", "Stargazer"), ("ringed-planet", "Ringed planet"), ("warp", "Warp speed"), ("rocket", "Lift-off"), ("moon-base", "Moon base"), ("comet", "Comet")]),
        ("Outdoors", [("sunrise-range", "Sunrise range"), ("snow-peaks", "Snow peaks"), ("lake-mirror", "Mirror lake"), ("volcano", "Volcano"), ("balloons", "Balloons"), ("misty-pines", "Misty pines"), ("autumn-path", "Autumn path"), ("campfire", "Campfire"), ("waterfall", "Waterfall"), ("bamboo", "Bamboo"), ("cherry-blossom", "Cherry blossom"), ("windmill", "Windmill"), ("desert", "Desert noon")]),
        ("Water", [("dusk-waves", "Waves at dusk"), ("aquarium", "Aquarium"), ("sailboat", "Sailboat"), ("jellyfish", "Jellyfish"), ("palm-beach", "Palm beach"), ("koi-pond", "Koi pond"), ("rain-glass", "Rain on glass")]),
        ("Retro and tunes", [("crt-terminal", "Green screen"), ("oscilloscope", "Oscilloscope"), ("cassette", "Cassette"), ("synth-grid", "Synth horizon"), ("boot-screen", "Desktop startup"), ("record-player", "Record player"), ("lava-lamp", "Lava lamps"), ("clockwork", "Clockwork"), ("ramen", "Ramen")])]
    /// Those with any of the words in their name or group, as references a course can take.
    public static func search(_ query: String = "") -> [(ref: String, title: String)] {
        groups.flatMap { g in g.1.filter { ArtLibrary.matches($0.1 + " " + g.0 + " pixel scene", query) }.map { ("lib:px-" + $0.0, $0.1) } }
    }
    /// The order the extension gives scenes to courses without a picture, so both start with the same; more for whoever has more courses.
    public static let defaults = ["aurora", "koi-pond", "sunset-bridge", "snow-fox", "study-desk", "ringed-planet", "cherry-blossom", "whale", "lake-mirror", "school-bus", "autumn-path", "balloons", "ramen", "campfire", "globe-desk", "jellyfish", "rooftops", "windmill",
                           "art-hanami", "art-event-horizon", "art-rainy-sill", "art-neon-alley", "art-northern-lake", "art-mixtape", "art-sky-islands", "art-understory", "art-cut-paper", "art-hearth", "art-ringed-giant", "art-vector-hills", "art-cloud-sea", "art-meadow"]

    /// Remembered, so a course keeps its scene when others come and go.
    public static func plan(_ courses: [Course], saved: [String: String]) -> [String: String] {
        let ids = courses.map(key).sorted(); var used = Set(saved.values), plan = saved
        for (i, id) in ids.enumerated() where plan[id] == nil {
            let name = saved.isEmpty ? defaults[i % defaults.count] : defaults.first { !used.contains($0) } ?? defaults[i % defaults.count]
            plan[id] = name; used.insert(name)
        }
        return plan
    }
    public static func key(_ c: Course) -> String { c.schoologyIDs?.first ?? c.id.uuidString }
}

public extension AppData {
    /// The scene of a course without a picture of its own, without `lib:px-`. What the extension's dashboard shows for it goes before one worked
    /// out here, and is kept for when a picture of one's own is taken off again. `kept`: where this device remembers it, one place per account.
    func scene(for c: Course, kept: String, in store: UserDefaults = .standard) -> String? {
        let saved = store.dictionary(forKey: kept) as? [String: String] ?? [:], k = CourseScenes.key(c)
        if let u = usualCover(of: c), u.hasPrefix("lib:px-") { let s = String(u.dropFirst(7)); if saved[k] != s { store.set(saved.merging([k: s]) { _, b in b }, forKey: kept) }; return s }
        if let s = saved[k] { return s }
        let plan = CourseScenes.plan(courses, saved: saved); store.set(plan, forKey: kept); return plan[k]
    }
}
