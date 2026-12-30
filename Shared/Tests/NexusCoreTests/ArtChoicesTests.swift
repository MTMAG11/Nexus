import XCTest
@testable import NexusCore

final class ArtChoicesTests: XCTestCase {
    private func course(_ n: String, cover: String? = nil) -> Course { var c = Course(name: n, colorHex: "#112233"); c.cover = cover; return c }

    func testEveryArtworkThemeHasItsOwnPictureInTheLibrary() {
        let made = Themes.builtin.filter { $0.background.media.hasPrefix("art-") }
        XCTAssertEqual(made.count, 35); XCTAssertEqual(made.compactMap(\.art).count, 35); XCTAssertEqual(Set(made.compactMap { $0.art?.name }).count, 35)
        for c in ArtLibrary.collections { XCTAssertGreaterThanOrEqual(ArtLibrary.search(collection: c.id).count, 5, c.name); XCTAssertGreaterThanOrEqual(ArtLibrary.themes(collection: c.id).count, 1, c.name) }
    }
    /// Two themes got names of our own in build 66. What people saved points at the ids, which stay.
    func testRenamedThemesAreStillFoundByWhatWasSaved() {
        for (id, name) in [("side-scroller", "Hill Run"), ("desktop-95", "Beige Box")] {
            XCTAssertEqual(Themes.builtin.first { $0.id == id }?.name, name); XCTAssertEqual(Themes.builtin.first { $0.id == id }?.art?.name, id)
        }
        XCTAssertFalse((Themes.builtin.map(\.name) + ArtLibrary.all.map { $0.title + " " + $0.tags }).contains { $0.contains("World 1") || $0.contains("’95") || $0.contains("windows") })
    }
    func testSearchFindsByAnyWordInAnyOrder() {
        XCTAssertTrue(ArtLibrary.search("rain city").contains { $0.name == "neon-alley" }); XCTAssertTrue(ArtLibrary.search("CITY rain").contains { $0.name == "neon-alley" })
        XCTAssertTrue(ArtLibrary.search("zzz").isEmpty); XCTAssertTrue(ArtLibrary.themes("botanical").allSatisfy { $0.art?.collection == "botanical" })
        XCTAssertTrue(ArtLibrary.themes(dark: false).allSatisfy { $0.base == .light }); XCTAssertEqual(ArtLibrary.themes(collection: "nexus").count, 16)
    }
    func testAThemeDressesOnlyCoursesWithoutAPicture() {
        var d = AppData(); d.courses = [course("A"), course("B", cover: "lib:px-aurora"), course("C")]; d.preferences.look = { var l = LookState(); l.accent = "#ff0000"; return l }()
        let t = Themes.builtin.first { $0.id == "hanami" }!, before = d.courses
        d.wear(t)
        XCTAssertEqual(d.preferences.look?.theme, "hanami"); XCTAssertNil(d.preferences.look?.accent, "the theme's own accent shows")
        XCTAssertEqual(d.courses, before, "nothing is written down: another world means other pictures")
        let worn = d.dress(t); XCTAssertEqual(Set(worn.keys), [d.courses[0].id, d.courses[2].id]); XCTAssertEqual(Set(worn.values).count, 2); XCTAssertTrue(worn.values.allSatisfy { ["lib:art-hanami", "lib:art-lily-pond", "lib:art-meadow"].contains($0) })
        d.preferences.look?.accent = "#00ff00"; d.wear(Themes.builtin.first { $0.id == "paper" }); XCTAssertEqual(d.preferences.look?.accent, "#00ff00", "a plain theme keeps the accent you chose")
        // Said outright: the extension takes "no theme" for nothing to say, and Schoology kept the old one (real phone, 2026-12-27).
        d.wear(nil); XCTAssertEqual(LookSync.fields(d.preferences.look)["theme"], .string("system"))
    }
    func testAPictureGoesWhereItIsPutAndCrossesAsTheExtensionReadsIt() {
        var d = AppData(); d.courses = [course("A"), course("B")]; let id = d.courses[0].id
        d.place("lib:art-hearth", on: [id], focus: ArtFocus(x: 30, y: 70, zoom: 1.5), behindPages: true)
        XCTAssertEqual(d.courses[0].cover, "lib:art-hearth"); XCTAssertNil(d.courses[1].cover); XCTAssertEqual(ArtFocus(d.courses[0].coverStyle), ArtFocus(x: 30, y: 70, zoom: 1.5))
        let now = Themes.resolve(look: d.preferences.look, presets: [], systemIsDark: false); XCTAssertEqual(now.art?.name, "hearth")
        for (f, v) in LookSync.fields(d.preferences.look) { XCTAssertTrue(LookSync.isValid(WireValue(key: "app:look", field: f, value: v, at: Stamp(ms: 1, n: 0, by: "a")), host: "x.schoology.com"), f) }
    }
    func testTheFocusFillsTheFrameWhereverItIsMoved() {
        for x in [0.0, 50, 100] { for y in [0.0, 50, 100] { for z in [1.0, 2.2] {
            let r = ArtFocus(x: x, y: y, zoom: z).frame(picture: CGSize(width: 800, height: 320), in: CGSize(width: 300, height: 300))
            XCTAssertLessThanOrEqual(r.minX, 0.001); XCTAssertLessThanOrEqual(r.minY, 0.001); XCTAssertGreaterThanOrEqual(r.maxX, 299.999); XCTAssertGreaterThanOrEqual(r.maxY, 299.999)
        } } }
        XCTAssertNil(ArtFocus().style()); XCTAssertEqual(ArtFocus(nil), ArtFocus())
    }
    func testStarsAreAListThatSyncs() {
        var l = LookState(); l.star("art-hanami"); l.star("theme:paper"); XCTAssertEqual(l.starred, ["theme:paper", "art-hanami"]); l.star("art-hanami"); l.star("theme:paper"); XCTAssertNil(l.starred)
    }
    func testAnOwnPictureStaysInUseWithNoCourseShowingIt() {
        var d = AppData(); let id = String(repeating: "a", count: 24); d.keepPicture(OwnPicture(id: id, name: "Beach")); d.keepPicture(OwnPicture(id: id, name: "Beach"))
        XCTAssertEqual(d.preferences.pictures?.count, 1); XCTAssertEqual(d.picturesInUse, [id])
    }
    /// The same pictures on the phone, on the Mac and in the extension: all run the contract's examples.
    func testWorldsAreTheContracts() throws {
        struct Contract: Decodable { struct F: Decodable { var name: String, art: [String], then: [String] }; struct L: Decodable { var name: String, art: [String] }; struct E: Decodable { var theme: String, courses: [String], taken: [String], covers: [String: String] }; var families: [String: F], living: [String: L], wears: [String: String], examples: [E] }
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/worlds.json")
        let c = try JSONDecoder().decode(Contract.self, from: Data(contentsOf: url))
        XCTAssertEqual(Set(Worlds.still.map(\.id)), Set(c.families.keys)); XCTAssertEqual(Set(Worlds.living.map(\.id)), Set(c.living.keys)); for f in Worlds.living { XCTAssertEqual(f.name, c.living[f.id]?.name); XCTAssertEqual(f.art, c.living[f.id]?.art) }; for f in Worlds.still { XCTAssertEqual(f.name, c.families[f.id]?.name); XCTAssertEqual(f.art, c.families[f.id]?.art); XCTAssertEqual(f.then, c.families[f.id]?.then) }
        for t in Themes.builtin { XCTAssertEqual(Worlds.familyOf(t), c.wears[t.id], t.id); XCTAssertEqual(Set(Worlds.dress(t, (0..<14).map { "c\($0)" }).values).count, 14, t.id) }
        for x in c.examples { XCTAssertEqual(Worlds.dress(Themes.builtin.first { $0.id == x.theme }!, x.courses, taken: Set(x.taken)), x.covers, x.theme) }
        for f in Worlds.families { for a in f.art { XCTAssertNotNil(ArtLibrary.find(ArtItem.id(a)), a) } }
        // Living pictures are films here: one in colours of its own is shown by the film there is, and one nobody made is no picture.
        XCTAssertEqual(ArtLibrary.find("lib:live-popup-whale-bluehour")?.name, "live-popup-whale"); XCTAssertNil(ArtLibrary.find("live-popup-dragon")); XCTAssertEqual(Themes.builtin.first { $0.id == "nocturne" }?.art?.collection, "nocturne")
        // A theme from a newer version is not swapped for a light page at night.
        var newer = LookState(); newer.theme = "next-year"; XCTAssertEqual(Themes.resolve(look: newer, presets: [], systemIsDark: true).id, "nexus-dark"); XCTAssertEqual(Themes.resolve(look: newer, presets: [], systemIsDark: false).id, "nexus-light")
        // A family chosen in the studio crosses as a change to the theme, and an unknown one is left out.
        var l = LookState(); l.theme = "paper"; l.tweaks["paper"] = .object(["covers": .string("neon"), "headingFont": .string("pixel")])
        let t = Themes.resolve(look: l, presets: [], systemIsDark: false); XCTAssertEqual(t.covers, "neon"); XCTAssertEqual(t.headingFont, "pixel"); XCTAssertEqual(Worlds.familyOf(t), "neon")
        l.tweaks["paper"] = .object(["covers": .string("lava")]); XCTAssertEqual(Worlds.familyOf(Themes.resolve(look: l, presets: [], systemIsDark: false)), "cozy")
    }
}
