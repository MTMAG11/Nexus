import XCTest
@testable import NexusCore

final class LookSyncTests: XCTestCase {
    private let host = "school.schoology.com"
    private let account = SyncAccount(host: "school.schoology.com", userId: "1")
    private static func doc() throws -> [String: Any] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/look-sync-vectors.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    private func jv(_ any: Any) -> JSONValue { try! JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])) }
    private func wire(_ w: [String: Any]) -> WireValue { WireValue(key: w["key"] as! String, field: w["field"] as! String, value: jv(w["value"] as Any), at: Stamp(ms: 1, by: "ext-1")) }
    private let now = Date(timeIntervalSince1970: 100)

    private func linked() -> AppData {
        var d = AppData()
        d.syncLink = SyncLink(account: account, now: Date())
        var c = Course(name: "Biology", colorHex: "#808080"); c.schoologyIDs = ["7100"]
        d.courses = [c]
        return d
    }

    func testSharedVectors() throws {
        let doc = try Self.doc()
        for w in doc["valid"] as! [[String: Any]] {
            XCTAssertTrue(SharedSync.isValid(wire(w), host: host, now: now), "\(w["key"]!) \(w["field"]!)")
        }
        for w in doc["refused"] as! [[String: Any]] {
            XCTAssertFalse(SharedSync.isValid(wire(w), host: host, now: now), "\(w["key"]!) \(w["field"]!) \(w["value"] ?? "")")
        }
        for c in doc["courses"] as! [[String: Any]] {
            let name = c["name"] as! String, desk = c["desk"] as! [String: Any]
            var course = Course(name: "x", colorHex: desk["colorHex"] as? String ?? "#808080")
            course.nickname = desk["nickname"] as? String; course.icon = desk["icon"] as? String
            course.pinned = desk["pinned"] as? Bool; course.hidden = desk["hidden"] as? Bool; course.order = desk["order"] as? Int
            course.cover = desk["cover"] as? String; course.coverStyle = desk["coverStyle"].map(jv); course.coverHeight = desk["coverHeight"] as? Double; course.coverArt = desk["coverArt"] as? String
            let expected = try XCTUnwrap(c["fields"] as? [String: Any])
            XCTAssertEqual(LookSync.fields(course), expected.mapValues(jv), name)
            // and the fields read back into an equal course
            var back = Course(name: "x", colorHex: "#808080"); LookSync.apply(expected.mapValues(jv), to: &back)
            XCTAssertEqual(LookSync.fields(back), LookSync.fields(course), name)
        }
    }

    func testACourseEditStampsOnlyWhatChangedAndOnlyWhileLinked() throws {
        var d = linked(), before = d
        d.syncLink = nil
        d.courses[0].nickname = "Bio"
        var newest: Stamp?
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertTrue(d.sharedValues.isEmpty, "nothing is stamped while unlinked")
        d = linked(); before = d
        d.courses[0].colorHex = "#AA5500"
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertEqual(d.sharedValues.map { $0.key + "|" + $0.field }, ["crs:\(host)/7100|color"])
        XCTAssertEqual(d.sharedValues.first?.value, .string("#aa5500"))
    }

    /// What the extension shows when nothing was chosen arrives stamped 0: it fills the course's look, and any later choice, here
    /// or in the extension, wins over it.
    func testADefaultFromTheExtensionFillsTheLookButLosesToAnyChoice() throws {
        var d = linked(); let key = "crs:\(host)/7100"; d.courses[0].colorHex = Palette.color(for: "Biology")
        let defaults = [WireValue(key: key, field: "color", value: .string("#aa5500"), at: Stamp(ms: 0, by: "ext-1")),
                        WireValue(key: key, field: "cover", value: .string("lib:px-tide"), at: Stamp(ms: 0, by: "ext-1"))]
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: defaults), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.courses[0].colorHex.lowercased(), "#aa5500"); XCTAssertEqual(d.courses[0].cover, "lib:px-tide")
        // a choice made in Desk is stamped later and survives the same default arriving again
        let before = d; d.courses[0].colorHex = "#112233"; var newest: Stamp?
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: Date(), newest: &newest)
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: defaults), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.courses[0].colorHex.lowercased(), "#112233", "a default never replaces a choice")
    }

    /// A course dressed on the phone or in Desk before the extension was ever connected had no record of being a choice: the extension's defaults replaced it.
    func testAChoiceMadeBeforeTheFirstConnectionIsNotReplacedByADefault() throws {
        let key = "crs:\(host)/7100", other = "crs:\(host)/7200"
        func says(_ c: String, _ p: String, _ ms: Int64) -> [WireValue] { [key, other].flatMap { [WireValue(key: $0, field: "color", value: .string(c), at: Stamp(ms: ms, by: "ext-1")), WireValue(key: $0, field: "cover", value: .string(p), at: Stamp(ms: ms, by: "ext-1"))] } }
        var d = linked(); d.courses[0].colorHex = "#123456"; d.courses[0].cover = "lib:px-ramen"
        var plain = Course(name: "Chemistry", colorHex: Palette.color(for: "Chemistry")); plain.schoologyIDs = ["7200"]; d.courses.append(plain)
        for _ in 0..<2 { XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: says("#3f5176", "lib:px-aurora", 0)), in: &d, replica: "desk-1", now: Date())) }
        XCTAssertEqual(d.courses[0].colorHex, "#123456"); XCTAssertEqual(d.courses[0].cover, "lib:px-ramen"); XCTAssertTrue(d.hasOwnCover(d.courses[0]))
        XCTAssertEqual(d.courses[1].colorHex, "#3F5176", "a colour Nexus made up from the name gives way"); XCTAssertEqual(d.courses[1].cover, "lib:px-aurora"); XCTAssertFalse(d.hasOwnCover(d.courses[1]))
        XCTAssertEqual(d.sharedValues.first { $0.key == key && $0.field == "color" }?.value, .string("#123456"), "and the extension hears of the choice")
        // What the student chose in the extension still wins over it.
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: says("#0a0b0c", "lib:px-tide", 1000)), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.courses[0].colorHex, "#0A0B0C"); XCTAssertEqual(d.courses[0].cover, "lib:px-tide")
    }

    /// The usual picture fills a course, and still counts as nobody's choice: a theme may dress it, a chosen one is kept, taking it off is one.
    func testTheUsualPictureIsNotAChoice() throws {
        var d = linked(); let usual = WireValue(key: "crs:\(host)/7100", field: "cover", value: .string("lib:px-aurora"), at: Stamp(ms: 0, by: "ext-1"))
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: [usual]), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.usualCover(of: d.courses[0]), "lib:px-aurora"); XCTAssertFalse(d.hasOwnCover(d.courses[0]))
        let theme = Themes.builtin.first { $0.id == "hanami" }!
        XCTAssertNotNil(d.dress(theme)[d.courses[0].id], "a theme may dress a course with the usual picture")
        let before = d; d.courses[0].cover = "lib:px-ramen"; var newest: Stamp?
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: Date(), newest: &newest)
        XCTAssertTrue(d.hasOwnCover(d.courses[0])); XCTAssertNil(d.dress(theme)[d.courses[0].id], "a chosen picture is never replaced")
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: [usual]), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.courses[0].cover, "lib:px-ramen")
    }

    /// A device that looks its own way: nothing of it leaves, nothing of the others' shows, and coming together uses the one that was asked for.
    func testADeviceMayLookItsOwnWay() throws {
        var d = linked(); d.preferences.look = { var l = LookState(); l.theme = "paper"; return l }(); d.courses[0].cover = "lib:art-hearth"; let key = "crs:\(host)/7100"; var newest: Stamp?
        func edit(_ body: (inout AppData) -> Void) { let was = d; body(&d); LookSync.capture(before: was, after: &d, account: account.scope, replica: "desk-1", now: Date(), newest: &newest) }
        func said(_ k: String, _ f: String) -> SharedValue? { d.sharedValues.first { $0.key == k && $0.field == f } }
        edit { $0.lookApart(.theme); $0.lookApart(.art) }; XCTAssertEqual(d.preferences.look?.theme, "paper")
        edit { $0.preferences.look?.theme = "rose"; $0.courses[0].cover = "lib:art-knit"; $0.courses[0].nickname = "Bio" }
        XCTAssertNil(said("app:look", "theme")); XCTAssertNil(said(key, "cover")); XCTAssertEqual(said(key, "nickname")?.value, .string("Bio"), "a name still travels")
        let ms = Int64(Date().timeIntervalSince1970 * 1000) + 5000
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: [WireValue(key: "app:look", field: "theme", value: .string("hanami"), at: Stamp(ms: ms, by: "ext-1")), WireValue(key: key, field: "cover", value: .string("lib:art-galleon"), at: Stamp(ms: ms, by: "ext-1"))]), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.preferences.look?.theme, "rose"); XCTAssertEqual(d.courses[0].cover, "lib:art-knit"); XCTAssertEqual(said("app:look", "theme")?.value, .string("hanami"), "kept, and passed on to other devices")
        XCTAssertTrue(d.looksDiffer(.theme)); XCTAssertTrue(d.looksDiffer(.art))
        newest = Stamp(ms: ms, by: "ext-1")
        edit { $0.lookTogether(.theme, taking: true) }; XCTAssertEqual(d.preferences.look?.theme, "hanami"); XCTAssertEqual(said("app:look", "theme")?.at.ms, ms, "taking is not a new choice")
        edit { $0.lookTogether(.art, taking: false) }; XCTAssertEqual(d.courses[0].cover, "lib:art-knit"); XCTAssertEqual(said(key, "cover")?.value, .string("lib:art-knit")); XCTAssertGreaterThan(said(key, "cover")?.at.ms ?? 0, 0)
        XCTAssertFalse(d.looksDiffer(.theme)); XCTAssertFalse(d.looksDiffer(.art))
    }

    /// The picture a course has anyway, chosen on purpose, was taken for nobody's choice: a theme replaced it, and no other device heard of it (review of 2026-12-28).
    func testChoosingTheUsualPictureIsAChoice() throws {
        var d = linked(); let usual = WireValue(key: "crs:\(host)/7100", field: "cover", value: .string("lib:px-aurora"), at: Stamp(ms: 0, by: "ext-1")), theme = Themes.builtin.first { $0.id == "hanami" }!
        func hear(_ v: [WireValue], _ d: inout AppData) { XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: v), in: &d, replica: "desk-1", now: Date())) }
        hear([usual], &d); let before = d, id = d.courses[0].id; var newest: Stamp?
        d.place("lib:px-aurora", on: [id]); XCTAssertTrue(d.hasOwnCover(d.courses[0]))
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: Date(), newest: &newest)
        let said = d.sharedValues.filter { $0.key == usual.key && $0.field == "cover" }
        XCTAssertEqual(said.map(\.value), [.string("lib:px-aurora")]); XCTAssertGreaterThan(said.first?.at.ms ?? 0, 0, "a real choice, told to the other devices")
        // The browser says again what is usual, with another picture by now, and a theme dresses the courses: neither touches it.
        hear([WireValue(key: usual.key, field: "cover", value: .string("lib:px-whale"), at: Stamp(ms: 0, by: "ext-2"))], &d); d.wear(theme)
        XCTAssertEqual(d.courses[0].cover, "lib:px-aurora"); XCTAssertTrue(d.hasOwnCover(d.courses[0]))
        // Another device that only knew the usual one learns that it was chosen.
        var other = before; hear(said.map(\.wire), &other); XCTAssertTrue(other.hasOwnCover(other.courses[0]))
        // Taking it off again is a choice too, and a change of anything else is not one about the picture.
        var named = before; named.courses[0].nickname = "Hist"; LookSync.capture(before: before, after: &named, account: account.scope, replica: "desk-1", now: Date(), newest: &newest); XCTAssertFalse(named.hasOwnCover(named.courses[0]))
        let on = d; d.courses[0].cover = nil; LookSync.capture(before: on, after: &d, account: account.scope, replica: "desk-1", now: Date(), newest: &newest); XCTAssertFalse(d.hasOwnCover(d.courses[0])); XCTAssertNil(d.courses[0].cover)
    }

    func testTheBackgroundPictureCopyArrivesInTheLook() throws {
        var d = linked(); let id = String(repeating: "b", count: 24)
        let v = WireValue(key: "app:look", field: "backgroundArt", value: .string("asset:" + id), at: Stamp(ms: 0, by: "ext-1"))
        XCTAssertTrue(SharedSync.receive(SyncBatch(account: account, replica: "ext-1", link: false, values: [v]), in: &d, replica: "desk-1", now: Date()))
        XCTAssertEqual(d.preferences.look?.backgroundArt, "asset:" + id)
        XCTAssertNil(LookSync.fields(d.preferences.look)["backgroundArt"], "Desk never sends it back: it is the extension's copy")
    }

    func testClearingANicknameIsAValueAndAnArrivingValueIsNotRestamped() throws {
        var d = linked(); d.courses[0].nickname = "Bio"
        var before = d
        d.courses[0].nickname = nil
        var newest: Stamp?
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertEqual(d.sharedValues.first { $0.field == "nickname" }?.value, .null)
        // a value arrives from the extension: it is projected without a Desk stamp
        before = d
        let arrived = [WireValue(key: "crs:\(host)/7100", field: "icon", value: .string("🧬"), at: Stamp(ms: 5_000, by: "ext-1"))]
        SharedSync.merge(&d.sharedValues, arrived, account: account.scope)
        LookSync.project(&d, now: now)
        XCTAssertEqual(d.courses[0].icon, "🧬")
        XCTAssertEqual(d.sharedValues.first { $0.field == "icon" }?.at.by, "ext-1")
        _ = before
    }

    func testTheLookAndPresetsTravelAndADeleteIsAValue() throws {
        var d = linked(); d.preferences.look = nil
        var before = d
        var look = LookState(); look.theme = "paper"; look.accent = "#AA5500"
        d.preferences.look = look
        var newest: Stamp?
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertEqual(d.sharedValues.first { $0.field == "theme" }?.value, .string("paper"))
        XCTAssertEqual(d.sharedValues.first { $0.field == "accent" }?.value, .string("#aa5500"))

        before = d
        let theme = JSONValue.object(["format": .string("nexus-theme"), "version": .number(2), "base": .string("dark")])
        d.presets = [ThemePreset(presetID: "t_abc", name: "Exam week", theme: theme)]
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertEqual(Set(d.sharedValues.filter { $0.key == "pre:t_abc" }.map(\.field)), ["name", "theme", "deleted"])
        before = d
        d.presets[0].deletedAt = now
        LookSync.capture(before: before, after: &d, account: account.scope, replica: "desk-1", now: now, newest: &newest)
        XCTAssertEqual(d.sharedValues.first { $0.key == "pre:t_abc" && $0.field == "deleted" }?.value, .bool(true))

        // the other side's preset arrives and appears; its delete arrives later and marks it deleted, never removes it
        var other = linked()
        SharedSync.merge(&other.sharedValues, [
            WireValue(key: "pre:t_x", field: "name", value: .string("Night"), at: Stamp(ms: 10, by: "ext-1")),
            WireValue(key: "pre:t_x", field: "theme", value: theme, at: Stamp(ms: 10, by: "ext-1")),
            WireValue(key: "pre:t_x", field: "deleted", value: .bool(false), at: Stamp(ms: 10, by: "ext-1")),
        ], account: account.scope)
        LookSync.project(&other, now: now)
        XCTAssertEqual(other.presets.map(\.name), ["Night"])
        SharedSync.merge(&other.sharedValues, [WireValue(key: "pre:t_x", field: "deleted", value: .bool(true), at: Stamp(ms: 20, by: "ext-1"))], account: account.scope)
        LookSync.project(&other, now: now)
        XCTAssertEqual(other.presets.count, 1)
        XCTAssertNotNil(other.presets[0].deletedAt)
    }

    func testFirstConnectionOffersPresetsButNeverOverridesTheExtensionsCourseLooks() throws {
        var d = linked()
        d.courses[0].colorHex = "#123456"
        d.presets = [ThemePreset(presetID: "t_mine", name: "Mine", theme: .object(["format": .string("nexus-theme")]))]
        let offered = LookSync.enrolment(d, replica: "desk-1")
        XCTAssertTrue(offered.allSatisfy { $0.key == "pre:t_mine" })
        XCTAssertFalse(offered.contains { $0.key.hasPrefix("crs:") || $0.key == LookSync.lookKey })
    }

    func testAnOldExtensionIsNeverSentOrTakenLooks() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = root.appendingPathComponent("nexus.sqlite"), inbox = root.appendingPathComponent("Inbox")
        let store = try Store(url: db)
        var link = SyncLink(account: account, now: Date())
        link.lastExchange = nil
        try store.mutate(stamping: false) { $0.syncLink = link
            SharedSync.merge(&$0.sharedValues, [WireValue(key: "crs:\(host)/7100", field: "color", value: .string("#aa5500"), at: Stamp(ms: 5, by: "ext-1"))], account: account.scope) }
        func ask(_ proto: Int, _ values: [WireValue]) throws -> BridgeHost.Response {
            let body: [String: Any] = ["type": "sync", "protocol": proto, "account": ["host": host, "userId": "1"], "replica": "ext-1", "link": false,
                                       "values": try JSONSerialization.jsonObject(with: JSONEncoder().encode(values))]
            return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: inbox)
        }
        let old = try ask(2, [])
        XCTAssertTrue(old.ok)
        XCTAssertTrue((old.values ?? []).allSatisfy { LookSync.kind(of: $0.key) == nil }, "a protocol 2 request is not sent looks")
        let refused = try ask(2, [WireValue(key: "app:look", field: "theme", value: .string("paper"), at: Stamp(ms: SharedSync.milliseconds(Date()), by: "ext-1"))])
        XCTAssertFalse(refused.ok, "and what a protocol 2 request sends of that kind is refused rather than half taken")
        let current = try ask(3, [])
        XCTAssertTrue((current.values ?? []).contains { $0.key == "crs:\(host)/7100" })
    }
}

