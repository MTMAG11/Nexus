#if DEBUG
import AppKit
import SwiftUI
import WebKit
import NexusCore

/// Signs in to the invented school (NexusMobile/lab), reads it and walks through everything a course shows, saying what was found and saving a picture of
/// each screen. Debug builds only, and only with data of its own: scripts/school-check.sh.
@MainActor enum SchoolCheck {
    private static var lines: [String] = [], out = URL(fileURLWithPath: "/")
    private static func say(_ ok: Bool, _ what: String) { lines.append((ok ? "ok   " : "FAIL ") + what); try? lines.joined(separator: "\n").write(to: out.appendingPathComponent("result.txt"), atomically: true, encoding: .utf8) }
    private static func until(_ seconds: Double, _ what: () async -> Bool) async -> Bool { let end = Date().addingTimeInterval(seconds); while Date() < end { if await what() { return true }; try? await Task.sleep(for: .milliseconds(150)) }; return await what() }
    private static func picture(_ name: String, _ w: NSWindow? = nil) {
        guard let w = w ?? NSApp.windows.first(where: { $0.title != "Focus" && $0.canBecomeMain && $0.isVisible }), let v = w.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
    }
    private static func lab(_ path: String) async -> String { (try? await URLSession.shared.data(from: SchoolSite.lab.appendingPathComponent(path))).map { String(decoding: $0.0, as: UTF8.self) } ?? "" }
    private static func lab(set q: String) async { _ = try? await URLSession.shared.data(from: URL(string: SchoolSite.lab.absoluteString + "/lab/" + q)!) }

    static func runIfRequested(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let to = env["NEXUSDESK_SCHOOLCHECK"], env["NEXUSDESK_HOME"] != nil else { return }
        out = URL(fileURLWithPath: to)
        Task { await walk(model); say(true, "DONE"); for k in [session].compactMap({ $0 }) { await SchoolSession.forget(k) }; NSApp.terminate(nil) }
    }
    private static var session: UUID?

