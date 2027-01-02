import XCTest
@testable import NexusCore

/// The sentence of the day, what Studio keeps, and how often the door is looked at.
final class DayVoiceAndStudioTests: XCTestCase {
    func testTheSentenceSaysWhatMattersFirst() {
        func say(_ f: DayVoice.Facts) -> String { DayVoice.headline(f) }
        XCTAssertEqual(say(.init()), "Your week will appear here.")
        XCTAssertEqual(say(.init(known: true, late: 2, today: 1)), "One thing today, then you’re free.")
        XCTAssertEqual(say(.init(known: true, today: 12)), "12 things due today.")
        XCTAssertEqual(say(.init(known: true, late: 2)), "Two things to catch up on.")
        XCTAssertEqual(say(.init(known: true, tomorrow: 1, doneToday: true)), "Today is done. One thing for tomorrow.")
        XCTAssertEqual(say(.init(known: true, week: 3)), "Nothing due today. Three things later this week.")
        XCTAssertEqual(say(.init(known: true)), "Nothing due this week.")
    }
    func testWhatIsDoneAsksNothing() {
        let zone = TimeZone(identifier: "America/Los_Angeles")!, now = ISO8601DateFormatter().date(from: "2026-12-16T18:00:00Z")!
        var d = AppData(), cal = Calendar(identifier: .gregorian); cal.timeZone = zone; d.preferences.schoolTimeZone = zone.identifier
        func task(_ n: String, _ days: Double, done: Bool = false) { var t = TaskItem(title: n); t.dueDate = now.addingTimeInterval(days * 86_400); t.hasTime = true; if done { t.completedAt = now }; d.tasks.append(t) }
        task("late", -2); task("now", 0.1); task("finished", 0.1, done: true); task("tomorrow", 1); task("friday", 2); task("far", 20)
        let f = DayVoice.Facts(WorkList.items(d, now: now, calendar: cal), today: LocalDate(now, zone: zone))
        XCTAssertEqual(f, .init(known: true, late: 1, today: 1, tomorrow: 1, week: 1, doneToday: true))
    }
    func testStudioKeepsOnlyWhatWasChangedAndOnlyWithDone() {
        var d = AppData(); let a = Course(name: "A", colorHex: "#111111"), b = Course(name: "B", colorHex: "#222222"); d.courses = [a, b]; d.courses[1].cover = "lib:art-hanami"
        var run = StudioRun(d.preferences); XCTAssertFalse(run.hasChanged); let t0 = Date()
        run.adjust(at: t0) { $0.look.theme = "hanami" }; run.adjust(at: t0 + 2) { $0.covers[a.id] = .init(ref: "lib:art-lily-pond") }; run.adjust(at: t0 + 4) { $0.covers[b.id] = .init(ref: "") }
        XCTAssertEqual(run.past.count, 3); XCTAssertNil(d.preferences.look?.theme, "trying keeps nothing")
        XCTAssertEqual(run.shown.dressed(d.courses[0]).cover, "lib:art-lily-pond"); XCTAssertNil(run.shown.dressed(d.courses[1]).cover)
        run.comparing = true; XCTAssertNil(run.shown.look.theme); run.comparing = false
        run.undo(); XCTAssertEqual(run.shown.dressed(d.courses[1]).cover, "lib:art-hanami"); run.redo()
        // Meanwhile another device put a part of Home away and starred a theme: both stay.
        DashboardLayout.setHidden(&d.preferences, .projects, true); d.preferences.look = LookState(); d.preferences.look?.starred = ["theme:hanami"]
        run.draft.keep(since: run.start, in: &d)
        XCTAssertEqual(d.preferences.look?.theme, "hanami"); XCTAssertEqual(d.preferences.look?.starred, ["theme:hanami"]); XCTAssertTrue(DashboardLayout.hidden(d.preferences).contains(.projects))
        XCTAssertEqual(d.courses[0].cover, "lib:art-lily-pond"); XCTAssertNil(d.courses[1].cover)
    }
    func testTodayIsArrangedByTheStudent() {
        var p = Preferences(); XCTAssertEqual(HomeBlock.order(p), [.day, .todo, .courses, .progress], "work comes before pictures")
        HomeBlock.move(.progress, to: 0, in: &p); XCTAssertEqual(HomeBlock.order(p), [.progress, .day, .todo, .courses]); HomeBlock.move(.progress, to: 99, in: &p); XCTAssertNil(p.homeBlocks, "the usual order is not kept as a choice")
        p.homeBlocks = ["todo", "gone", "todo"]; XCTAssertEqual(HomeBlock.order(p), [.todo, .day, .courses, .progress]); DashboardLayout.setHidden(&p, .courses, true); XCTAssertEqual(HomeBlock.shown(p), [.todo, .day, .progress])
        var d = AppData(); var run = StudioRun(d.preferences); run.adjust { var h = $0.home(d.preferences); HomeBlock.move(.courses, to: 0, in: &h); h.progressKind = "bars"; $0.setHome(h) }; XCTAssertEqual(ProgressLook.of(d.preferences), .rings)
        run.draft.keep(since: run.start, in: &d); XCTAssertEqual(HomeBlock.order(d.preferences).first, .courses); XCTAssertEqual(ProgressLook.of(d.preferences), .bars)
    }
    func testASliderIsOneStep() {
        var run = StudioRun(Preferences()); let t = Date()
        for i in 0..<30 { run.adjust(at: t + Double(i) * 0.05) { $0.look.fontScale = 1 + Double(i) / 100 + 0.01 } }
        XCTAssertEqual(run.past.count, 1); run.undo(); XCTAssertFalse(run.hasChanged)
    }
    @MainActor func testTheDoorIsWatchedCloselyOnlyWhenSomebodyMayBeThere() {
        XCTAssertEqual(DriveDevices.pause(busy: true, awake: 9999), 2); XCTAssertEqual(DriveDevices.pause(busy: false, awake: 10), 8); XCTAssertEqual(DriveDevices.pause(busy: false, awake: 600), 24)
    }
}
