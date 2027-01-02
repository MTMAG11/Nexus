import XCTest
import Foundation
@testable import NexusCore
@testable import NexusHost

/// What Windows and Android ask about the service. The parts that need one run only against a service on this computer: `NEXUS_SERVICE=… swift test --filter ServiceTests`.
@CoreActor final class ServiceTests: HostCase {
    private func school(_ e: Engine) throws { let who = SyncAccount(host: "school.schoology.com", userId: "4242"); try e.store!.mutate { SharedSync.link(who, in: &$0, replica: e.store!.replica, now: self.now) }; try e.edit(e.book.currentID) { $0.school = who }; e.reload() }

    func testWithoutAServiceNothingIsOffered() async throws {
        guard ProcessInfo.processInfo.environment["NEXUS_SERVICE"] == nil else { throw XCTSkip("There is a service.") }
        let e = try engine(Machine()); try await ask(e, "account.local")
        let s = try await ask(e, "service"); XCTAssertEqual(s["open"] as? Bool, false); XCTAssertEqual(s["account"] as? Bool, false)
        for c in ["nexus.make", "community.themes", "community.schools"] { try await ask(e, c, fails: true) }
        try await ask(e, "service.try", ["address": "http://elsewhere.example"], fails: true)
        try await ask(e, "service.try", ["address": ""]); try await ask(e, "service.nothing", fails: true)
        // The form can be read, and shows what would go along, before anything is sent.
        let f = try await ask(e, "feedback", ["version": "0.6.0", "system": "Test 1"]); XCTAssertEqual(f["always"] as? String, "Sent with it: Nexus 0.6.0, Test 1."); XCTAssertFalse("\(f["facts"] ?? "")".contains("Test 1")); XCTAssertEqual((f["kinds"] as? [Any])?.count, Feedback.Kind.allCases.count); XCTAssertFalse("\(f["facts"] ?? "")".contains("Laptop"))
    }
    func testAnAccountOnTwoDevices() async throws {
        guard ProcessInfo.processInfo.environment["NEXUS_SERVICE"] != nil else { throw XCTSkip("Needs a service on this computer.") }
        let ma = Machine(), mb = Machine(), a = try engine(ma), b = try engine(mb, device: "Tablet")
        for e in [a, b] { try await ask(e, "account.local"); try await ask(e, "nexus.make", fails: true); try school(e) }
        let made = try await ask(a, "nexus.make")["code"] as? String, code = try XCTUnwrap(made)
        XCTAssertTrue(ma.secrets.contains { $0.contains("account") }); let book = try String(contentsOf: ma.root.appendingPathComponent("accounts.json"), encoding: .utf8); XCTAssertFalse(book.contains("nx1.")); XCTAssertFalse(book.contains(code))
        try await ask(a, "capture", ["text": "Bring the atlas"]); try await ask(a, "sharing.now")
        let shown = try await ask(a, "nexus.link")["code"] as? String, link = try XCTUnwrap(shown)
        try await ask(b, "nexus.enter", ["code": link]);  XCTAssertTrue(b.data.tasks.contains { $0.title == "Bring the atlas" })
        try await ask(b, "nexus.enter", ["code": link], fails: true)
        // The second device was only let in: what could shut the first one out needs the recovery code.
        for c in ["nexus.link", "nexus.renew", "nexus.erase"] { let r = try await ask(b, c); XCTAssertEqual(r["prove"] as? Bool, true, c); XCTAssertNil(r["code"], c) }; try await ask(b, "nexus.renew", ["recovery": PairingKey().text], fails: true)
        let v = try await ask(a, "nexus"), devices = v["devices"] as? [[String: Any]] ?? []; XCTAssertEqual(devices.count, 2); XCTAssertFalse("\(devices)".contains("Tablet"))
        // Taken off: it says so, stops, and keeps everything.
        try await ask(a, "nexus.remove", ["id": devices.first { $0["me"] as? Bool != true }!["id"]!])
        let gone = try await ask(b, "nexus"); XCTAssertEqual(gone["on"] as? Bool, false); XCTAssertTrue(b.data.tasks.contains { $0.title == "Bring the atlas" }); XCTAssertTrue(mb.secrets.allSatisfy { !$0.contains("account-") })
        // The recovery code lets it in again, and deleting the account leaves both devices' work alone.
        try await ask(b, "nexus.enter", ["code": code]); try await ask(a, "nexus.erase"); XCTAssertTrue(a.data.tasks.contains { $0.title == "Bring the atlas" })
        try await ask(b, "nexus.enter", ["code": code], fails: true)
    }
    func testFeedbackAndWhatOthersMade() async throws {
        guard ProcessInfo.processInfo.environment["NEXUS_SERVICE"] != nil else { throw XCTSkip("Needs a service on this computer.") }
        let e = try engine(Machine()); try await ask(e, "account.local")
        try await ask(e, "feedback.send", ["kind": "feature", "text": "A wider week, please.", "version": "0.6.0", "system": "Test"])
        let sent = try await ask(e, "feedback")["sent"] as? [[String: Any]] ?? []; XCTAssertEqual(sent.count, 1); try await ask(e, "feedback.back", ["id": sent[0]["id"]!])
        let themes = try await ask(e, "community.themes")["themes"] as? [[String: Any]] ?? []
        if let t = themes.first { try await ask(e, "community.take", ["id": t["id"]!]); let own = try await ask(e, "themes")["own"] as? [Any]; XCTAssertEqual(own?.count, 1) }
        let schools = try await ask(e, "community.schools")["schools"] as? [[String: Any]] ?? []
        if let s = schools.first { try await ask(e, "community.school", ["id": s["id"]!]); XCTAssertNotNil(e.timetable) }
        try await ask(e, "community.take", ["id": "nothing"], fails: true)
    }
    func testPublishingWithoutAnAccount() async throws {
        guard ProcessInfo.processInfo.environment["NEXUS_SERVICE"] != nil else { throw XCTSkip("Needs a service on this computer.") }
        let m = Machine(), e = try engine(m); try await ask(e, "account.local"); let none = try await ask(e, "community.me"); XCTAssertEqual(none["has"] as? Bool, false)
        let spec = Themes.builtin.first { $0.id == "nocturne" }!, mark = UUID().uuidString.prefix(6); try e.store!.mutate { $0.presets.append(ThemePreset(presetID: "t_1", name: "Evening \(mark)", theme: PresetTools.themeValue(spec)!)) }; e.reload()
        try await ask(e, "community.publish", ["id": "t_1", "license": "CC BY"], fails: true); try await ask(e, "community.publish", ["id": "t_1", "license": "CC BY", "own": true, "tags": ["calm", "nonsense"]])
        let me = try await ask(e, "community.me"), items = me["items"] as? [[String: Any]] ?? [], code = try XCTUnwrap(me["code"] as? String); XCTAssertEqual(items.map { $0["name"] as? String }, ["Evening \(mark)"]); XCTAssertTrue(m.secrets.contains { $0.contains("creator") })
        XCTAssertFalse(try String(contentsOf: m.root.appendingPathComponent("accounts.json"), encoding: .utf8).contains("nxc1"))
        // The code opens the same things on another device, and deleting them empties both.
        let b = try engine(Machine(), device: "Tablet"); try await ask(b, "account.local"); try await ask(b, "community.restore", ["code": "nxc1.no"], fails: true); try await ask(b, "community.restore", ["code": code]); let there = try await ask(b, "community.me"); XCTAssertEqual((there["items"] as? [Any])?.count, 1)
        try await ask(b, "community.back", ["id": items[0]["id"]!, "theme": true]); try await ask(b, "community.leave"); let over = try await ask(e, "community.me"); XCTAssertEqual(over["has"] as? Bool, false)
    }
}
