import XCTest
@testable import NexusCore

final class SharedSyncTests: XCTestCase {
    private let host = "a.schoology.com"
    private var account: SyncAccount { SyncAccount(host: host, userId: "101") }
    private var root: URL!
    private var database: URL { root.appendingPathComponent("nexus.sqlite") }
    private var inbox: URL { root.appendingPathComponent("Inbox", isDirectory: true) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    // MARK: Helpers

    private func item(_ id: String, _ title: String, discussion: Bool = false) -> String {
        let path = discussion ? "course/1/materials/discussion/view" : "assignment"
        return #"{"schoologyId":"\#(id)","title":"\#(title)","url":"https://\#(host)/\#(path)/\#(id)","host":"\#(host)"}"#
    }
    private func payload(_ items: [String], user: String? = nil) throws -> ImportPayload {
        let who = user.map { #","account":{"host":"\#(host)","userId":"\#($0)"}"# } ?? ""
        return try ExtensionImport.decode(Data(#"{"format":"nexusdesk-import","formatVersion":1\#(who),"assignments":[\#(items.joined(separator: ","))]}"#.utf8))
    }
    private func store(_ items: [String] = []) throws -> Store {
        let store = try Store(url: database)
        if !items.isEmpty { try store.mutate { data in ExtensionImport.apply(try self.payload(items), to: &data) } }
        return store
    }
    private func key(_ id: String, _ space: String = "a") -> String { SharedSync.key(host: host, space: space, id: id) }
    private func value(_ id: String, _ done: Bool, _ ms: Int64, _ by: String = "ext-1") -> WireValue {
        WireValue(key: key(id), field: "done", value: .bool(done), at: Stamp(ms: ms, by: by))
    }
    private var now: Int64 { SharedSync.milliseconds(Date()) }
    private func ask(_ body: [String: Any]) throws -> BridgeHost.Response {
        BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: database, inbox: inbox)
    }
    private func request(_ values: [WireValue] = [], link: Bool = false, preview: Bool = false, user: String = "101") throws -> [String: Any] {
        ["type": "sync", "protocol": 1, "account": ["host": host, "userId": user], "replica": "ext-1", "link": link,
         "preview": preview, "values": try JSONSerialization.jsonObject(with: JSONEncoder().encode(values))]
    }
    private func drain(_ store: Store) throws {
        SyncQueue.process(inbox) { batch in
            try store.mutate { _ = SharedSync.receive(batch, in: &$0, replica: store.replica, now: Date()) }
        }
    }
    private func done(_ store: Store, _ id: String) -> Bool? {
        store.data.assignments.first { $0.schoologyID == id }?.isCompleted
    }
    private func toggle(_ store: Store, _ id: String, _ change: AssignmentActions.BulkChange) throws {
        let record = try XCTUnwrap(store.data.assignments.first { $0.schoologyID == id }).id
        try store.mutate { AssignmentActions.apply(change, to: [record], in: &$0) }
    }

    // MARK: The contract both products share

    func testSharedVectors() throws {
        struct Vectors: Decodable {
            struct Key: Decodable { var host, url, kind, id, key: String }
            struct Next: Decodable { var seen: Stamp?; var by: String; var now: Int64; var expect: Stamp }
            struct Merge: Decodable { var name: String; var local, incoming, expect: [WireValue] }
            var keys: [Key]; var nextStamp: [Next]; var merge: [Merge]
        }
        let file = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().appendingPathComponent("../../../Contracts/sync-vectors.json").standardized
        let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: file))
        for c in vectors.keys {
            var a = Assignment(title: "x")
            a.schoologyID = c.id; a.url = c.url
            XCTAssertEqual(SharedSync.key(for: a), c.key)
        }
        for c in vectors.nextStamp {
            XCTAssertEqual(SharedSync.nextStamp(after: c.seen, by: c.by, now: Date(timeIntervalSince1970: Double(c.now) / 1000)), c.expect)
        }
        for c in vectors.merge {
            var values: [SharedValue] = []
            SharedSync.merge(&values, c.local, account: "x")
            SharedSync.merge(&values, c.incoming, account: "x")
            SharedSync.merge(&values, c.incoming, account: "x")
            XCTAssertEqual(values.map(\.wire).sorted { $0.slot < $1.slot }, c.expect, c.name)
        }
    }

    // MARK: Identity

    func testADiscussionAndAnAssignmentWithOneNumberStayApart() throws {
        let both = [item("5550001", "Essay"), item("5550001", "Forum post", discussion: true)]
        let one = try store(both)
        XCTAssertEqual(one.data.assignments.map(\.title).sorted(), ["Essay", "Forum post"])
        var two = AppData()
        ExtensionImport.apply(try payload([both[0]]), to: &two)
        ExtensionImport.apply(try payload([both[1]]), to: &two)
        ExtensionImport.apply(try payload(both), to: &two)
        XCTAssertEqual(two.assignments.map(\.title).sorted(), ["Essay", "Forum post"])
        XCTAssertEqual(SharedSync.index(two).keys.sorted(), [key("5550001"), key("5550001", "d")])
    }

    // MARK: Desk's side

    func testNothingIsStampedBeforeLinking() throws {
        let store = try store([item("1111", "Lab")])
        try toggle(store, "1111", .complete)
        XCTAssertTrue(store.data.sharedValues.isEmpty)
    }

    func testLinkingKeepsBothSidesMarks() throws {
        let store = try store([item("1111", "Lab"), item("2222", "Essay"), item("3333", "Quiz")])
        try toggle(store, "1111", .complete)
        _ = try ask(request([value("2222", true, now - 5000)], link: true))
        XCTAssertNil(store.data.syncLink, "the bridge never writes the database")
        try drain(store)
        XCTAssertEqual(store.data.syncLink?.account, account)
        XCTAssertEqual([done(store, "1111"), done(store, "2222"), done(store, "3333")], [true, true, false])
        let reply = try ask(request())
        XCTAssertEqual(reply.linked, true)
        XCTAssertEqual(reply.values?.map(\.key), [key("1111"), key("2222")])
    }

    private func starred(_ id: String, _ on: Bool, _ ms: Int64) -> WireValue { WireValue(key: key(id), field: "star", value: .bool(on), at: Stamp(ms: ms, by: "ext-1")) }
    private func star(_ store: Store, _ id: String) -> Bool { Star.isOn(store.data.assignments.first { $0.schoologyID == id }?.priorityDay, now: Date(), zone: .current) }

    func testAStarTravelsBothWaysAndLeavesTheDoneMarkAlone() throws {
        let store = try store([item("1111", "Lab"), item("2222", "Essay")])
        try toggle(store, "1111", .priorityToday(Date()))
        _ = try ask(request([starred("2222", true, now - 5000)], link: true)); try drain(store)
        XCTAssertEqual([star(store, "1111"), star(store, "2222")], [true, true])
        XCTAssertEqual([done(store, "1111"), done(store, "2222")], [false, false])
        XCTAssertEqual(Set(try XCTUnwrap(ask(request()).values).map(\.slot)), [key("1111") + "|star", key("2222") + "|star"])
        try toggle(store, "2222", .complete)
        XCTAssertTrue(star(store, "2222"), "done work keeps its star, so taking it back brings both")
        try toggle(store, "2222", .priorityToday(nil))
        XCTAssertEqual(store.data.sharedValues.first { $0.key == key("2222") && $0.field == "star" }?.value, .bool(false))
        _ = try ask(request([starred("1111", false, now + 5000)])); try drain(store)
        XCTAssertEqual([star(store, "1111"), star(store, "2222")], [false, false])
        XCTAssertEqual(done(store, "2222"), true)
    }

    /// Until 2026-12-29 a star was for one day. Those had run out: they are not shared and do not come back.
    func testAStarFromBeforeStarsLastedIsNotShared() throws {
        let store = try store([item("1111", "Lab")])
        try toggle(store, "1111", .priorityToday(LocalDate(year: 2026, month: 11, day: 3).instant(minute: 720, in: .current)))
        _ = try ask(request(link: true)); try drain(store)
        XCTAssertFalse(star(store, "1111")); XCTAssertTrue(store.data.sharedValues.isEmpty)
    }

    func testEveryWayOfChangingAMarkIsStamped() throws {
        let store = try store([item("1111", "Lab")])
        try store.mutate { SharedSync.link(self.account, in: &$0, replica: "desk-t", now: Date()) }
        let before = store.data
        try toggle(store, "1111", .complete)
        let first = try XCTUnwrap(store.data.sharedValues.first)
        XCTAssertEqual(first.value, .bool(true))
        let ticked = store.data
        try store.mutate { UndoChange(before: before, after: ticked).revert(&$0) }   // Edit › Undo
        let second = try XCTUnwrap(store.data.sharedValues.first)
        XCTAssertEqual(second.value, .bool(false))
        XCTAssertGreaterThan(second.at, first.at)
        let record = try XCTUnwrap(store.data.assignments.first)
        var edited = record
        edited.completedAt = Date()
        try store.mutate { AssignmentActions.saveEdit(edited, base: record, in: &$0) }
        XCTAssertEqual(store.data.sharedValues.count, 1)
        XCTAssertEqual(store.data.sharedValues.first?.value, .bool(true))
    }

    func testAChangeFromTheExtensionIsAppliedOnceHoweverOftenItArrives() throws {
        let store = try store([item("1111", "Lab")])
        let tick = value("1111", true, now - 1000)
        _ = try ask(request([tick], link: true))
        try drain(store)
        let settled = store.data
        for _ in 0..<3 {
            _ = try ask(request([tick]))
        }
        XCTAssertTrue(SyncQueue.isEmpty(inbox), "nothing new, so nothing queued")
        try drain(store)
        XCTAssertEqual(store.data.assignments, settled.assignments)
    }

    func testTheLaterActionWinsAndAnOldTickCannotUndoAnUntick() throws {
        let store = try store([item("1111", "Lab")])
        let early = now - 60_000
        _ = try ask(request([value("1111", true, early)], link: true))
        try drain(store)
        try toggle(store, "1111", .reopen)
        _ = try ask(request([value("1111", true, early)]))
        try drain(store)
        XCTAssertEqual(done(store, "1111"), false)
        _ = try ask(request([value("1111", true, now + 2000)]))
        try drain(store)
        XCTAssertEqual(done(store, "1111"), true)
    }

    func testChangesWaitWhileTheAppIsClosedAndMergeInTheQueue() throws {
        let store = try store([item("1111", "Lab"), item("2222", "Essay")])
        _ = try ask(request([value("1111", true, now - 3000)], link: true))
        _ = try ask(request([value("2222", true, now - 2000)], link: true))
        _ = try ask(request([value("1111", false, now - 1000)], link: true))
        try drain(store)
        XCTAssertEqual([done(store, "1111"), done(store, "2222")], [false, true])
    }

    func testAnUnreadableQueueFileIsDroppedAndAFailedSaveIsKept() throws {
        let store = try store([item("1111", "Lab")])
        _ = try ask(request([value("1111", true, now - 1000)], link: true))
        try Data("{".utf8).write(to: inbox.appendingPathComponent("Sync/zz-broken.json"))
        SyncQueue.process(inbox) { _ in throw StoreError("disk full") }
        XCTAssertFalse(SyncQueue.isEmpty(inbox))
        try drain(store)
        XCTAssertEqual(done(store, "1111"), true)
        XCTAssertTrue(SyncQueue.isEmpty(inbox))
    }

    func testWorkImportedLaterTakesTheMarkAlreadyMade() throws {
        let store = try store()
        _ = try ask(request([value("1111", true, now - 1000)], link: true))
        try drain(store)
        try store.mutate { ExtensionImport.apply(try self.payload([self.item("1111", "Lab")], user: "101"), to: &$0) }
        XCTAssertEqual(done(store, "1111"), true)
    }

    func testCompletionOnHandInIsNotSent() throws {
        let store = try store()
        try store.mutate { data in
            data.preferences.completeWhenSubmitted = true
            SharedSync.link(self.account, in: &data, replica: "desk-t", now: Date())
        }
        let handed = item("1111", "Lab").dropLast() + #","submission":"submitted"}"#
        try store.mutate { ExtensionImport.apply(try self.payload([String(handed)]), to: &$0) }
        XCTAssertEqual(done(store, "1111"), true)
        XCTAssertTrue(store.data.sharedValues.allSatisfy { !$0.key.hasPrefix("sgy:") })
    }

    // MARK: Accounts

    func testALinkedDeskRefusesAnotherAccount() throws {
        let store = try store([item("1111", "Lab")])
        _ = try ask(request([], link: true))
        try drain(store)
        let other = try ask(request([value("1111", true, now - 1000)], user: "202"))
        XCTAssertEqual(other.code, "other-account")
        XCTAssertNil(other.values)
        let body: [String: Any] = ["type": "import", "payload": try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(payload([item("9999", "Theirs")], user: "202")))]
        XCTAssertEqual(try ask(body).code, "other-account")
        var run: SyncRun?
        try store.mutate { run = ExtensionImport.apply(try self.payload([self.item("9999", "Theirs")], user: "202"), to: &$0) }
        XCTAssertEqual(run?.status, .failed)
        XCTAssertEqual(store.data.assignments.count, 1)
        var copy = store.data
        XCTAssertFalse(SharedSync.receive(SyncBatch(account: SyncAccount(host: host, userId: "202"), replica: "ext-1", link: true,
                                                    values: [value("1111", true, now)]), in: &copy, replica: "desk-t", now: Date()))
        XCTAssertEqual(copy, store.data)
    }

