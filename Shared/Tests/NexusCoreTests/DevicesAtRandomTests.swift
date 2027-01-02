import XCTest
@testable import NexusCore

/// Three devices of one student, for weeks: each is changed at random, and the place between them fails in every way a shared folder can. A number decides everything, so each run can be had again.
/// In the end all three say the same, and nothing is missing that nobody deleted.
@CoreActor final class DevicesAtRandomTests: XCTestCase {
    nonisolated(unsafe) private let kit = DeviceExchangeTests.kit()
    override func tearDown() { kit.tearDown() }
    private struct Dice { var s: UInt64; init(_ n: UInt64) { s = n &* 0x9E37_79B9_7F4A_7C15 | 1 }; mutating func roll(_ n: Int) -> Int { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Int(s % UInt64(n)) } }
    private struct Cut: Error {}

    private func state(_ d: AppData) -> [String] {
        var l: [String] = []
        for x in d.tasks where x.deletedAt == nil { l.append("task \(x.id) \(x.title)|\(x.notes)|\(x.isCompleted)|\(x.priority)") }
        for x in d.events where x.deletedAt == nil { l.append("event \(x.id) \(x.title)|\(x.location)") }
        for x in d.projects { l.append("project \(x.id) \(x.name)|\(x.notes)|\(x.archived)") }
        for x in d.notes { l.append("note \(x.id) \(x.title)|\(x.body)") }
        for x in d.assignments { l.append("work \(x.title)|\(x.isCompleted)") }
        for x in d.courses { l.append("course \(x.nickname ?? "")|\(x.colorHex)") }
        return l.sorted()
    }
    private func play(_ seed: UInt64, steps: Int) async throws {
        var dice = Dice(seed); let t = DeviceExchangeTests.Memory(), all = [try kit.device(), try kit.device(), try kit.device()]; var kept = Set<UUID>(), n = 0, older: [String: Data] = [:]
        try all[0].store.mutate { ExtensionImport.apply(self.kit.work(), to: &$0) }
        func change(_ d: DeviceExchangeTests.Device) throws {
            n += 1; let what = dice.roll(14), pick = dice.roll(1000), text = "\(seed).\(n)"
            try d.store.mutate { a in
                let tasks = a.tasks.indices.filter { a.tasks[$0].deletedAt == nil }, events = a.events.indices.filter { a.events[$0].deletedAt == nil }
                switch what {
                case 0, 1: let x = TaskItem(title: "Task " + text); a.tasks.append(x); kept.insert(x.id)
                case 2: let x = EventItem(title: "Event " + text, start: Date(), end: Date()); a.events.append(x); kept.insert(x.id)
                case 3: let x = Project(name: "Project " + text); a.projects.append(x); kept.insert(x.id)
                case 4: let x = Note(title: "Note " + text); a.notes.append(x); kept.insert(x.id)
                case 5 where !tasks.isEmpty: a.tasks[tasks[pick % tasks.count]].title = "Renamed " + text
                case 6 where !tasks.isEmpty: let i = tasks[pick % tasks.count]; a.tasks[i].completedAt = a.tasks[i].completedAt == nil ? Date() : nil
                case 7 where !tasks.isEmpty: a.tasks[tasks[pick % tasks.count]].notes = "Words " + text
                case 8 where !events.isEmpty: a.events[events[pick % events.count]].location = "Room " + text
                case 9 where !a.notes.isEmpty: a.notes[pick % a.notes.count].body += " " + text
                case 10 where !a.assignments.isEmpty: a.assignments[0].completedAt = a.assignments[0].completedAt == nil ? Date() : nil; a.assignments[0].completionOrigin = .you
                case 11 where !a.courses.isEmpty: a.courses[0].nickname = "Bio " + text
                // Deleted for good or for now: whatever another device does with it meanwhile, all have to agree.
                case 12:
                    switch pick % 4 {
                    case 0 where !tasks.isEmpty: let i = tasks[pick % tasks.count]; a.tasks[i].deletedAt = Date(); kept.remove(a.tasks[i].id)
                    case 1 where !events.isEmpty: let i = events[pick % events.count]; a.events[i].deletedAt = Date(); kept.remove(a.events[i].id)
                    case 2 where !a.projects.isEmpty: kept.remove(a.projects.remove(at: pick % a.projects.count).id)
                    case 3 where !a.notes.isEmpty: kept.remove(a.notes.remove(at: pick % a.notes.count).id)
                    default: break
                    }
                case 13: let l = Deleted.list(a).sorted { $0.title < $1.title }; if let x = l.isEmpty ? nil : l[pick % l.count] { _ = Deleted.restore(x.id, in: &a) }
                default: break
                }
            }
        }
        for _ in 0..<steps {
            let d = all[dice.roll(3)]; if dice.roll(3) > 0 { try change(d); continue }
            switch dice.roll(8) {
            case 0: let after = dice.roll(4); var k = 0; t.during = { _ in k += 1; if k > after { throw Cut() } }      // the connection goes in the middle
            case 1: t.cut = true                                                                                    // half a file arrives
            case 2: if let f = t.files.keys.sorted().first { older[f] = older[f] ?? t.files[f] }
            case 3: for (f, x) in older { t.files[f] = x }; older = [:]                                             // an old copy comes back
            case 4: if let f = t.files.keys.sorted().last { t.files[f] = nil }                                       // a file is gone
            default: break
            }
            do { try await kit.sync(d, t) } catch is Cut {} ; t.during = nil; t.cut = false
        }
        for _ in 0..<4 { for d in all { let r = try await kit.sync(d, t); XCTAssertEqual(r.foreign, 0, "run \(seed)") } }
        let a = state(all[0].store.data); for d in all.dropFirst() { let b = state(d.store.data); XCTAssertEqual(a, b, "run \(seed): \(Set(a).symmetricDifference(b).sorted().prefix(4))") }
        for d in all { let x = d.store.data, there = Set(x.tasks.filter { $0.deletedAt == nil }.map(\.id) + x.events.filter { $0.deletedAt == nil }.map(\.id) + x.projects.map(\.id) + x.notes.map(\.id)); XCTAssertTrue(kept.isSubset(of: there), "run \(seed): \(kept.subtracting(there).count) missing") }
        for d in all { let r = try await kit.sync(d, t); XCTAssertFalse(r.changed, "run \(seed): it comes to rest") }
    }
    func testThreeDevicesAtRandom() async throws { for seed in 1...UInt64(ProcessInfo.processInfo.environment["NEXUS_RUNS"] ?? "12")! { try await play(seed, steps: 120) } }
}