    private static func signIn(_ who: String, _ model: AppModel) async -> (SyncAccount, UUID)? {
        let id = UUID(), page = SchoolSession(site: SchoolSite(host: SchoolSite.labHost), session: id); defer { page.close() }
        page.open("login")
        _ = await until(15) { (try? await page.web.evaluateJavaScript("!!document.querySelector('[name=pass]')")) as? Bool == true }
        _ = try? await page.web.evaluateJavaScript("document.querySelector('[name=user]').value='\(who)';document.querySelector('[name=pass]').value='x';document.forms[0].submit();0")
        guard await until(20, { page.user != nil }), let u = page.user else { return nil }; return (u, id)
    }
    private static func walk(_ model: AppModel) async {
        let s = model.school; model.edit { $0.preferences.onboardingDone = true }
        try? await Task.sleep(for: .seconds(1))
        model.section = .school; try? await Task.sleep(for: .seconds(1)); picture("0-before")
        s.isSigningIn = true; try? await Task.sleep(for: .seconds(2)); if let w = NSApp.windows.first(where: { $0.sheetParent != nil }) { picture("1-sign-in", w) }; s.isSigningIn = false
        guard let (who, id) = await signIn("alice", model) else { say(false, "signed in"); return }; session = id
        say(who.userId == "4242", "the page says who it is")
        do { try await s.connect(who, session: id, grades: true) } catch { say(false, "connect: \(error.localizedDescription)"); return }
        say(model.data.syncLink?.account == who, "this Mac is for that account")
        say(await until(120) { s.lastRead != nil }, "read \(s.problem.map { "\($0)" } ?? "")")
        let courses = s.courses; say(!courses.isEmpty, "\(courses.count) courses, \(model.data.assignments.count) assignments")
        guard let c = courses.first(where: { $0.sections.contains("7100") }) else { say(false, "the invented course is here"); return }
        say(model.grade(for: c) != nil, "its grade is shown"); let history = (try? GradeHistory.read(in: s.home!.appendingPathComponent("Grades"))) ?? []; say(!history.isEmpty, "and recorded: \(history.count)")
        picture("2-courses")

        let front = PageOnScreen<MaterialPage>(); await front.show(PageShelf.materials("7100", nil), "materials", s.address(c, "materials"), s.pages, force: true) { $0.found }
        say(front.page?.items.isEmpty == false, "materials: \(front.page?.items.count ?? 0), sections: \(front.page?.sections?.map(\.key).joined(separator: " ") ?? "none")")
        s.go(c.id, "materials"); try? await Task.sleep(for: .seconds(2)); picture("3-materials")
        if let f = front.page?.items.first(where: { $0.kind == "folder" }) {
            let p = FolderPlace(course: c.id, school: "7100", folder: f.folder, path: [f.title], color: f.color), live = PageOnScreen<MaterialPage>()
            s.path = [.folder(p)]; try? await Task.sleep(for: .seconds(2)); picture("4-folder")
            await live.show(PageShelf.materials("7100", f.folder), "materials", nil, s.pages) { $0.found }; say(live.page?.items.isEmpty == false, "folder: \(live.page?.items.count ?? 0)")
        } else { say(false, "a folder") }
        for t in ["grades", "updates", "members", "work"] { s.go(c.id, t); try? await Task.sleep(for: .seconds(2.5)); picture("5-\(t)") }
        let kept = s.pages.shelf!
        let report = kept.read(PageShelf.grades("7100"), GradePage.self)?.page.course; say(report?.periods.isEmpty == false, "grade report: \(report?.periods.flatMap { $0.items + $0.categories.flatMap(\.items) }.count ?? 0) rows")
        if let report, let i = report.periods.flatMap({ $0.items + $0.categories.flatMap(\.items) }).first(where: { $0.score != nil && $0.max != nil }) { let w = WhatIf.work(report, [i.entry: .init(score: 0, max: i.max)]); say(w?.percent != nil && w?.percent != w?.before, "what if: \(w?.before ?? -1) to \(w?.percent ?? -1)") } else { say(false, "what if") }
        say((kept.read("updates-7100", FeedPage.self)?.page.items.count ?? 0) > 0, "updates: \(kept.read("updates-7100", FeedPage.self)?.page.items.count ?? 0)")
        say((kept.read("members-7100", MemberPage.self)?.page.items.count ?? 0) > 0, "members: \(kept.read("members-7100", MemberPage.self)?.page.items.count ?? 0)")
        if let a = model.data.assignments.first(where: { $0.schoologyID == "8000002" }) {
            s.show(a.id); try? await Task.sleep(for: .seconds(4)); picture("6-assignment")
            let w = kept.read("work-8000002", WorkPage.self)?.page; say(w?.submit.isEmpty == false, "assignment: \(w?.text.count ?? 0) letters, \(w?.mine.count ?? 0) handed in, \(w?.talk?.count ?? 0) comments, \(w?.criteria?.count ?? 0) rubric rows")
            say(kept.read("handed-8000002", SubmissionPage.self)?.page.items.isEmpty == false, "feedback: \(kept.read("handed-8000002", SubmissionPage.self)?.page.items.count ?? 0)")
            let posts = await lab("lab/posts")
            if let to = w?.submit { s.open(to, a.title, itself: true); _ = await until(10) { NSApp.windows.contains { $0.title == a.title } }; try? await Task.sleep(for: .seconds(3)); say(NSApp.windows.contains { $0.title == a.title }, "handing in opens the school's own page in a window"); let after = await lab("lab/posts"); say(after == posts, "and nothing was sent by itself"); NSApp.windows.first { $0.title == a.title }?.close() }
        } else { say(false, "the invented assignment") }
        if let d = kept.read(PageShelf.materials("7100", nil), MaterialPage.self)?.page.items.first(where: { $0.url.hasSuffix("/61001") }) { s.go(c.id, "materials"); s.path = [.talk(DiscussionPlace(url: d.url, title: d.title, course: c.id))]; try? await Task.sleep(for: .seconds(3)); picture("7-discussion"); say(kept.read("talk-61001", DiscussionPage.self)?.page.posts.isEmpty == false, "discussion: \(kept.read("talk-61001", DiscussionPage.self)?.page.posts.count ?? 0) posts") } else { say(false, "the invented discussion") }
        model.section = .letters; try? await Task.sleep(for: .seconds(3)); picture("8-inbox")
        say((kept.read("notifications", NotePage.self)?.page.items.count ?? 0) > 0, "notifications: \(kept.read("notifications", NotePage.self)?.page.items.count ?? 0)")
        await s.messages.show("messages", "messages", "https://\(s.host)/messages", s.pages, force: true) { $0.found }; say((s.messages.page?.items.count ?? 0) > 0, "messages: \(s.messages.page?.items.count ?? 0)")
        if let t = front.page?.items.first(where: { $0.kind != "assignment" })?.title.split(separator: " ").first { say(!s.pages.find(String(t)).isEmpty, "search finds materials"); model.searchFor = String(t); model.showSearch = true; try? await Task.sleep(for: .seconds(2)); if let w = NSApp.windows.first(where: { $0.sheetParent != nil }) { picture("9-search", w) }; model.showSearch = false }

        // Without a connection everything read before is still here.
        await lab(set: "set?down=on"); s.pages.close()
        let off = PageOnScreen<MaterialPage>(); await off.show(PageShelf.materials("7100", nil), "materials", s.address(c, "materials"), s.pages, force: true) { $0.found }
        say(off.page?.items.isEmpty == false && off.problem != nil, "offline: kept pages shown, and it says so (\(off.problem.map { "\($0)" } ?? "nothing said"))")
        await lab(set: "set?down=off")
        // Another student signing in changes nothing here.
        let n = model.data.assignments.count
        if let (bob, other) = await signIn("bob", model) { do { try await s.connect(bob, session: other, grades: true); say(false, "another account was let in") } catch { say(model.data.syncLink?.account == who && model.data.assignments.count == n, "another student is refused, and nothing changed") }; await SchoolSession.forget(other) } else { say(false, "the other student signs in") }
        // The sign-in ends at the school.
        await lab(set: "expire?alice"); s.pages.close(); await s.read(); say(s.problem == .signedOut, "an ended sign-in is noticed (\(s.problem.map { "\($0)" } ?? "no problem"))")
        say(model.data.assignments.count == n, "and the work stays")
        // Grades taken back: their pages go, the record stays until it is erased.
        s.setGrades(false); say(kept.read(PageShelf.grades("7100"), GradePage.self) == nil && kept.read("handed-8000002", SubmissionPage.self) == nil, "no grade pages without permission")
        say(((try? GradeHistory.read(in: s.home!.appendingPathComponent("Grades"))) ?? []) == history, "the record of grades stays")
        let b = try? BackupExtras.gather(model.data, home: AppPaths.root); say(Set(b?.history ?? []).isSuperset(of: history), "and is in a backup")
        s.go(c.id, "materials"); try? await Task.sleep(for: .seconds(2)); picture("a-signed-out")
        await s.signOut(); say(!s.isIn && s.hasPages && session != nil, "signed out, and what was read is still here")
    }
}
#endif