    func testUnlinkingThenLinkingAnotherAccountCarriesNoMarksAcross() throws {
        let store = try store([item("1111", "Lab")])
        _ = try ask(request([value("1111", true, now - 1000)], link: true))
        try drain(store)
        try store.mutate { $0.syncLink = nil }
        XCTAssertEqual(try ask(request()).code, "not-linked")
        let preview = try ask(request(preview: true, user: "202"))
        XCTAssertEqual(preview.values, [])
        _ = try ask(request([], link: true, user: "202"))
        try drain(store)
        XCTAssertEqual(store.data.syncLink?.account.userId, "202")
        XCTAssertEqual(try ask(request(user: "202")).values, [])
    }

    // MARK: Protocol

    func testPreviewChangesNothing() throws {
        let store = try store([item("1111", "Lab")])
        try toggle(store, "1111", .complete)
        let reply = try ask(request(preview: true))
        XCTAssertEqual(reply.linked, false)
        XCTAssertEqual(reply.values?.map(\.key), [key("1111")])
        XCTAssertEqual(reply.unmatched, 0)
        XCTAssertTrue(SyncQueue.isEmpty(inbox))
        XCTAssertEqual(try ask(["type": "ping"]).protocols, ["sync": SharedSync.protocolVersion])
    }

    func testBadRequestsAreRefused() throws {
        _ = try store([item("1111", "Lab")])
        XCTAssertEqual(try ask(request()).code, "not-linked")
        var newer = try request(link: true)
        newer["protocol"] = SharedSync.protocolVersion + 1
        XCTAssertEqual(try ask(newer).code, "version")
        XCTAssertFalse(try ask(request([value("1111", true, now + 3 * SharedSync.maxFuture)], link: true)).ok, "a stamp far ahead")
        let elsewhere = WireValue(key: "sgy:b.schoology.com/a/1111", field: "done", value: .bool(true), at: Stamp(ms: 1, by: "ext-1"))
        XCTAssertFalse(try ask(request([elsewhere], link: true)).ok, "another school's key")
        let text = WireValue(key: key("1111"), field: "done", value: .string("yes"), at: Stamp(ms: 1, by: "ext-1"))
        XCTAssertFalse(try ask(request([text], link: true)).ok)
        XCTAssertTrue(SyncQueue.isEmpty(inbox))
    }

