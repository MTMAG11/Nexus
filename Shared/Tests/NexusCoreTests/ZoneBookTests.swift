import XCTest
@testable import NexusCore

final class ZoneBookTests: XCTestCase {
    private struct Doc: Decodable {
        struct Search: Decodable { var q: String, now: Date, first: [String], has: [String]?, not: [String]? }
        struct Shown: Decodable { var id: String, now: Date, city: String, detail: String, offset: String, short: String }
        var search: [Search], shown: [Shown]
    }
    func testSharedVectors() throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/time-zone-vectors.json")
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601; let doc = try decoder.decode(Doc.self, from: Data(contentsOf: url))
        for v in doc.search {
            let got = ZoneBook.search(v.q, now: v.now).map(\.id)
            XCTAssertEqual(Array(got.prefix(v.first.count)), v.first, v.q); if v.first.isEmpty { XCTAssertTrue(got.isEmpty, v.q) }
            for id in v.has ?? [] { XCTAssertTrue(got.contains(id), "\(v.q) finds \(id)") }
            for id in v.not ?? [] { XCTAssertFalse(got.contains(id), "\(v.q) does not find \(id)") }
            XCTAssertEqual(Set(got).count, got.count, v.q)
        }
        for v in doc.shown {
            let p = try XCTUnwrap(ZoneBook.find(v.id), v.id)
            XCTAssertEqual([p.city, p.detail(v.now), p.offsetText(v.now), p.short(v.now)], [v.city, v.detail, v.offset, v.short], v.id)
        }
    }
    func testEveryPlaceIsKnownHere() {
        XCTAssertGreaterThan(ZoneBook.all.count, 400); XCTAssertEqual(Set(ZoneBook.all.map(\.id)).count, ZoneBook.all.count)
        for p in ZoneBook.all { XCTAssertFalse(p.city.isEmpty || p.country.isEmpty, p.id); XCTAssertEqual(ZoneBook.search(p.city, now: Date()).contains { $0.id == p.id }, true, p.id) }
        for id in TimeZone.knownTimeZoneIdentifiers { XCTAssertNotNil(ZoneBook.find(id), id) }
        XCTAssertNil(ZoneBook.find("Mars/Base")); XCTAssertNil(ZoneBook.find(nil))
    }
    func testAFixedOffsetIsWhatItSays() throws {
        for (q, hours) in [("GMT-8", -8), ("GMT+3", 3), ("utc+14", 14), ("-12", -12)] {
            let p = try XCTUnwrap(ZoneBook.search(q, now: Date()).last); XCTAssertTrue(p.id.hasPrefix("Etc/"), p.id); XCTAssertEqual(p.offset(Date()), hours * 3600, q)
        }
    }
    /// A deadline written as 23:59 stays 23:59 at school on both sides of a change of the clocks.
    func testDeadlinesKeepTheSchoolsClockThroughSummerTime() throws {
        var d = AppData(); var link = SourceState(firstSeen: Date(timeIntervalSince1970: 0)); link.wall = "2027-03-13T23:59"; var a = Assignment(title: "Before"); a.sources["browserExtension"] = link; var b = Assignment(title: "After"); link.wall = "2027-03-15T23:59"; b.sources["browserExtension"] = link
        d.assignments = [a, b]; SchoolTime.setZone(ZoneBook.search("PST", now: Date()).first?.id, in: &d)
        let iso = ISO8601DateFormatter(); XCTAssertEqual(d.assignments.compactMap(\.dueDate).map(iso.string), ["2027-03-14T07:59:00Z", "2027-03-16T06:59:00Z"])
    }

    // MARK: The chosen zone travels

    private let account = SyncAccount(host: "school.schoology.com", userId: "1")
    private func linked() -> AppData { var d = AppData(); d.syncLink = SyncLink(account: account, now: Date(timeIntervalSince1970: 0)); return d }
    private func change(_ d: inout AppData, at s: Double, _ f: (inout AppData, Date) -> Void) { let was = d, now = Date(timeIntervalSince1970: s); f(&d, now); SharedSync.capture(before: was, after: &d, replica: "desk-1", now: now) }
    private func zoneValue(_ d: AppData) -> SharedValue? { d.sharedValues.first { $0.field == "zone" } }

    func testAChoiceIsToldAndAGuessIsNot() {
        var d = linked(); change(&d, at: 100) { d, _ in SchoolTime.guess("Asia/Kolkata", in: &d) }; XCTAssertNil(zoneValue(d))
        change(&d, at: 200) { d, n in SchoolTime.setZone("America/Los_Angeles", in: &d, now: n) }
        XCTAssertEqual(zoneValue(d)?.value, .string("America/Los_Angeles")); XCTAssertEqual(zoneValue(d)?.at.ms, 200_000)
        let before = d.sharedValues; change(&d, at: 300) { d, _ in d.preferences.onboardingDone = true }; XCTAssertEqual(d.sharedValues, before, "told once")
    }
    /// Chosen before this version, or before the account was connected.
    func testAnEarlierChoiceIsToldWithItsOwnTime() {
        var d = AppData(); SchoolTime.setZone("America/Chicago", in: &d, now: Date(timeIntervalSince1970: 50)); d.syncLink = SyncLink(account: account, now: Date())
        change(&d, at: 900) { d, _ in d.preferences.onboardingDone = true }
        XCTAssertEqual(zoneValue(d)?.at.ms, 50_000)
        // One from the other side that is newer stays.
        SharedSync.merge(&d.sharedValues, [WireValue(key: LookSync.lookKey, field: "zone", value: .string("America/New_York"), at: Stamp(ms: 60_000, by: "ext-1"))], account: account.scope)
        LookSync.project(&d, now: Date(timeIntervalSince1970: 1000)); change(&d, at: 1001) { d, _ in d.preferences.onboardingDone = false }
        XCTAssertEqual(d.preferences.schoolTimeZone, "America/New_York"); XCTAssertEqual(zoneValue(d)?.value, .string("America/New_York"))
    }
    func testTheOtherSidesChoiceMovesDeadlinesAndLaterWins() {
        var d = linked(); var s = SourceState(firstSeen: Date(timeIntervalSince1970: 0)); s.wall = "2026-12-16T23:59"; var a = Assignment(title: "Essay"); a.sources["browserExtension"] = s; d.assignments = [a]
        func take(_ z: JSONValue, _ ms: Int64) { _ = SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: [WireValue(key: LookSync.lookKey, field: "zone", value: z, at: Stamp(ms: ms, by: "ext-1"))]), in: &d, replica: "desk-1", now: Date(timeIntervalSince1970: 5000)) }
        take(.string("America/Los_Angeles"), 1000); XCTAssertEqual(d.assignments[0].dueDate, ISO8601DateFormatter().date(from: "2026-12-17T07:59:00Z"))
        take(.string("America/New_York"), 500); XCTAssertEqual(d.preferences.schoolTimeZone, "America/Los_Angeles", "older")
        take(.null, 2000); XCTAssertEqual(d.preferences.schoolTimeZone, "America/Los_Angeles", "nothing chosen there clears nothing here")
        take(.string("Mars/Base"), 3000); XCTAssertEqual(d.preferences.schoolTimeZone, "America/Los_Angeles")
    }
    func testUndoingAChoiceStays() {
        var d = linked(); change(&d, at: 100) { d, n in SchoolTime.setZone("America/Los_Angeles", in: &d, now: n) }; let first = d.preferences
        change(&d, at: 200) { d, n in SchoolTime.setZone("America/New_York", in: &d, now: n) }
        change(&d, at: 300) { d, _ in d.preferences = first }; change(&d, at: 400) { d, _ in d.preferences.onboardingDone = true }
        XCTAssertEqual(d.preferences.schoolTimeZone, "America/Los_Angeles"); XCTAssertEqual(zoneValue(d)?.value, .string("America/Los_Angeles")); XCTAssertEqual(zoneValue(d)?.at.ms, 300_000)
        change(&d, at: 500) { d, _ in SchoolTime.setZone(nil, in: &d) }; change(&d, at: 600) { d, _ in d.preferences.onboardingDone = false }
        XCTAssertNil(d.preferences.schoolTimeZone); XCTAssertEqual(zoneValue(d)?.value, .null)
    }
}
