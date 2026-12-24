import XCTest
@testable import NexusCore

/// Bringing events saved by earlier versions over to written times. Every value is compared, and running it twice changes nothing.
final class EventMigrationTests: XCTestCase {
    private var original: TimeZone!
    private var url: URL!
    private let india = TimeZone(identifier: "Asia/Kolkata")!, seattle = TimeZone(identifier: "America/Los_Angeles")!
    override func setUp() { original = NSTimeZone.default; url = T.temporaryDirectory().appendingPathComponent("nexus.sqlite") }
    override func tearDown() { NSTimeZone.default = original; try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    private func at(_ text: String, _ zone: TimeZone) -> Date { WallTime(text)!.instant(in: zone) }
    private func fixtures(_ zone: TimeZone) -> [EventItem] {
        var club = EventItem(title: "Club", start: at("2026-10-05T16:00", zone), end: at("2026-10-05T17:00", zone))
        club.recurrence = RecurrenceRule(frequency: .weekly); club.recurrence?.until = at("2027-01-18T16:00", zone).addingTimeInterval(-1)     // "this and following" ended it
        club.skipped = [at("2026-12-28T16:00", zone)]
        let trip = EventItem(title: "Trip", start: at("2026-12-25", zone), end: at("2026-12-27", zone), allDay: true)
        var gone = EventItem(title: "Gone", start: at("2026-12-01T09:00", zone), end: at("2026-12-01T10:00", zone)); gone.deletedAt = Date(timeIntervalSince1970: 1_800_000_000)
        var feed = EventItem(title: "Webinar", start: at("2026-12-23T18:00", .gmt), end: at("2026-12-23T19:00", .gmt)); feed.source = .ical; feed.externalKey = "u"
        return [club, trip, gone, feed]
    }
    /// A database exactly as 1.4.3.1 leaves it: events with moments only.
    private func old(_ events: [EventItem], school: String?, shared: [WireValue] = []) throws {
        let account = SyncAccount(host: "a.schoology.com", userId: "1")
        let store = try Store(url: url, migrations: Array(Migration.all.prefix(6)))
        try store.mutate(stamping: false) {
            $0.preferences.schoolTimeZone = school
            if !shared.isEmpty { $0.syncLink = SyncLink(account: account, now: Date()); $0.sharedValues = shared.map { SharedValue(account: account.scope, $0) } }
        }
        let db = try SQLiteDB(path: url.path)
        for e in events {
            XCTAssertNil(e.wall)
            try db.query("INSERT INTO records (kind, id, json) VALUES ('event', ?, ?)", [e.id.uuidString, try JSONEncoder().encode(e)])
        }
    }
    private func onDisk() throws -> [EventItem] { try SQLiteDB(path: url.path, readOnly: true).query("SELECT json FROM records WHERE kind='event' ORDER BY rowid").map { try JSONDecoder().decode(EventItem.self, from: $0[0]) } }

    func testOnTheSchoolsClockEverythingKeepsItsMomentAndText() throws {
        NSTimeZone.default = seattle
        let before = fixtures(seattle)
        try old(before, school: "America/Los_Angeles")
        let store = try Store(url: url)
        XCTAssertEqual(store.data.events.map(\.title), before.map(\.title))
        XCTAssertEqual(store.data.events.map(\.start), before.map(\.start))
        XCTAssertEqual(store.data.events.map(\.end), before.map(\.end))
        XCTAssertEqual(store.data.events.map(\.skipped), before.map(\.skipped))
        XCTAssertEqual(store.data.events.map(\.deletedAt), before.map(\.deletedAt))
        XCTAssertEqual(store.data.events.map { $0.wall?.start.description }, ["2026-10-05T16:00", "2026-12-25T00:00", "2026-12-01T09:00", nil])
        XCTAssertEqual(store.data.events[0].wall?.until?.description, "2027-01-17", "the repeat it ended before does not come back")
        XCTAssertTrue(EventClock.unconfirmed(store.data).isEmpty, "nothing to ask")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("pre-migration-v6.sqlite").path), "an untouched copy is kept")
        let once = try onDisk()
        XCTAssertEqual(try Store(url: url).data.events, store.data.events)
        XCTAssertEqual(try onDisk(), once, "opening again changes nothing")
        var again = store.data; DataRepair.toSchema7(&again); XCTAssertEqual(again, store.data)
    }

    func testTextSharedWithTheExtensionSaysWhereItWasWritten() throws {
        // Written in Seattle, opened after flying to India: the extension's text settles it, and nobody is asked.
        let before = fixtures(seattle)
        var shared: [WireValue] = []
        for e in before.prefix(3) { for (f, v) in CalendarSync.fields(e, zone: seattle) { shared.append(WireValue(key: CalendarSync.eventKey(e.id), field: f, value: v, at: Stamp(ms: 1, by: "desk-1"))) } }
        try old(before, school: "America/Los_Angeles", shared: shared)
        NSTimeZone.default = india
        let store = try Store(url: url)
        XCTAssertEqual(store.data.events[0].wall?.start.description, "2026-10-05T16:00")
        XCTAssertEqual(store.data.events[0].wall?.skipped?.map(\.description), ["2026-12-28T16:00"])
        XCTAssertEqual(store.data.events[0].wall?.until?.description, "2027-01-17")
        XCTAssertEqual(store.data.events[0].start, before[0].start)
        XCTAssertEqual(store.data.events[3], before[3], "a moment from the feed is not touched")
        XCTAssertTrue(EventClock.unconfirmed(store.data).isEmpty)
    }

    func testWhatCannotBeKnownIsAskedAndEitherAnswerIsReversible() throws {
        let before = fixtures(seattle)
        try old(before, school: "America/Los_Angeles")
        NSTimeZone.default = india
        let store = try Store(url: url)
        let open = EventClock.unconfirmed(store.data)
        XCTAssertEqual(open.map(\.title), ["Club"], "not dates, deleted events or feed moments")
        XCTAssertEqual(open[0].wall?.start.description, "2026-10-06T04:30", "for now it reads as it has been reading on this Mac")
        XCTAssertEqual(EventClock.alternative(open[0], school: seattle)?.start.description, "2026-10-05T16:00")
        var other = store.data
        EventClock.confirm(asShown: false, in: &other)
        XCTAssertEqual(other.events[0].start, before[0].start, "the original moment is back")
        XCTAssertEqual(other.events[0].wall?.end.description, "2026-10-05T17:00")
        XCTAssertEqual(other.events[0].wall?.skipped?.map(\.day.description), ["2026-12-28"])
        XCTAssertEqual(other.events[0].wall?.until?.description, "2027-01-17")
        var same = store.data
        EventClock.confirm(asShown: true, in: &same)
        XCTAssertEqual(same.events[0].wall?.start.description, "2026-10-06T04:30")
        XCTAssertTrue(EventClock.unconfirmed(same).isEmpty && EventClock.unconfirmed(other).isEmpty)
    }

    func testAnOlderBackupIsBroughtOverAndANewOneComesBackInAnyZone() throws {
        NSTimeZone.default = seattle
        let store = try Store(url: url)
        try store.mutate { $0.events = self.fixtures(self.seattle) }
        let folder = url.deletingLastPathComponent(), file = folder.appendingPathComponent("new.nexusbackup")
        try Backup.export(store, to: file)
        // The same backup as 1.4.3.1 would have written it.
        var older = try JSONDecoder().decode(BackupFile.self, from: Data(contentsOf: file))
        older.schemaVersion = 6
        for i in older.data.events.indices { older.data.events[i].wall = nil; older.data.events[i].recurrence?.weekStart = nil }
        let olderFile = folder.appendingPathComponent("old.nexusbackup")
        try JSONEncoder().encode(older).write(to: olderFile)
        let wanted = store.data.events.map(\.wall)
        let from6 = try Store(url: folder.appendingPathComponent("b.sqlite"))
        try Backup.restore(olderFile, into: from6, safetyDirectory: folder)
        XCTAssertEqual(from6.data.events.map { $0.wall?.start }, wanted.map { $0?.start }); XCTAssertEqual(from6.data.events.map { $0.wall?.skipped }, wanted.map { $0?.skipped })
        NSTimeZone.default = india
        let from7 = try Store(url: folder.appendingPathComponent("c.sqlite"))
        try Backup.restore(file, into: from7, safetyDirectory: folder)
        XCTAssertEqual(from7.data.events.map(\.wall), wanted)
        XCTAssertEqual(WallTime(from7.data.events[0].start, zone: india).description, "2026-10-05T16:00", "16:00 is 16:00 here too")
    }

    func testChangingTheSchoolsZoneKeepsWhatWasWritten() throws {
        NSTimeZone.default = india
        let store = try Store(url: url)
        try store.mutate { $0.events = [EventItem(title: "Practice", start: self.at("2026-12-23T16:00", self.india), end: self.at("2026-12-23T17:00", self.india))] }
        try store.mutate { SchoolTime.setZone("America/Los_Angeles", in: &$0) }
        XCTAssertEqual(store.data.events[0].wall?.start.description, "2026-12-23T16:00")
        XCTAssertEqual(store.data.events[0].start, at("2026-12-23T16:00", seattle), "16:00 at school")
        try store.mutate { $0.events[0].start = self.at("2026-12-23T15:00", self.seattle) }
        XCTAssertEqual(store.data.events[0].wall?.start.description, "2026-12-23T15:00")
        XCTAssertEqual(try Store(url: url).data.events, store.data.events)
    }
}