    func testLargeSetsArrivesInPages() throws {
        let store = try store()
        let many = (0..<3200).map { value(String(100_000 + $0), true, now - 1000) }
        _ = try ask(request(many, link: true))
        try drain(store)
        var got: [WireValue] = [], after: String?
        repeat {
            var body = try request()
            if let after { body["after"] = after }
            let reply = try ask(body)
            XCTAssertLessThan(try JSONEncoder().encode(reply).count, BridgeHost.maxReplyBytes)
            got += reply.values ?? []
            after = reply.next
        } while after != nil
        XCTAssertEqual(Set(got.map(\.key)).count, 3200)
    }

    // MARK: Backups and older data

    func testRestoringAnOlderBackupSendsNothingAndLosesNoMark() throws {
        let store = try store([item("1111", "Lab")])
        _ = try ask(request([], link: true))
        try drain(store)
        let file = root.appendingPathComponent("old.nexusbackup")
        try Backup.export(store, to: file)
        try toggle(store, "1111", .complete)
        let stamped = store.data.sharedValues
        try Backup.restore(file, into: store, safetyDirectory: root.appendingPathComponent("Backups"))
        XCTAssertEqual(store.data.sharedValues.map(\.wire), stamped.map(\.wire))
        XCTAssertEqual(done(store, "1111"), true)
        XCTAssertEqual(store.data.syncLink?.account, account)
    }

