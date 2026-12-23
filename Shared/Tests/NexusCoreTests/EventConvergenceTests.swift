import XCTest
@testable import NexusCore

/// Three devices in three time zones change the same events, and what they tell each other arrives late, twice, out of order or only in
/// part. Once everything has arrived they must agree on what is written, and repeating it must change nothing.
final class EventConvergenceTests: XCTestCase {
    private var folder: URL!
    private var original: TimeZone!
    private let account = SyncAccount(host: "a.schoology.com", userId: "101")
    private let zones = ["America/Los_Angeles", "Asia/Kolkata", "Pacific/Auckland"]

    override func setUp() {
        original = NSTimeZone.default
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("converge-\(UUID().uuidString)")
    }
    override func tearDown() { NSTimeZone.default = original; try? FileManager.default.removeItem(at: folder) }

    private struct Random: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    }

    private func wire(_ store: Store) -> [WireValue] { store.data.sharedValues.map { WireValue(key: $0.key, field: $0.field, value: $0.value, at: $0.at) } }
    /// What an event says, without this device's own moments.
    private func written(_ store: Store) -> [String] {
        store.data.events.filter { $0.deletedAt == nil }.map { e in
            let w = e.wall!
            return "\(e.id) \(e.title) \(w.start) \(w.end) \(e.allDay) skip \((w.skipped ?? []).map(\.description).sorted()) until \(w.until?.description ?? "-") \(e.recurrence.map { "\($0.frequency) \($0.weekdays ?? [])" } ?? "once")"
        }.sorted()
    }

    func testThreeDevicesAgreeHoweverTheirExchangeIsInterrupted() throws {
        for seed in 1...12 as ClosedRange<UInt64> {
            var random = Random(state: seed)
            let stores = try zones.indices.map { i -> Store in
                NSTimeZone.default = TimeZone(identifier: zones[i])!
                let store = try Store(url: folder.appendingPathComponent("\(seed)-\(i)/nexus.sqlite"))
                try store.mutate { d in
                    d.syncLink = SyncLink(account: self.account, now: Date())
                    // Half the runs know the school's zone; the others go by each device's own.
                    if seed % 2 == 0 { d.preferences.schoolTimeZone = "America/Los_Angeles" }
                }
                return store
            }
            func on(_ i: Int) -> Store { NSTimeZone.default = TimeZone(identifier: zones[i])!; stores[i].readClock(); return stores[i] }
            func deliver(from a: Int, to b: Int, part: Double) throws {
                var values = wire(on(a)).shuffled(using: &random)
                values = Array(values.prefix(Int((Double(values.count) * part).rounded(.up))))
                let store = on(b)
                for chunk in stride(from: 0, to: values.count, by: 3).map({ Array(values[$0..<min($0 + 3, values.count)]) }) {
                    let batch = SyncBatch(account: account, replica: "device-\(a)", link: false, values: chunk)
                    try store.mutate { _ = SharedSync.receive(batch, in: &$0, replica: store.replica, now: Date()) }
                }
            }

            let day = LocalDate(year: 2027, month: 3, day: 9)
            for i in zones.indices {
                try on(i).mutate { d in
                    var e = EventItem(title: "Club \(i)", start: Date(), end: Date())
                    e.wall = EventWall(start: WallTime(day, minute: 16 * 60), end: WallTime(day, minute: 17 * 60 + 15))
                    e.recurrence = RecurrenceRule(frequency: .weekly); e.recurrence?.weekdays = [3, 5]
                    d.events.append(e)
                    var trip = EventItem(title: "Trip \(i)", start: Date(), end: Date(), allDay: true)
                    trip.wall = EventWall(start: WallTime(day), end: WallTime(day.adding(days: 2)))
                    d.events.append(trip)
                }
            }
            for _ in 0..<14 {
                let i = Int.random(in: 0..<3, using: &random), store = on(i)
                if let e = store.data.events.filter({ $0.deletedAt == nil }).randomElement(using: &random) {
                    let weeks = Int.random(in: 0..<5, using: &random), at = e.wall!.start.adding(minutes: weeks * 7 * 1440)
                    let scope = RepeatScope.allCases.randomElement(using: &random)!
                    let occurrence = e.recurrence == nil ? nil : at
                    switch Int.random(in: 0..<4, using: &random) {
                    case 0: try store.mutate { EventSeries.move(e.id, occurrence: occurrence, days: 1, minutes: e.allDay ? 0 : 45, scope: scope, in: &$0) }
                    case 1: try store.mutate { EventSeries.delete(e.id, occurrence: occurrence, scope: e.recurrence == nil ? .all : .this, in: &$0) }
                    case 2: try store.mutate { EventSeries.change(e.id, occurrence: occurrence, scope: scope, in: &$0) { $0.title += "!" } }
                    default: try store.mutate { EventSeries.change(e.id, occurrence: nil, scope: .all, in: &$0) { $0.location = "Room \(i)" } }
                    }
                }
                let a = Int.random(in: 0..<3, using: &random), b = (a + Int.random(in: 1...2, using: &random)) % 3
                try deliver(from: a, to: b, part: [0.2, 0.6, 1].randomElement(using: &random)!)
            }
            for _ in 0..<2 { for a in 0..<3 { for b in 0..<3 where a != b { try deliver(from: a, to: b, part: 1) } } }
            let result = written(stores[0])
            XCTAssertFalse(result.isEmpty)
            XCTAssertEqual(written(stores[1]), result, "seed \(seed)")
            XCTAssertEqual(written(stores[2]), result, "seed \(seed)")

            // Reopened somewhere else entirely, it still says the same, and hearing it all again changes nothing.
            NSTimeZone.default = TimeZone(identifier: "Europe/London")!
            let again = try Store(url: folder.appendingPathComponent("\(seed)-0/nexus.sqlite"))
            XCTAssertEqual(written(again), result, "seed \(seed) reopened")
            let batch = SyncBatch(account: account, replica: "device-1", link: false, values: wire(stores[1]))
            try again.mutate { _ = SharedSync.receive(batch, in: &$0, replica: again.replica, now: Date()) }
            XCTAssertEqual(written(again), result, "seed \(seed) told twice")
        }
    }
}