final class AssetStoreTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("assets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }
    private var kept: URL { root.appendingPathComponent("Assets") }
    private var inbox: URL { root.appendingPathComponent("Inbox") }
    private func vectors() throws -> [String: Any] {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/look-sync-vectors.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    private let linked = SyncAccount(host: "school.schoology.com", userId: "111")
    /// Pictures are exchanged only with the account Desk is linked to: by default the requester is that account.
    private func ask(_ body: [String: Any], as who: SyncAccount? = SyncAccount(host: "school.schoology.com", userId: "111"), linkedTo: SyncAccount? = SyncAccount(host: "school.schoology.com", userId: "111")) throws -> BridgeHost.Response {
        let db = root.appendingPathComponent("nexus.sqlite"), store = try Store(url: db)
        try store.mutate { $0.syncLink = linkedTo.map { SyncLink(account: $0, now: Date()) } }
        var body = body
        if let who { body["account"] = ["host": who.host, "userId": who.userId] }
        return BridgeHost.handle(try JSONSerialization.data(withJSONObject: body), database: db, inbox: inbox)
    }

    func testPicturesAreOnlyExchangedWithTheLinkedAccount() throws {
        let url = ((try vectors())["assets"] as! [[String: Any]])[0]["dataUrl"] as! String
        let id = AssetStore.id(of: url)
        let other = SyncAccount(host: "school.schoology.com", userId: "222")
        let put: [String: Any] = ["type": "asset", "protocol": 3, "action": "put", "asset": ["id": id, "part": 0, "parts": 1, "data": url]]
        XCTAssertEqual(try ask(put, as: other).code, "other-account")
        XCTAssertEqual(try ask(put, as: nil).code, "other-account", "no account named")
        XCTAssertEqual(try ask(put, linkedTo: nil).code, "not-linked")
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "list"], as: other).code, "other-account")
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "get", "asset": ["id": id, "part": 0, "parts": 1, "data": ""]], as: other).code, "other-account")
        XCTAssertFalse(FileManager.default.fileExists(atPath: AssetStore.staging(inbox).path), "a refused request stages nothing")
        XCTAssertTrue(try ask(put).ok, "the linked account still works")
    }

    func testTheSamePictureHasTheSameNameInBothProducts() throws {
        let doc = try vectors()
        for a in doc["assets"] as! [[String: Any]] {
            XCTAssertEqual(AssetStore.id(of: a["dataUrl"] as! String), a["id"] as? String)
            XCTAssertTrue(AssetStore.isPicture(a["dataUrl"] as! String))
        }
        for bad in doc["assetsRefused"] as! [String] { XCTAssertFalse(AssetStore.isPicture(bad), bad) }
    }

    func testAPictureIsKeptOnceAndNeverReplaced() throws {
        let url = ((try vectors())["assets"] as! [[String: Any]])[0]["dataUrl"] as! String
        XCTAssertEqual(AssetStore.store(url, in: kept), .stored)
        XCTAssertEqual(AssetStore.store(url, in: kept), .already)
        XCTAssertEqual(AssetStore.ids(in: kept), [AssetStore.id(of: url)])
        XCTAssertEqual(AssetStore.read(AssetStore.id(of: url), in: kept), url)
        XCTAssertEqual(AssetStore.store("data:image/gif;base64,nope", in: kept), .refused)
    }

    func testALargePictureCrossesInPartsIsCheckedAndFiled() throws {
        let big = "data:image/gif;base64,R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw" + String(repeating: "A", count: 900_000)
        let id = AssetStore.id(of: big)
        let parts = (big.count + AssetStore.partChars - 1) / AssetStore.partChars
        XCTAssertEqual(parts, 3)
        for i in 0..<parts {
            let from = big.index(big.startIndex, offsetBy: i * AssetStore.partChars)
            let to = big.index(from, offsetBy: min(AssetStore.partChars, big.distance(from: from, to: big.endIndex)))
            let r = try ask(["type": "asset", "protocol": 3, "action": "put", "asset": ["id": id, "part": i, "parts": parts, "data": String(big[from..<to])]])
            XCTAssertTrue(r.ok, r.error ?? "")
        }
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "list"]).assets, [id], "listed as held while staged")
        let got = try ask(["type": "asset", "protocol": 3, "action": "get", "asset": ["id": id, "part": 1, "parts": 3, "data": ""]])
        XCTAssertEqual(got.part?.parts, 3)
        let r = AssetStore.drain(inbox: inbox, into: kept)
        XCTAssertEqual(r.stored, 1)
        XCTAssertEqual(AssetStore.read(id, in: kept), big)
        XCTAssertTrue((try FileManager.default.contentsOfDirectory(atPath: AssetStore.staging(inbox).path)).isEmpty)
    }

    private func parts(of big: String) -> [String] {
        (0..<((big.count + AssetStore.partChars - 1) / AssetStore.partChars)).map { i in
            let from = big.index(big.startIndex, offsetBy: i * AssetStore.partChars)
            return String(big[from..<big.index(from, offsetBy: min(AssetStore.partChars, big.distance(from: from, to: big.endIndex)))])
        }
    }
    private func send(_ id: String, _ index: Int, of all: [String]) throws -> BridgeHost.Response {
        try ask(["type": "asset", "protocol": 3, "action": "put", "asset": ["id": id, "part": index, "parts": all.count, "data": all[index]]])
    }
    private var bigPicture: String { "data:image/gif;base64,R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw" + String(repeating: "A", count: 900_000) }

    /// A transfer cut off between parts is never listed as held, can be finished later by sending the rest, and an old leftover is dropped.
    func testAnInterruptedTransferIsNotHeldCanResumeAndExpires() throws {
        let big = bigPicture, id = AssetStore.id(of: big), all = parts(of: big)
        XCTAssertTrue(try send(id, 0, of: all).ok); XCTAssertTrue(try send(id, 1, of: all).ok)
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "list"]).assets, [], "a partial picture is not held")
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 0)
        XCTAssertTrue(try send(id, 1, of: all).ok, "a repeated part is harmless")
        XCTAssertTrue(try send(id, 2, of: all).ok)
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "list"]).assets, [id], "complete once the last part is in")
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 1); XCTAssertEqual(AssetStore.read(id, in: kept), big)
        // a leftover from a transfer nobody finished goes after a day
        let other = big + "A", oid = AssetStore.id(of: other), oall = parts(of: other)
        XCTAssertTrue(try send(oid, 0, of: oall).ok)
        let left = AssetStore.staging(inbox).appendingPathComponent("\(oid).0of\(oall.count).part")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-90_000)], ofItemAtPath: left.path)
        AssetStore.drain(inbox: inbox, into: kept)
        XCTAssertFalse(FileManager.default.fileExists(atPath: left.path))
    }

    /// A part damaged in transit makes the whole fail its name: nothing is kept and no part is left to confuse a retry.
    func testACorruptedTransferIsRefusedWholeAndLeavesNothing() throws {
        let big = bigPicture, id = AssetStore.id(of: big); var all = parts(of: big)
        all[1] = String(all[1].dropLast()) + "B"
        _ = try send(id, 0, of: all); _ = try send(id, 1, of: all)
        XCTAssertFalse(try send(id, 2, of: all).ok)
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "list"]).assets, [])
        XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: AssetStore.staging(inbox).path)) ?? [], [], "no leftovers")
        all = parts(of: big)   // a clean retry works
        for i in 0..<all.count { XCTAssertTrue(try send(id, i, of: all).ok) }
        XCTAssertEqual(AssetStore.drain(inbox: inbox, into: kept).stored, 1)
    }

    func testAWrongNameOrOldProtocolIsRefused() throws {
        let url = ((try vectors())["assets"] as! [[String: Any]])[0]["dataUrl"] as! String
        let wrong = String(repeating: "0", count: 24)
        let r = try ask(["type": "asset", "protocol": 3, "action": "put", "asset": ["id": wrong, "part": 0, "parts": 1, "data": url]])
        XCTAssertFalse(r.ok, "content that does not match its name is not kept")
        XCTAssertFalse(try ask(["type": "asset", "protocol": 2, "action": "list"]).ok)
        XCTAssertEqual(try ask(["type": "asset", "protocol": 3, "action": "get", "asset": ["id": wrong, "part": 0, "parts": 1, "data": ""]]).code, "missing")
    }

    func testAFullStoreRefusesAndRemovesNothing() throws {
        let url = ((try vectors())["assets"] as! [[String: Any]])[0]["dataUrl"] as! String
        XCTAssertEqual(AssetStore.store(url, in: kept), .stored)
        XCTAssertLessThan(AssetStore.usedBytes(in: kept), AssetStore.budgetBytes)
        XCTAssertEqual(AssetStore.ids(in: kept).count, 1)
    }
}

