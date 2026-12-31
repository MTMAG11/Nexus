import XCTest

/// One app, one sign-in: Nexus and Schoology's own pages with the extension on them, each hearing at once what was done in the other. The invented school.
final class OneTests: PhoneCase {
    private func lab(_ path: String) { let e = expectation(description: path); URLSession.shared.dataTask(with: URL(string: Self.lab + path)!) { _, r, _ in if (r as? HTTPURLResponse)?.statusCode == 200 { e.fulfill() } }.resume(); wait(for: [e], timeout: 10) }
    override func setUp() { super.setUp(); lab("/lab/reset") }
    private let schools = ["-schoolsearch", PhoneCase.lab]
    private func signIn(_ who: String) { let u = app.webViews.textFields.firstMatch; XCTAssertTrue(u.waitForExistence(timeout: 15), "the school's own page"); focus(u); u.typeText(who); app.webViews.buttons["Sign in"].tap() }
    private func enter(_ who: String = "alice") { chooseSchool(); signIn(who); see("read-now", 15); press("read-now"); tab("Tasks"); see("row-Map quiz prep", 40) }
    private func web(_ t: String, _ s: TimeInterval = 20, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch.waitForExistence(timeout: s), "“\(t)” is not on the page. \(why)", file: file, line: line) }
    private func more(_ n: String) { press("school-more"); let all = app.buttons.matching(NSPredicate(format: "label == %@", n)), b = app.collectionViews.buttons[n].firstMatch; XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 5), n); if b.exists { b.tap() } else { all.firstMatch.tap() } }      // the page has a button of the same name

    func testOneSignInAndOneSetOfMarks() {
        enter(); tab("Schoology"); XCTAssertFalse(app.webViews.textFields["Username"].waitForExistence(timeout: 4), "nobody is asked to sign in again")
        web("World History", 25); XCTAssertFalse(el("extension-problem").exists, el("extension-problem").label); XCTAssertFalse(app.webViews.buttons["Skip"].exists, "no second welcome"); shot("school")
        XCTAssertFalse(app.webViews.staticTexts["To do"].exists, "the day is said in Today, not again here"); more("Assignments"); let late = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Missing or overdue'")).firstMatch; XCTAssertTrue(late.waitForExistence(timeout: 10)); late.tap()
        let mark = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Mark \"Outline\" done")).firstMatch; XCTAssertTrue(mark.waitForExistence(timeout: 20), "missing work the extension found"); sleep(3)
        // Done in Nexus: the extension hears of it. Taken back: again.
        tab("Tasks"); for _ in 0..<5 where !el("tick-Outline").isHittable { app.swipeUp() }; press("tick-Outline"); gone("row-Outline"); tab("Schoology"); XCTAssertTrue(mark.waitForNonExistence(timeout: 15), "done in Nexus, done in Schoology"); shot("done-in-nexus")
        tab("Tasks"); app.segmentedControls.buttons["Done"].tap(); press("tick-Outline"); gone("row-Outline"); app.segmentedControls.buttons["All"].tap(); see("row-Outline"); tab("Schoology"); XCTAssertTrue(mark.waitForExistence(timeout: 15), "and taken back")
        // Done in the extension: gone in Nexus.
        mark.tap(); XCTAssertTrue(mark.waitForNonExistence(timeout: 8)); tab("Tasks"); XCTAssertTrue(el("row-Outline").waitForNonExistence(timeout: 20), "done in Schoology, done in Nexus"); shot("done-in-school")
    }

    /// Schoology hangs two buttons over a course's name and leaves its rows two thirds of the width (seen on a phone, 2026-12-27).
    func testACourseOnAPhone() {
        enter(); tab("Schoology"); web("World History", 25); let m = app.webViews.links.matching(NSPredicate(format: "label BEGINSWITH 'Materials'")); XCTAssertTrue(m.element(boundBy: 1).waitForExistence(timeout: 10)); m.element(boundBy: 1).tap()       // Biology stands first
        let row = app.webViews.links["Unit 1"]; XCTAssertTrue(row.waitForExistence(timeout: 15)); sleep(1); shot("course-page")
        for n in ["Notifications", "Change course"] { XCTAssertFalse(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", n)).firstMatch.isHittable, n) }
        XCTAssertLessThan(row.frame.minX, 90, "the rows have the width of the phone"); more("Course Notifications"); web("Mail about this course", 5)
        let members = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Members'")).firstMatch; for _ in 0..<5 where !members.isHittable { app.webViews.firstMatch.swipeUp() }
        XCTAssertGreaterThanOrEqual(members.frame.height, 40, "the course's own menu can be touched"); shot("course-menu")
    }

    /// Schoology lays each notification out as a row of columns, a few letters wide on a phone (seen on one, 2026-12-27).
    func testNotificationsAreSentences() {
        enter(); tab("Schoology"); web("World History", 25); more("Notifications")
        let what = app.webViews.links["Chapter 4 reading and two questions about the rivers"]; XCTAssertTrue(what.waitForExistence(timeout: 15)); sleep(1); shot("notifications")
        XCTAssertLessThan(what.frame.height, 70, "the words have the width of the phone"); let time = app.webViews.staticTexts["Dec 14 at 11:54 am"].firstMatch
        XCTAssertTrue(time.exists); XCTAssertGreaterThanOrEqual(time.frame.minY, what.frame.maxY - 6, "its time under it")
    }

    private func asked() -> [String: Int] {
        var out: [String: Int] = [:]; let e = expectation(description: "asked"); URLSession.shared.dataTask(with: URL(string: Self.lab + "/lab/asked")!) { d, _, _ in out = d.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]; e.fulfill() }.resume(); wait(for: [e], timeout: 10)
        return out.filter { !["/home", "/favicon.ico", "/login"].contains($0.key) }
    }
    private func backup(_ to: String) -> [String: Any] {
        tab("Today"); app.buttons["settings"].tap(); find("backups"); press("backups"); let f = "/tmp/" + to; press("export"); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save “'")).firstMatch.waitForExistence(timeout: 25), "a backup")
        app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].firstMatch.tapIfThere()
        return (try? Data(contentsOf: URL(fileURLWithPath: f))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
    /// Which course, which period, which moment.
    private func at(_ r: [String: Any], _ course: String, _ period: String) -> String { let c = r[course] as? String ?? "?", p = r[period] as? String ?? "?", t = r["at"] as? Double ?? -1; return c + "|" + p + "|" + String(t) }
    private func inside(_ b: [String: Any]) -> [String: Any] {
        guard let t = ((b["beside"] as? [String: Any])?["extensions"] as? [String])?.first, let o = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { XCTFail("nothing of the extension's in it"); return [:] }
        return ((o["accounts"] as? [[String: Any]])?.first?["data"] as? [String: Any] ?? [:]).merging(["settings": o["settings"] as Any]) { a, _ in a }
    }

    /// The school is asked once for every page. What the app read is what the extension shows, grades with their times too, and a refresh in either is one.
    func testReadsOnce() {
        let args = schools + ["-exportto", "/tmp/nexus-one-a.json", "-hublog", "/tmp/nexus-hub-a.log"]; enter(); sleep(3); let first = asked(); XCTAssertEqual(first["/grades/grades"], 1, "\(first)")
        tab("Schoology"); web("World History", 25); sleep(8); XCTAssertEqual(asked(), first, "opening Schoology asks for nothing that was read already"); shot("one-reader")
        again(args); tab("Schoology"); web("World History", 25); sleep(6); XCTAssertEqual(asked(), first, "nor does coming back")
        let b = backup("nexus-one-a.json"), x = inside(b), mine = (b["beside"] as? [String: Any])?["history"] as? [[String: Any]] ?? [], its = x["gradeHistory"] as? [[String: Any]] ?? []
        XCTAssertFalse(mine.isEmpty, "the app recorded grades"); XCTAssertEqual(((x["settings"] as? [String: Any])?["features"] as? [String: Any])?["gradeHistory"] as? Bool, true, "one answer about grades")
        for r in mine { XCTAssertEqual(its.filter { at($0, "c", "p") == at(r, "course", "period") }.count, 1, "\(r) is there once, at its own time") }
        XCTAssertEqual(Set(its.compactMap { $0["at"] as? Double }).count, Set(mine.compactMap { $0["at"] as? Double }).count, "and no other moment is made up")
        // The word is taken back in the app: the extension stops as well.
        app.buttons["settings"].tap(); press("account"); let t = app.switches["read-grades"].firstMatch; XCTAssertTrue(t.waitForExistence(timeout: 5)); (t.switches.firstMatch.exists ? t.switches.firstMatch : t).tap(); app.buttons["Stop, and erase recorded grades"].firstMatch.tapIfThere(); shot("no-grades")
        app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].firstMatch.tapIfThere(); tab("Schoology"); sleep(5); let c = inside(backup("nexus-one-a.json")); XCTAssertEqual(((c["settings"] as? [String: Any])?["features"] as? [String: Any])?["gradeHistory"] as? Bool, false)
        XCTAssertEqual((c["gradeHistory"] as? [Any])?.count, 0, "erased in the app is erased here too")
    }

    /// One eye for the whole app: what is covered in Nexus is covered in the Schoology tab, and shown again there it is shown in Nexus.
    func testGradesCoveredInBoth() {
        enter(); tab("Courses"); press("grade-eye"); XCTAssertEqual(el("grade-eye").label, "Show grades"); tab("Schoology"); web("World History", 25); more("Grades"); web("Show grades", 25); shot("covered-inside")
        app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show grades'")).firstMatch.tap(); web("Hide grades", 15); tab("Courses"); expect("shown again in Nexus too") { self.el("grade-eye").label == "Hide grades" }
    }

    /// What Enhanced Schoology saved is brought in: every value of it, beside what is here already, once however often it is done.
    func testBringsInWhatEnhancedSaved() throws {
        let day = 1_760_000_000_000.0, letters = ["A", "A-", "B+", "B"]
        let readings: [[String: Any]] = (0..<40).map { (i: Int) -> [String: Any] in
            let period: String = i % 2 == 0 ? "" : "Quarter 1", pct: Double = 80.25 + Double(i / 2), at: Double = day + Double(i) * 86_400_000, src: String = i % 7 == 0 ? "entered" : "schoology"
            return ["c": "7100", "p": period, "l": letters[i / 2 % 4], "pct": pct, "at": at, "src": src]
        }
        let note: [String: Any] = ["text": "Ask about the river unit", "at": day], mark: [String: Any] = ["url": "/course/7100/materials", "title": "World History", "kind": "course", "at": day]
        func file(_ who: String) -> String {
            let f = "/tmp/nexus-enhanced-\(who).json", o: [String: Any] = ["format": "nexus-extension-backup", "formatVersion": 1, "schema": 1, "product": "1.4.4", "createdAt": "2026-12-01T00:00:00Z", "calendar": NSNull(), "idHosts": ["127.0.0.1:8765": true], "settings": ["features": ["gradeHistory": true, "grades": true]],
                "accounts": [["scope": "127.0.0.1:8765|" + who, "current": true, "data": ["v": 1, "notes": ["c:7100": note], "bookmarks": [mark], "gradeHistory": readings], "images": [:] as [String: Any], "reportEarlier": [] as [Any], "excludedCourses": [] as [Any]]]]
            try! JSONSerialization.data(withJSONObject: o).write(to: URL(fileURLWithPath: f)); return f
        }
        enter(); tab("Schoology"); web("World History", 25); sleep(3)
        func bring(_ f: String) { again(schools + ["-restore", f, "-exportto", "/tmp/nexus-one-b.json", "-hublog", "/tmp/nexus-hub-b.log"]); app.buttons["settings"].tap(); find("backups"); press("backups"); press("restore") }
        // Somebody else's is refused, and nothing changes.
        bring(file("5353")); app.alerts.buttons["Add"].tap(); text("belongs to another Schoology account")
        for n in 1...2 {
            bring(file("4242")); XCTAssertTrue(app.alerts.buttons["Add"].waitForExistence(timeout: 5)); shot("bring-\(n)"); app.alerts.buttons["Add"].tap(); text("Restored."); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].firstMatch.tapIfThere(); sleep(8)
            let b = backup("nexus-one-b.json"), x = inside(b), its = x["gradeHistory"] as? [[String: Any]] ?? [], record = (b["beside"] as? [String: Any])?["history"] as? [[String: Any]] ?? []
            for r in readings {
                let same = its.filter { at($0, "c", "p") == at(r, "c", "p") }; XCTAssertEqual(same.count, 1, "\(r)"); XCTAssertEqual(same.first?["pct"] as? Double, r["pct"] as? Double); XCTAssertEqual(same.first?["l"] as? String, r["l"] as? String); XCTAssertEqual(same.first?["src"] as? String, r["src"] as? String)
                XCTAssertEqual(record.filter { at($0, "course", "period") == at(r, "c", "p") && $0["pct"] as? Double == r["pct"] as? Double }.count, r["src"] as? String == "schoology" ? 1 : 0, "the app's own record, round \(n): \(r)")
            }
            XCTAssertTrue("\(x["notes"] ?? "")".contains("Ask about the river unit"), "\(x["notes"] ?? "none")"); XCTAssertEqual((x["bookmarks"] as? [[String: Any]])?.filter { $0["title"] as? String == "World History" }.count, 1); XCTAssertEqual(its.count, Set(its.map { at($0, "c", "p") }).count, "nothing twice")
        }
    }

    /// A course's name and the theme, in both directions; and all of it is still there after the app was closed.
    /// An assignment's own page opens in the tab that makes it fit a phone, not as the school's page for a desk.
    /// From the course to the school's own pages in the tab beside it, without Schoology's wide header, which comes back when asked for.
    func testCourseLeadsToSchoology() {
        enter(); tab("Courses"); press("course-World History"); see("folder-Unit 2: Rivers"); press("material-How to cite sources"); web("A page"); XCTAssertTrue(app.tabBars.buttons["Schoology"].isSelected); XCTAssertFalse(app.webViews.links["Notifications"].exists, "its header is away"); shot("page-in-school")
        press("school-more"); app.buttons["Schoology’s own menu"].tap(); XCTAssertTrue(app.webViews.links["Notifications"].waitForExistence(timeout: 5), "and back when asked for"); more("Groups"); web("Groups"); shot("groups")
        tab("Courses"); press("section-grades"); text("Strong thesis", 15); app.buttons["section-more"].tap(); app.buttons["Drawing Board"].tap(); web("Drawing Board")
    }
    func testPagesOpenWhereTheyFit() {
        enter(); press("row-Map quiz prep"); press("open-school"); XCTAssertTrue(app.tabBars.buttons["Schoology"].wait(for: \.isSelected, toEqual: true, timeout: 5)); web("Study the map", 25); XCTAssertFalse(app.buttons["Close"].exists)
        let says = app.webViews.staticTexts["Study the map."].firstMatch, menu = app.webViews.links["Course menu 0"].firstMatch; XCTAssertTrue(says.isHittable, "the work itself, without scrolling"); XCTAssertGreaterThan(menu.frame.minY, says.frame.maxY, "the course's menu comes after it"); let aid = app.webViews.buttons["Reading aid"].firstMatch, name = app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Map quiz prep")).firstMatch; XCTAssertTrue(aid.exists && name.exists); XCTAssertFalse(aid.frame.insetBy(dx: 1, dy: 1).intersects(name.frame), "a tool the school pins to the title does not cover it"); shot("page-in-tab")
        tab("Tasks"); XCTAssertTrue(app.buttons["edit"].waitForExistence(timeout: 5), "back leads to the assignment")
    }
    func testLooksFollowInBothDirections() {
        enter(); tab("Schoology"); web("World History", 25); sleep(5); shot("usual-school")
        tab("Courses"); sleep(2); shot("usual-courses"); XCTAssertFalse(app.buttons["course-Biology"].label.contains("Outline,"), "no comma before a date there is not"); press("course-Biology"); app.buttons["course-options"].tap(); app.buttons["Customize"].tap(); let f = see("nickname"); focus(f); f.typeText("Life"); app.buttons["save"].tap(); tab("Schoology"); web("Life", 20, "a name given in Nexus"); shot("named")
        tab("Today"); app.buttons["settings"].tap(); press("appearance"); wear("nexus-dark"); app.buttons["Close"].firstMatch.tapIfThere(); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        tab("Schoology"); sleep(5); shot("dark"); again(schools); tab("Schoology"); web("Life", 25, "kept"); XCTAssertFalse(app.webViews.textFields["Username"].exists); shot("again")
    }
    /// The extension's background sleeps after two minutes without anything to do. A look chosen after that reaches a page that was left open all the same.
    func testAPageLeftOpenFollowsAfterAPause() {
        func dark() -> Bool {
            guard let i = XCUIScreen.main.screenshot().image.cgImage?.cropping(to: { let g = $0; return CGRect(x: g.width / 60, y: g.height / 2, width: 1, height: 1) }(XCUIScreen.main.screenshot().image.cgImage!)) else { return false }
            var p = [UInt8](repeating: 0, count: 4); let c = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(i, in: CGRect(x: 0, y: 0, width: 1, height: 1)); return Int(p[0]) + Int(p[1]) + Int(p[2]) < 240
        }
        enter(); tab("Schoology"); web("World History", 25); sleep(5); XCTAssertFalse(dark(), "light to begin with"); tab("Today"); sleep(150)
        app.buttons["settings"].tap(); press("appearance"); wear("nexus-dark"); app.buttons["Close"].firstMatch.tapIfThere(); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        tab("Schoology"); var there = false; for _ in 0..<10 where !there { there = dark(); if !there { sleep(1) } }; shot("after-a-pause"); XCTAssertTrue(there, "the page left open wears the new look")
        // And back: "Automatic" is a choice too, not the absence of one. The simulator is light.
        tab("Today"); app.buttons["settings"].tap(); press("appearance"); wear("system"); app.buttons["Close"].firstMatch.tapIfThere(); app.navigationBars.buttons.firstMatch.tap(); app.buttons["Done"].tap()
        tab("Schoology"); for _ in 0..<10 where there { there = dark(); if there { sleep(1) } }; shot("automatic-again"); XCTAssertFalse(there, "the page follows back to Automatic")
    }
    /// Another person on the same phone: their own sign-in, their own Schoology, their own marks. Signing out of one leaves the other alone.
    func testTwoPeopleAndSigningOut() {
        enter(); tab("Schoology"); web("World History", 25)
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons["Add a Schoology account"].tap(); see("school-Alder High School").tap(); signIn("bob"); press("read-now")
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        tab("Schoology"); web("Art History", 25, "bob's own"); XCTAssertFalse(app.webViews.staticTexts["World History"].exists, "nothing of alice's"); XCTAssertFalse(el("extension-problem").exists); shot("bob")
        tab("Today"); app.buttons["settings"].tap(); press("account"); app.buttons["Sign out of Schoology"].tap(); app.buttons["Sign out"].tap(); says("account", "Signed out"); app.buttons["Done"].firstMatch.tap()
        tab("Schoology"); XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 8), "signed out in Nexus is signed out here"); XCTAssertFalse(app.webViews.firstMatch.exists); shot("signed-out")
        tab("Today"); app.buttons["settings"].tap(); app.buttons["Accounts on this phone"].tap(); app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'account-' AND NOT (value CONTAINS 'selected')")).firstMatch.tap(); if app.buttons["Done"].waitForExistence(timeout: 2) { app.buttons["Done"].firstMatch.tap() }
        tab("Schoology"); web("World History", 25, "alice is still signed in"); shot("alice")
    }

    /// Safari with the same extension, on the same phone. It cannot reach the app's data; what is done there is there in Nexus when Nexus is opened, and
    /// the other way with the next page. Signing in there is Safari's own: no session passes between the two.
    /// Nexus set up and read, its extension allowed in Safari, the same student signed in there, Nexus open on the page.
    private func inSafari() -> (XCUIApplication, (String) -> XCUIElement) {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func go(_ t: String) {
            let e = settings.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN %@", t, [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue])).firstMatch
            for _ in 0..<8 where !(e.exists && e.isHittable) { settings.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7)).press(forDuration: 0.05, thenDragTo: settings.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25))); sleep(1) }; e.tap()
            if !settings.navigationBars[t].waitForExistence(timeout: 4), e.exists, e.isHittable { e.tap() }       // a list that is still moving takes a tap for a stop
        }
        func page(_ l: String) -> XCUIElement { safari.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", l)).firstMatch }
        enter(); find("row-Outline"); sleep(3); XCUIDevice.shared.press(.home); sleep(1)       // the whole reading, not only its first step: what is missing comes last
        settings.terminate(); settings.launch(); go("Apps"); go("Safari"); go("Extensions"); let on = settings.switches["Allow Extension"].firstMatch; for _ in 0..<4 where !on.exists { sleep(1); settings.cells.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch.tap(); _ = on.waitForExistence(timeout: 3) }
        XCTAssertTrue(on.exists, "the extension is offered in Settings"); if on.value as? String == "0" { on.switches.firstMatch.exists ? on.switches.firstMatch.tap() : on.tap() }; sleep(1); settings.swipeUp(); sleep(1)
        let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '127.0.0.1' AND elementType IN %@", [XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue])).firstMatch
        if row.waitForExistence(timeout: 3) { row.tap(); sleep(1); let a = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Allow'")).firstMatch; if a.exists { a.tap() }; sleep(1) }
        safari.launch(); safari.open(URL(string: Self.lab + "/home")!); let u = safari.webViews.textFields["Username"]
        for _ in 0..<3 where u.waitForExistence(timeout: 8) { for _ in 0..<4 where !safari.keyboards.firstMatch.exists { u.tap(); _ = safari.keyboards.firstMatch.waitForExistence(timeout: 4) }; u.typeText("alice"); let p = safari.webViews.secureTextFields["Password"]; p.tap(); sleep(1); p.typeText("invented\n"); if u.waitForNonExistence(timeout: 8) { break }; safari.open(URL(string: Self.lab + "/home")!) }      // now and then Safari loses what is typed
        for a in [board, safari] { let b = a.buttons["Not Now"]; if b.waitForExistence(timeout: 2) { b.tap() } }
        sleep(4); safari.open(URL(string: Self.lab + "/home#nexus/home")!); let mark = page("Mark \"Outline\" done")
        if !mark.waitForExistence(timeout: 12) { let o = safari.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Nexus'")).firstMatch; if o.exists { o.tap(); let w = safari.webViews.buttons["Open Nexus"]; if w.waitForExistence(timeout: 3) { w.tap() } } }
        XCTAssertTrue(mark.waitForExistence(timeout: 30), "missing work, in Safari"); shot("safari"); XCTAssertFalse(safari.webViews.buttons["Skip"].exists, "Nexus has welcomed them already")
        return (safari, page)
    }
    func testSafariHearsAndTells() {
        let (safari, page) = inSafari(), mark = page("Mark \"Outline\" done")
        for _ in 0..<5 where mark.frame.maxY > safari.frame.height * 0.7 { safari.swipeUp(velocity: .slow) }; mark.tap(); XCTAssertTrue(mark.waitForNonExistence(timeout: 8), "ticked in Safari"); sleep(4)      // the bars at the bottom cover what lies under them
        app.activate(); tab("Tasks"); XCTAssertTrue(el("row-Outline").waitForNonExistence(timeout: 15), "done in Safari, done in Nexus"); shot("after-safari")
        app.segmentedControls.buttons["Done"].tap(); press("tick-Outline"); gone("row-Outline"); sleep(1); XCUIDevice.shared.press(.home); sleep(1)
        safari.activate(); safari.open(URL(string: Self.lab + "/home#nexus/home")!); XCTAssertTrue(mark.waitForExistence(timeout: 30), "taken back in Nexus, open again in Safari"); shot("safari-again")
    }
    /// Several tabs of one school open at once share one background page and one store: a mark made in one is in the others and in Nexus, once, and comes back everywhere.
    func testSafariWithSeveralTabs() {
        let (safari, page) = inSafari(), one = page("Mark \"Outline\" done"), two = page("Mark \"Map quiz prep\" done"), work = "#nexus/assignments?%7B%22view%22%3A%22all%22%7D"
        /// On this page finished work goes or stays, ticked.
        func done(_ m: XCUIElement, _ yes: Bool = true, _ s: Int = 10) -> Bool { for _ in 0..<s { if (!m.exists || "\(m.value ?? "")" == "1") == yes { return true }; sleep(1) }; return false }
        /// Which tab is in front: each has a name of its own.
        func front() -> String { safari.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'TabDocument'")).firstMatch.identifier.components(separatedBy: "UUID=").last?.components(separatedBy: "&").first ?? "" }
        func go(_ to: String, right: Bool) { let bar = safari.textFields["TabBarItemTitle"].firstMatch; for _ in 0..<4 where front() != to { for _ in 0..<3 where !bar.waitForExistence(timeout: 2) { safari.swipeDown() }; right ? bar.swipeRight() : bar.swipeLeft(); sleep(2) }; XCTAssertEqual(front(), to, "that tab") }
        func tick(_ m: XCUIElement) { for _ in 0..<6 where m.frame.maxY > safari.frame.height * 0.7 { safari.swipeUp(velocity: .slow) }; for _ in 0..<6 where m.frame.minY < 120 { safari.swipeDown(velocity: .slow) }; m.tap(); XCTAssertTrue(done(m), "ticked"); print("MARK", m.exists, m.exists ? "\(m.value ?? "nil")" : "") }
        safari.open(URL(string: Self.lab + "/home?tab=1" + work)!); XCTAssertTrue(two.waitForExistence(timeout: 120), "what lies in folders is read in a second pass"); let first = front(); safari.open(URL(string: Self.lab + "/home?tab=2" + work)!); sleep(3)
        XCTAssertTrue(one.waitForExistence(timeout: 30)); XCTAssertTrue(two.waitForExistence(timeout: 10)); let second = front(); XCTAssertNotEqual(second, first, "a second tab"); shot("tab-2")
        // Safari keeps the extension's data between runs, and this test ends with the second one done.
        if "\(two.value ?? "")" == "1" { for _ in 0..<6 where two.frame.maxY > safari.frame.height * 0.7 { safari.swipeUp(velocity: .slow) }; two.tap(); XCTAssertTrue(done(two, false), "taken back from the last run"); sleep(3) }
        tick(one); go(first, right: true); XCTAssertTrue(done(one), "ticked in one tab, ticked in the other"); XCTAssertTrue(done(two, false)); shot("tab-1")
        tick(two); go(second, right: false); XCTAssertTrue(done(two), "and back"); XCTAssertTrue(done(one), "the first mark was not lost by the second"); sleep(4)
        app.activate(); tab("Tasks"); for r in ["row-Outline", "row-Map quiz prep"] { XCTAssertTrue(el(r).waitForNonExistence(timeout: 15), r) }
        app.segmentedControls.buttons["Done"].tap(); for r in ["row-Outline", "row-Map quiz prep"] { see(r); XCTAssertEqual(app.descendants(matching: .any).matching(identifier: r).count, 1, "once: " + r) }; shot("both-done")
        press("tick-Outline"); gone("row-Outline"); sleep(1); XCUIDevice.shared.press(.home); sleep(1); safari.activate()
        XCTAssertTrue(done(one, false, 150), "taken back in Nexus: an open tab hears of it within its two minutes"); go(first, right: true); XCTAssertTrue(done(one, false, 15), "and so does the other"); XCTAssertTrue(done(two)); shot("after-nexus")
    }
}
