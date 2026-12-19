import XCTest
@testable import NexusCore

final class DeskSnapshotTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws { root = FileManager.default.temporaryDirectory.appendingPathComponent("snap-\(UUID().uuidString)") }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func file(grades: Bool = true, format: String = "nexus-desk-snapshot") -> Data {
        let png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
        let id = AssetStore.id(of: png)
        let doc: [String: Any] = ["format": format, "v": 1, "at": 1_766_000_000_000, "account": ["host": "school.schoology.com", "userId": "9"],
            "works": [["format": "nexusdesk-import", "formatVersion": 1, "assignments": [["schoologyId": "700001", "title": "Essay", "due": "2026-12-18", "courseName": "Biology", "courseId": "7101"]]]],
            "values": [["key": "crs:school.schoology.com/7101", "field": "nickname", "value": "Bio", "at": [1_766_000_000_000, 0, "ext-1"]]],
            "schoolTimeZone": "America/Chicago", "assets": [id: png, "00000000000000000000000a": png],
            "grades": grades ? ["v": 1, "at": 5, "courses": ["7101": ["period": "", "letter": "A", "pct": 95.0, "at": 1, "src": "schoology", "series": [], "changes": []]]] : NSNull()]
        return try! JSONSerialization.data(withJSONObject: doc)
    }

    func testAppliesEverythingToIsolatedFolders() throws {
        var data = AppData()
        let s = try SnapshotImport.decode(file())
        let r = try SnapshotImport.apply(s, to: &data, assets: root.appendingPathComponent("Assets"), grades: root.appendingPathComponent("Grades"))
        XCTAssertEqual(data.assignments.map(\.title), ["Essay"])
        XCTAssertEqual(data.syncLink?.account.userId, "9")
        XCTAssertEqual(data.preferences.schoolTimeZone, "America/Chicago")
        XCTAssertEqual(r.pictures, 1); XCTAssertEqual(r.picturesRefused, 1, "a picture under a name that is not its own is refused")
        XCTAssertEqual(GradeShare.read(in: root.appendingPathComponent("Grades"))?.courses["7101"]?.letter, "A")
    }

    private var assetsDir: URL { root.appendingPathComponent("Assets") }
    private var gradesDir: URL { root.appendingPathComponent("Grades") }

    /// A snapshot of another account into a linked Desk: refused whole, with nothing touched.
    func testAnotherAccountsSnapshotChangesNothing() throws {
        var data = AppData(); data.syncLink = SyncLink(account: SyncAccount(host: "school.schoology.com", userId: "1"), now: Date())
        let before = data
        XCTAssertThrowsError(try SnapshotImport.apply(try SnapshotImport.decode(file()), to: &data, assets: assetsDir, grades: gradesDir))
        XCTAssertEqual(data.assignments.count, before.assignments.count); XCTAssertEqual(data.syncLink?.account.userId, "1")
        XCTAssertTrue(data.sharedValues.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: assetsDir.path)); XCTAssertNil(GradeShare.read(in: gradesDir))
    }

    /// A snapshot with a part that cannot be applied does not leave the parts before it behind.
    func testABrokenSnapshotIsAllOrNothing() throws {
        var doc = try JSONSerialization.jsonObject(with: file()) as! [String: Any]
        var works = doc["works"] as! [[String: Any]]; works.append(["format": "nexusdesk-import", "formatVersion": 9, "assignments": []]); doc["works"] = works
        var data = AppData()
        XCTAssertThrowsError(try SnapshotImport.apply(try SnapshotImport.decode(try JSONSerialization.data(withJSONObject: doc)), to: &data, assets: assetsDir, grades: gradesDir))
        XCTAssertTrue(data.assignments.isEmpty, "the first part was not kept"); XCTAssertNil(data.syncLink)
        XCTAssertFalse(FileManager.default.fileExists(atPath: assetsDir.path)); XCTAssertNil(GradeShare.read(in: gradesDir))
    }

    func testGradesAreFiledForTheSnapshotsAccountAndOlderOnesNeverReplaceNewer() throws {
        let mine = SyncAccount(host: "school.schoology.com", userId: "9"), other = SyncAccount(host: "school.schoology.com", userId: "1")
        // another account's grades are replaced when the snapshot is imported into an unlinked folder
        GradeShare.write(GradeSnapshot(v: 1, at: 9_999_999, courses: ["7101": CourseGrade(period: "", letter: "F", pct: 1, at: 1, src: "schoology", series: [], changes: [])], account: other), to: gradesDir)
        var data = AppData()
        try SnapshotImport.apply(try SnapshotImport.decode(file()), to: &data, assets: assetsDir, grades: gradesDir)
        XCTAssertEqual(GradeShare.read(in: gradesDir)?.account, mine); XCTAssertEqual(GradeShare.read(in: gradesDir)?.courses["7101"]?.letter, "A")
        // the same account's newer grades are kept over an older snapshot
        GradeShare.write(GradeSnapshot(v: 1, at: 9_999_999, courses: ["7101": CourseGrade(period: "", letter: "B", pct: 85, at: 1, src: "schoology", series: [], changes: [])], account: mine), to: gradesDir)
        var again = AppData()
        try SnapshotImport.apply(try SnapshotImport.decode(file()), to: &again, assets: assetsDir, grades: gradesDir)
        XCTAssertEqual(GradeShare.read(in: gradesDir)?.courses["7101"]?.letter, "B")
    }

    func testRefusesAnythingElse() {
        XCTAssertThrowsError(try SnapshotImport.decode(file(format: "something-else")))
        XCTAssertThrowsError(try SnapshotImport.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try SnapshotImport.decode(Data(count: SnapshotImport.maxBytes + 1)))
    }
}