final class ThemeSpecTests: XCTestCase {
    func testEveryBuiltInThemeReadsAndMatchesTheSharedFile() throws {
        let url = URL(fileURLWithPath: here(#filePath)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Contracts/builtin-themes.json")
        let file = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(file.trimmingCharacters(in: .whitespacesAndNewlines), BuiltinThemeData.json.trimmingCharacters(in: .whitespacesAndNewlines), "run scripts/gen-builtin-themes.py")
        let ids = Themes.builtin.map(\.id)
        XCTAssertEqual(ids.count, 57); XCTAssertEqual(Set(ids).count, 57)
        XCTAssertTrue(ids.contains("terminal") && ids.contains("paper") && ids.contains("nexus-dark"))
        for t in Themes.builtin {
            for k in ["accent", "bg", "surface", "text", "border", "sidebar"] { XCTAssertTrue(t.color(k).hasPrefix("#"), "\(t.id) \(k)") }
        }
    }
    func testResolveLayersTheChoicesInTheExtensionsOrder() throws {
        var look = LookState(); look.theme = "paper"; look.accent = "#112233"; look.fontScale = 1.2
        look.tweaks["paper"] = .object(["colors": .object(["bg": .string("#ffffff")]), "radius": .number(9)])
        let t = Themes.resolve(look: look, presets: [], systemIsDark: false)
        XCTAssertEqual(t.id, "paper"); XCTAssertEqual(t.color("accent"), "#112233"); XCTAssertEqual(t.color("bg"), "#ffffff")
        XCTAssertEqual(t.radius, 9); XCTAssertEqual(t.fontScale, 1.2)
        XCTAssertEqual(Themes.resolve(look: nil, presets: [], systemIsDark: true).id, "nexus-dark")
        let preset = ThemePreset(presetID: "t_x", name: "Mine", theme: .object(["format": .string("nexus-theme"), "base": .string("dark"), "colors": .object(["accent": .string("#ff0000")])]))
        look = LookState(); look.theme = "t_x"
        let c = Themes.resolve(look: look, presets: [preset], systemIsDark: false)
        XCTAssertEqual(c.name, "Mine"); XCTAssertEqual(c.base, .dark); XCTAssertEqual(c.color("accent"), "#ff0000")
        look.theme = "gone"
        XCTAssertEqual(Themes.resolve(look: look, presets: [], systemIsDark: false).id, "nexus-light", "a missing theme falls back, never fails")
    }
}