    func testABackupWithoutNewerKindsStillOpens() throws {
        let data = try JSONDecoder().decode(AppData.self, from: Data(#"{"tasks":[],"assignments":[]}"#.utf8))
        XCTAssertNil(data.syncLink)
        XCTAssertTrue(data.timetables.isEmpty)
    }

    func testLinkAndValuesSurviveReopening() throws {
        var name = ""
        do {
            let store = try store([item("1111", "Lab")])
            _ = try ask(request([value("1111", true, now - 1000)], link: true))
            try drain(store)
            name = store.replica
        }
        let again = try Store(url: database)
        XCTAssertEqual(again.data.syncLink?.account, account)
        XCTAssertEqual(again.data.sharedValues.count, 1)
        XCTAssertEqual(again.replica, name)
    }

    /// Used by NexusExtension/tests/e2e/desk_sync.py to make a change "in Desk" while the app is closed.
    /// Does nothing unless both variables are set, and only ever touches the folder they name.
    func testEndToEndDeskChange() throws {
        let env = ProcessInfo.processInfo.environment
        guard let home = env["NEXUS_E2E_HOME"], let change = env["NEXUS_E2E_CHANGE"] else { return }
        let parts = change.split(separator: ":").map(String.init)
        let store = try Store(url: URL(fileURLWithPath: home).appendingPathComponent("nexus.sqlite"))
        // A schedule put away as the app does it: timetable:archive:<first day>, or renamed: timetable:rename:<first day>:<name>
        if parts[0] == "timetable" {
            try store.mutate { data in
                guard let i = data.timetables.firstIndex(where: { $0.start.description == parts[2] }) else { return }
                if parts[1] == "archive" { data.timetables[i].archivedAt = Date() } else { data.timetables[i].name = parts[3] }
                data.timetables[i].modifiedAt = Date()
            }
            return
        }
        // Calendar changes: event:add:Title, event:rename:Old:New, event:delete:Title, event:move:Title:days
        if parts[0] == "event" {
            let cal = Calendar.current
            let day = cal.startOfDay(for: Date())
            try store.mutate { data in
                switch parts[1] {
                case "add":
                    let start = cal.date(byAdding: .hour, value: 10, to: cal.date(byAdding: .day, value: 2, to: day)!)!
                    data.events.append(EventItem(title: parts[2], start: start, end: start.addingTimeInterval(3600)))
                case "rename":
                    if let i = data.events.firstIndex(where: { $0.title == parts[2] && $0.deletedAt == nil }) { data.events[i].title = parts[3]; data.events[i].modifiedAt = Date() }
                case "delete":
                    if let i = data.events.firstIndex(where: { $0.title == parts[2] && $0.deletedAt == nil }) { data.events[i].deletedAt = Date(); data.events[i].modifiedAt = Date() }
                case "move":
                    if let i = data.events.firstIndex(where: { $0.title == parts[2] && $0.deletedAt == nil }) { EventSeries.move(data.events[i].id, occurrence: nil, days: Int(parts[3]) ?? 0, minutes: 0, in: &data) }
                default: break
                }
            }
            return
        }
        // Appearance changes: course:<section id>:nickname|color|pinned:<value>, look:accent:<hex>, look:density:<name>, preset:delete:<id>
        if parts[0] == "course" {
            try store.mutate { data in
                guard let i = data.courses.firstIndex(where: { $0.schoologyIDs?.contains(parts[1]) == true }) else { return }
                switch parts[2] {
                case "nickname": data.courses[i].nickname = parts[3].isEmpty ? nil : parts[3]
                case "color": data.courses[i].colorHex = parts[3]
                case "pinned": data.courses[i].pinned = parts[3] == "true"
                default: break
                }
                data.courses[i].modifiedAt = Date()
            }
            return
        }
        if parts[0] == "look" {
            try store.mutate { data in
                var l = data.preferences.look ?? LookState()
                if parts[1] == "accent" { l.accent = parts[2] } else if parts[1] == "density" { l.density = parts[2] } else if parts[1] == "theme" { l.theme = parts[2] }
                data.preferences.look = l
            }
            return
        }
        if parts[0] == "preset" {
            try store.mutate { data in
                if let i = data.presets.firstIndex(where: { $0.presetID == parts[2] }) { data.presets[i].deletedAt = Date(); data.presets[i].modifiedAt = Date() }
            }
            return
        }
        let record = try XCTUnwrap(store.data.assignments.first { $0.schoologyID == parts[0] }).id
        try store.mutate { AssignmentActions.apply(parts[1] == "done" ? .complete : .reopen, to: [record], in: &$0) }
    }
    /// A reply is paged by size too: large values never push it over what Chrome accepts, and every value still arrives once.
    func testRepliesArePagedBySizeAndEveryValueArrivesOnce() throws {
        let big = String(repeating: "x", count: 19_000)
        let values = (0..<120).map { WireValue(key: "crs:\(host)/71\(String(format: "%02d", $0))", field: "nickname", value: .string(big), at: Stamp(ms: 5, by: "ext-1")) }
        var pages: [[WireValue]] = []
        var rest = values
        while !rest.isEmpty {
            let page = BridgeHost.page(rest)
            XCTAssertFalse(page.isEmpty)
            XCTAssertLessThanOrEqual(try JSONEncoder().encode(page).count, BridgeHost.maxReplyBytes)
            pages.append(page); rest.removeFirst(page.count)
        }
        XCTAssertGreaterThan(pages.count, 1)
        XCTAssertEqual(pages.flatMap { $0 }.map(\.key), values.map(\.key))
        let one = BridgeHost.page([values[0]], bytes: 10)
        XCTAssertEqual(one.count, 1, "a value over the limit still goes alone")
    }
}

final class SharedSyncSafetyTests: XCTestCase {
    func testASafetyCopyIsWrittenAndPrivate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("safety-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(url: dir.appendingPathComponent("nexus.sqlite"))
        try store.mutate { $0.assignments = [Assignment(title: "Essay")] }
        let file = try Backup.safetyCopy(store, directory: dir.appendingPathComponent("Backups"), label: "before-sync")
        XCTAssertTrue(file.lastPathComponent.hasPrefix("before-sync-"))
        XCTAssertEqual(try Backup.read(file).data.assignments.map(\.title), ["Essay"])
    }

    func testAnOlderExtensionsImportStillWorksWhenLinked() throws {
        var data = AppData()
        data.syncLink = SyncLink(account: SyncAccount(host: "a.schoology.com", userId: "101"), now: Date())
        let item = #"{"schoologyId":"5550001","title":"Essay","url":"https://a.schoology.com/assignment/5550001","host":"a.schoology.com"}"#
        let payload = try ExtensionImport.decode(Data(#"{"format":"nexusdesk-import","formatVersion":1,"assignments":[\#(item)]}"#.utf8))
        XCTAssertNil(ExtensionImport.otherAccount(payload, data))
        ExtensionImport.apply(payload, to: &data)
        XCTAssertEqual(data.assignments.count, 1)
        let elsewhere = try ExtensionImport.decode(Data(item.replacingOccurrences(of: "a.schoology", with: "b.schoology").data(using: .utf8).map { Data(#"{"format":"nexusdesk-import","formatVersion":1,"assignments":["#.utf8) + $0 + Data("]}".utf8) }!))
        XCTAssertNotNil(ExtensionImport.otherAccount(elsewhere, data))
    }

}
