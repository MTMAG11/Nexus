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
    /// The artwork a theme is made with, if it is one of those. Whether it is also shown behind the pages is the student's choice (`background.enabled`).
    var art: ArtItem? { background.kind == "library" ? ArtLibrary.find(background.media) : Worlds.living.first { $0.id == covers }.flatMap { ArtLibrary.find($0.art.first) } }
}

public extension ArtLibrary {
    /// By library id: `art-neon-alley`, with or without `lib:`.
    static func find(_ ref: String?) -> ArtItem? {
        guard let ref else { return nil }; let id = ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : ref
        if let known = byID[id] { return known }
        // A living picture in colours of its own (`live-popup-whale-bluehour`): the film there is of it.
        let p = id.split(separator: "-"); return p.count == 4 && p[0] == "live" ? byID[p[0...2].joined(separator: "-")] : nil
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
}

public extension LookState {
    func isStarred(_ key: String) -> Bool { starred?.contains(key) == true }
    mutating func star(_ key: String) { var s = starred ?? []; if let i = s.firstIndex(of: key) { s.remove(at: i) } else { s.insert(key, at: 0) }; starred = s.isEmpty ? nil : Array(s.prefix(200)) }
}

public extension AppData {
    /// Puts a theme on. One made with artwork brings its own accent, so an accent chosen for every theme gives way to it.
    mutating func wear(_ theme: ThemeSpec?) {
        var l = preferences.look ?? LookState()
        l.theme = theme?.id ?? "system"; if theme?.art != nil { l.accent = nil }
        preferences.look = l
    }
    /// A theme somebody published, now one of the student's own, and worn. The same one taken twice is still one. Its id.
    @discardableResult mutating func take(_ t: Community.Theme) throws -> String {
        let own = presets.filter { $0.deletedAt == nil }, id: String
        func bare(_ v: JSONValue) -> JSONValue { guard case .object(var o) = v else { return v }; o["about"] = nil; return .object(o) }
        // Where it came from goes along, as the extension writes it: made into something new, its maker is still named.
        var kept = t.value; if case .object(var o) = kept { o["about"] = .object(["by": .string(t.by), "from": .string(t.name), "source": .string("nexus:\(t.id).\(t.rev)"), "license": .string(t.license)].filter { $0.value.text?.isEmpty == false }); kept = .object(o) }
        if let there = own.first(where: { bare($0.theme) == bare(t.value) }) { id = there.presetID }
        else { guard own.count < PresetTools.maxPresets else { throw StoreError("No more themes can be saved.") }; id = PresetTools.newID(); presets.append(ThemePreset(presetID: id, name: PresetTools.uniqueName(t.name, among: own.map(\.name)), theme: kept)) }
        var s = t.spec; s.id = id; wear(s); preferences.look?.accent = nil; return id
    }
    /// A school's schedule from others. `into`: the class times it changes (`SchoolPlan.target`): their classes, rooms and days off stay, and each period keeps its class. Without, it is added beside them.
    mutating func take(_ p: SchoolPlan, into id: UUID?, today: LocalDate, now: Date) {
        if let id, let i = timetables.firstIndex(where: { $0.id == id }) { var t = p.timetable(today: today, over: timetables[i]); t.modifiedAt = now; timetables[i] = t; return }
        var t = p.timetable(today: today); t.name = timetables.contains { $0.archivedAt == nil } ? "Class times \(p.year)" : "Class times"; t.createdAt = now; t.modifiedAt = now; timetables.append(t)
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

/// The small packaged scenes, to choose from. What a course wears before anybody chooses is its world's (`Worlds`).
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
    public static func key(_ c: Course) -> String { c.schoologyIDs?.first ?? c.id.uuidString }
}
