import XCTest
import NexusCore
@testable import NexusArt

/// The list, the pictures, the icons in the phone app and the themes they go with are made by one script; this says when one of them was left behind.
final class IconTests: XCTestCase {
    private let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    func testEveryIconIsThere() throws {
        XCTAssertGreaterThanOrEqual(AppIcons.all.count, 30); XCTAssertLessThanOrEqual(AppIcons.all.count, 40, "each costs over two megabytes"); XCTAssertEqual(Set(AppIcons.all.map(\.id)).count, AppIcons.all.count); XCTAssertEqual(Set(AppIcons.all.map(\.name)).count, AppIcons.all.count)
        for i in AppIcons.all {
            XCTAssertNotNil(ArtFiles.url(i.id, .icon), i.id); XCTAssertNotNil(ArtFiles.url(i.id, .darkIcon), i.id)
            XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent("NexusMobile/App/Icons/Icon-\(i.id).icon/icon.json").path), i.id)
        }
        let config = try String(contentsOf: repo.appendingPathComponent("NexusMobile/Config/Icons.xcconfig"), encoding: .utf8).split(separator: "\n").first { $0.hasPrefix("ASSETCATALOG_COMPILER_ALTERNATE") }!.split(separator: "=").last!.split(whereSeparator: \.isWhitespace).map(String.init)
        XCTAssertEqual(Set(config), Set(AppIcons.all.compactMap(\.alternate)))
    }
    func testEveryThemeHasAnIcon() {
        for t in Themes.builtin { XCTAssertNotNil(AppIcons.themes[t.id], "\(t.id) has no icon") }
        for (t, i) in AppIcons.themes { XCTAssertTrue(Themes.builtin.contains { $0.id == t }, t); XCTAssertNotNil(AppIcons.find(i), i) }
        XCTAssertEqual(AppIcons.named(nil).id, AppIcons.standard); XCTAssertEqual(AppIcons.named("Icon-moon").id, "moon"); XCTAssertEqual(AppIcons.named("Icon-that-was").id, AppIcons.standard, "one that is no longer there")
    }
    func testSearch() { XCTAssertEqual(AppIcons.search("pixel cat").map(\.id), ["pixel-cat"]); XCTAssertEqual(AppIcons.shelves.count, 10); XCTAssertTrue(AppIcons.search("nothing like it").isEmpty) }
    /// The Mac's own choice is in its data, so a backup has it, with the picture it is made of.
    func testAnIconOfOnesOwnIsBackedUp() throws {
        var d = AppData(); d.preferences.deskIcon = DeskIcon(ref: "asset:0123456789abcdef01234567", focus: ArtFocus(x: 20, y: 70, zoom: 2)); d.preferences.deskIconMatches = false
        let back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d)); XCTAssertEqual(back.preferences.deskIcon, d.preferences.deskIcon); XCTAssertEqual(back.preferences.deskIcon?.focus, ArtFocus(x: 20, y: 70, zoom: 2)); XCTAssertTrue(back.picturesInUse.contains("0123456789abcdef01234567"))
        XCTAssertNil(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(Preferences())).deskIcon)
    }
}
