import XCTest
@testable import NexusCore

final class PresetToolsTests: XCTestCase {
    func testRoundTripAndSanitising() throws {
        var spec = Themes.builtin.first { $0.id == "terminal" }!
        spec.colors["accent"] = "javascript:alert(1)"; spec.font = "x\"; src: url(http://evil)"; spec.radius = 9999
        let value = try XCTUnwrap(PresetTools.themeValue(spec))
        let p = ThemePreset(presetID: "t_abc123", name: "Exam <b>week</b>", theme: value)
        let file = try XCTUnwrap(PresetTools.export(p))
        let back = try PresetTools.parse(file)
        XCTAssertEqual(back.name, "Exam bweek/b")
        let again = try JSONDecoder().decode(ThemeSpec.self, from: JSONEncoder().encode(back.theme))
        XCTAssertNil(again.colors["accent"], "a colour that is not plain hex is dropped")
        XCTAssertEqual(again.font, "system")
        XCTAssertEqual(again.radius, 40)
        XCTAssertEqual(again.base, spec.base)
    }
    func testRefusesOtherFiles() {
        XCTAssertThrowsError(try PresetTools.parse(Data("{\"format\":\"something\"}".utf8)))
        XCTAssertThrowsError(try PresetTools.parse(Data("nonsense".utf8)))
        XCTAssertThrowsError(try PresetTools.parse(Data(count: PresetTools.maxBytes + 1)))
    }
    func testNamesStayUnique() {
        XCTAssertEqual(PresetTools.uniqueName("Exam week", among: ["Exam week", "Exam week 2"]), "Exam week 3")
        XCTAssertEqual(PresetTools.uniqueName("  ", among: []), "My theme")
    }
}
