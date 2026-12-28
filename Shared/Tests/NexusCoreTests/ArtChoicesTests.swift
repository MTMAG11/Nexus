import XCTest
@testable import NexusCore

final class ArtChoicesTests: XCTestCase {
    private func course(_ n: String, cover: String? = nil) -> Course { var c = Course(name: n, colorHex: "#112233"); c.cover = cover; return c }

    func testEveryArtworkThemeHasItsOwnPictureInTheLibrary() {
        let made = Themes.builtin.filter { $0.background.media.hasPrefix("art-") }
        XCTAssertEqual(made.count, 32); XCTAssertEqual(made.compactMap(\.art).count, 32); XCTAssertEqual(Set(made.compactMap { $0.art?.name }).count, 32)
        for c in ArtLibrary.collections { XCTAssertGreaterThanOrEqual(ArtLibrary.search(collection: c.id).count, 5, c.name); XCTAssertEqual(ArtLibrary.themes(collection: c.id).count, 4, c.name) }
    }
    /// Two themes got names of our own in build 66. What people saved points at the ids, which stay.
    func testRenamedThemesAreStillFoundByWhatWasSaved() {
        for (id, name) in [("side-scroller", "Fox Run"), ("desktop-95", "Beige Box")] {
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
        let t = Themes.builtin.first { $0.id == "hanami" }!
        d.wear(t, dressing: true)
        XCTAssertEqual(d.preferences.look?.theme, "hanami"); XCTAssertNil(d.preferences.look?.accent, "the theme's own accent shows")
        XCTAssertEqual(d.courses[1].cover, "lib:px-aurora"); XCTAssertTrue([0, 2].allSatisfy { ArtLibrary.find(d.courses[$0].cover)?.collection == "botanical" }); XCTAssertNotEqual(d.courses[0].cover, d.courses[2].cover)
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
    /// The same scenes on the phone and on the Mac, in the order the extension gives them, and kept when courses come and go.
    func testCoursesWithoutAPictureGetTheSameScenesEverywhere() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: "scenes-test-\(UUID().uuidString)"))
        var d = AppData(); d.courses = ["30", "10", "20"].map { var c = course($0); c.schoologyIDs = [$0]; return c }
        XCTAssertEqual(d.courses.map { d.scene(for: $0, kept: "a", in: store) }, ["sunset-bridge", "aurora", "koi-pond"])
        var x = d; x.courses.reverse(); XCTAssertEqual(x.courses.map { x.scene(for: $0, kept: "b", in: store) }, ["koi-pond", "aurora", "sunset-bridge"], "the order of the list does not matter")
        var new = course("05"); new.schoologyIDs = ["05"]; d.courses.append(new); d.courses.remove(at: 1)
        XCTAssertEqual(d.courses.map { d.scene(for: $0, kept: "a", in: store) }, ["sunset-bridge", "koi-pond", "snow-fox"], "a new course takes a free one, the others keep theirs")
    }
}
