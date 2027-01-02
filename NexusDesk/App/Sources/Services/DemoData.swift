#if DEBUG
import Foundation
import NexusCore
import AppKit
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// Made-up data for looking at the app while designing it (Debug builds only, `NEXUSDESK_DEMO=1`, only into an empty
/// "Test data" folder). Nothing here is anyone's record: invented courses, work and times, relative to today.
enum DemoData {
    static let demoAccount = SyncAccount(host: "demo.schoology.com", userId: "1")
    static func seedIfRequested(_ store: Store) {
        let env = ProcessInfo.processInfo.environment
        guard env["NEXUSDESK_DEMO"] == "1", env["NEXUSDESK_HOME"] != nil else { return }
        // As when a student connects their school: what is here becomes known to the exchange, so that other devices get it too.
        defer { if store.data.syncLink?.account == demoAccount, !store.data.tasks.isEmpty, !store.data.sharedValues.contains(where: { $0.key.hasPrefix("tk:") }) { _ = try? store.mutate(stamping: false) { SharedSync.link(demoAccount, in: &$0, replica: store.replica, now: Date()) } } }
        guard store.data.courses.isEmpty, store.data.tasks.isEmpty else { return }
        var cal = Calendar.current
        // Debug only: NEXUSDESK_SCHOOLZONE=<identifier> sets the school's time zone, to look at a school on a different clock than the Mac.
        // Set before the events are, as it always is in use: they are written on the clock known at the time.
        if let zone = env["NEXUSDESK_SCHOOLZONE"].flatMap(TimeZone.init(identifier:)) {
            cal.timeZone = zone
            _ = try? store.mutate(stamping: false) { $0.preferences.schoolTimeZone = zone.identifier }
        }
        func day(_ offset: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
            cal.date(byAdding: .minute, value: hour * 60 + minute, to: cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: MainActor.assumeIsolated { AppModel.clock() }))!)!
        }
        let covers = makeCovers()
        seedGrades()
        _ = try? store.mutate(stamping: false) { d in
            d.preferences.onboardingDone = true
            if d.syncLink == nil { d.syncLink = SyncLink(account: demoAccount, now: Date()) }
            if let id = env["NEXUSDESK_LOOK"] { var l = LookState(); l.theme = id; d.preferences.look = l }
            let names: [(String, String, String)] = [("Biology 2", "#3E8EDE", "7101"), ("English Literature", "#D9547A", "7102"), ("Algebra 2", "#E8912D", "7103"),
                                                     ("World History", "#8A6BD1", "7104"), ("Spanish 3", "#5FA05A", "7105"), ("Studio Art", "#C9A227", "7106")]
            d.courses = names.enumerated().map { i, n in var c = Course(name: n.0, colorHex: n.1); c.schoologyIDs = [n.2]; if ProcessInfo.processInfo.environment["NEXUSDESK_OWNCOVERS"] != nil, i < covers.count { c.cover = covers[i] }; if i == 1 { c.pinned = true }; return c }
            // Debug only, for resource comparison: NEXUSDESK_ART=<folder of animated GIFs> gives every course an animated cover and the page an
            // animated background (NEXUSDESK_ANIMATED=covers|background|both).
            if let art = env["NEXUSDESK_ART"], let mode = env["NEXUSDESK_ANIMATED"] {
                let files = ((try? FileManager.default.contentsOfDirectory(atPath: art)) ?? []).filter { $0.hasSuffix(".gif") }.sorted()
                func asset(_ i: Int) -> String? {
                    guard i < files.count, let data = try? Data(contentsOf: URL(fileURLWithPath: art).appendingPathComponent(files[i])) else { return nil }
                    let url = "data:image/gif;base64," + data.base64EncodedString()
                    return AssetStore.store(url) == .refused ? nil : "asset:" + AssetStore.id(of: url)
                }
                if mode == "covers" || mode == "both" { for i in d.courses.indices { if let r = asset(i) { d.courses[i].cover = r } } }
                if mode == "background" || mode == "both" {
                    var l = d.preferences.look ?? LookState(); l.backgroundArt = asset(9)
                    var bg = ThemeSpec.Background(); bg.enabled = true; bg.kind = "library"; bg.media = "px-demo"; bg.opacity = 0.5; bg.animate = true
                    if let data = try? JSONEncoder().encode(bg), let v = try? JSONDecoder().decode(JSONValue.self, from: data) { l.tweaks[l.theme ?? "nexus-light"] = .object(["background": v]) }
                    d.preferences.look = l
                }
            }
            func a(_ title: String, _ course: Int, _ due: Date, time: Bool = true, done: Bool = false, mins: Int? = nil) -> Assignment {
                var x = Assignment(title: title, dueDate: due, hasTime: time)
                x.courseID = d.courses[course].id; x.courseName = d.courses[course].name; x.estimatedMinutes = mins
                if done { x.completedAt = Date() }
                return x
            }
            d.assignments = [
                a("Cell respiration lab report", 0, day(0, 23, 59), mins: 60), a("Chapter 12 reading questions", 1, day(0, 18), mins: 40),
                a("Quadratics problem set 4", 2, day(1, 8, 30), mins: 35), a("Primary source response", 3, day(1, 23, 59)),
                a("Vocabulario unidad 6", 4, day(2, 8, 0), mins: 20), a("Still life, final pass", 5, day(4, 15, 0), mins: 90),
                a("Unit 5 test: Genetics", 0, day(5, 9, 0), mins: 120), a("Essay draft, The Great Gatsby", 1, day(6, 23, 59), mins: 90),
                a("Late: reflection journal", 3, day(-2, 23, 59)), a("Midterm study guide", 2, day(-1, 23, 59), done: true),
            ]
            var t1 = TaskItem(title: "Email Ms. Okafor about the lab partner", dueDate: day(0, 15), hasTime: true); t1.priority = .high
            var t2 = TaskItem(title: "Print permission slip", dueDate: day(1)); t2.priority = .medium
            var t3 = TaskItem(title: "Buy a sketchbook"); t3.category = "Errands"
            let t4 = TaskItem(title: "Practice piano, 30 minutes", dueDate: day(0, 19), hasTime: true)
            d.tasks = [t1, t2, t3, t4]
            var p = Project(name: "Science fair"); p.deadline = day(21); p.colorHex = names[0].1
            p.milestones = [Milestone(title: "Choose a question"), Milestone(title: "Run the experiment"), Milestone(title: "Build the board")]
            var q = Project(name: "College list"); q.icon = "graduationcap.fill"; q.colorHex = "#8A6BD1"
            d.projects = [p, q]
            var e1 = EventItem(title: "Robotics club", start: day(0, 16), end: day(0, 17, 30)); e1.category = .activity; e1.location = "Room 204"
            var e2 = EventItem(title: "Dentist", start: day(2, 15), end: day(2, 16)); e2.category = .appointment
            var e3 = EventItem(title: "Orchestra rehearsal", start: day(-6, 17), end: day(-6, 18, 30)); e3.category = .activity
            e3.recurrence = RecurrenceRule(frequency: .weekly); e3.recurrence?.weekdays = [3, 5]
            var e4 = EventItem(title: "Family trip", start: day(3), end: day(5), allDay: true); e4.category = .personal
            var e5 = EventItem(title: "Movie night", start: day(3, 21), end: day(4, 0, 30)); e5.category = .personal
            var e6 = EventItem(title: "Study group", start: day(0, 16, 30), end: day(0, 18)); e6.category = .school; e6.location = "Library"
            var t5 = TaskItem(title: "Outline essay", dueDate: day(1, 16), hasTime: true); t5.blockEnd = day(1, 17); t5.courseID = d.courses[1].id
            d.tasks.append(t5)
            d.events = [e1, e2, e3, e4, e5, e6]
            var tt = Timetable.starter(.alternatingDays, name: "Fall", start: LocalDate(year: cal.component(.year, from: Date()), month: 1, day: 1), rotationLength: 2, periods: 6)
            tt.classes = d.courses.map { c in var k = SchoolClass(name: c.name, colorHex: c.colorHex); k.courseID = c.id; k.room = "Room \(100 + Int.random(in: 1...40))"; return k }
            tt.periods = tt.classes.enumerated().map { i, k in PeriodDef(label: "\(i + 1)", classID: k.id) }
            for t in tt.templates.indices { for b in tt.templates[t].blocks.indices { tt.templates[t].blocks[b].period = "\(b + 1)" } }
            d.timetables = [tt]
            // Debug only: NEXUSDESK_CLEARDAY=1 leaves nothing due today, to look at the empty state.
            if env["NEXUSDESK_CLEARDAY"] == "1" {
                d.events = []; d.timetables = []
                for i in d.tasks.indices { d.tasks[i].completedAt = Date() }
                d.projects = []; d.assignments = Array(d.assignments.prefix(1)); d.assignments[0].dueDate = day(11, 9); d.assignments[0].completedAt = nil
            }
        }
    }

    // MARK: Pictures and grades (made up)

    /// Three drawn stills and one animated GIF, filed in the asset store like pictures from the extension; returns `asset:<id>` references.
    private static func makeCovers() -> [String] {
        func rep(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage? {
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            draw(ctx); return ctx.makeImage()
        }
        func gradient(_ ctx: CGContext, _ w: Int, _ h: Int, _ a: [CGFloat], _ b: [CGFloat]) {
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [CGColor(red: a[0], green: a[1], blue: a[2], alpha: 1), CGColor(red: b[0], green: b[1], blue: b[2], alpha: 1)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: w, y: h), options: [])
        }
        func png(_ image: CGImage) -> String {
            let d = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil) else { return "" }
            CGImageDestinationAddImage(dest, image, nil); CGImageDestinationFinalize(dest)
            return "data:image/png;base64," + (d as Data).base64EncodedString()
        }
        var urls: [String] = []
        let palettes: [([CGFloat], [CGFloat])] = [([0.05, 0.25, 0.45], [0.25, 0.7, 0.8]), ([0.45, 0.1, 0.25], [0.95, 0.55, 0.45]), ([0.35, 0.2, 0.05], [0.95, 0.75, 0.3])]
        for (i, p) in palettes.enumerated() {
            if let img = rep(640, 220, { ctx in
                gradient(ctx, 640, 220, p.0, p.1)
                ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
                for k in 0..<6 { ctx.fillEllipse(in: CGRect(x: 60 + k * 100 + i * 17, y: 30 + (k * 37) % 120, width: 150, height: 150)) }
                ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.18))
                ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 40 + i * 14))
            }) { urls.append(png(img)) }
        }
        // a small animated loop: a sun sliding over a ridge
        let gifData = NSMutableData()
        if let dest = CGImageDestinationCreateWithData(gifData, UTType.gif.identifier as CFString, 8, nil) {
            CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for f in 0..<8 {
                if let img = rep(320, 110, { ctx in
                    gradient(ctx, 320, 110, [0.12, 0.08, 0.3], [0.85, 0.4, 0.5])
                    ctx.setFillColor(CGColor(red: 1, green: 0.9, blue: 0.6, alpha: 1))
                    ctx.fillEllipse(in: CGRect(x: 30 + f * 32, y: 50 + abs(4 - f) * 3, width: 34, height: 34))
                    ctx.setFillColor(CGColor(red: 0.06, green: 0.04, blue: 0.14, alpha: 1))
                    ctx.move(to: CGPoint(x: 0, y: 0)); ctx.addLine(to: CGPoint(x: 0, y: 40))
                    for x in stride(from: 0, through: 320, by: 40) { ctx.addLine(to: CGPoint(x: x, y: 30 + (x / 40 % 2) * 22)) }
                    ctx.addLine(to: CGPoint(x: 320, y: 0)); ctx.fillPath()
                }) {
                    CGImageDestinationAddImage(dest, img, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.18]] as CFDictionary)
                }
            }
            CGImageDestinationFinalize(dest)
            urls.append("data:image/gif;base64," + (gifData as Data).base64EncodedString())
        }
        var refs: [String] = urls.map { _ in "" }
        for (i, u) in urls.enumerated() where AssetStore.store(u) != .refused { refs[i] = "asset:" + AssetStore.id(of: u) }
        // Biology and English get stills, World History the GIF, Algebra a still; Spanish and Art are drawn from their colour.
        return [refs[0], refs[1], refs[2], refs.count > 3 ? refs[3] : "", "", ""]
    }

    /// Debug only: `NEXUSDESK_SNAPSHOT=<file>` imports a snapshot into the test data at launch and `NEXUSDESK_REPORT=<file>` writes
    /// counts only (never titles) so a mapping can be checked without reading anyone's records.
    @MainActor static func importAndReport(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard model.isTestData else { return }
        if let path = env["NEXUSDESK_SNAPSHOT"], model.data.assignments.isEmpty { model.importSnapshot(URL(fileURLWithPath: path)) }
        guard let out = env["NEXUSDESK_REPORT"] else { return }
        let now = model.now, d = model.data
        let live = d.assignments.filter { $0.deletedAt == nil }
        var lines: [String] = []
        lines.append("assignments \(live.count), open \(live.filter { $0.isOpen }.count), archived \(live.filter { $0.archivedAt != nil }.count)")
        lines.append("overdue \(live.filter { $0.isOverdue(now: now) }.count), settledBySchool \(live.filter { $0.isSettledBySchool }.count), unverifiedPast \(live.filter { $0.isUnverifiedPast }.count)")
        lines.append("flaggedByExtension \(live.filter { $0.source(.browserExtension)?.outstanding == true }.count), missing \(live.filter { $0.school?.submission == .missing }.count)")
        lines.append("courses \(d.courses.count), withColor \(d.courses.filter { !$0.colorHex.isEmpty }.count), withCover \(d.courses.filter { $0.cover != nil }.count), withCoverArt \(d.courses.filter { $0.coverAssetID != nil }.count), withGrade \(d.courses.filter { model.grade(for: $0) != nil }.count)")
        let miss = live.filter { $0.school?.submission == .missing }
        lines.append("missing: pastDue \(miss.filter { ($0.dueDate ?? .distantFuture) < now }.count), open \(miss.filter { $0.isOpen }.count), completed \(miss.filter { $0.completedAt != nil }.count), keptOpenFalse \(miss.filter { $0.keptOpen == false }.count)")
        lines.append("timezone \(d.preferences.schoolTimeZone ?? "none")")
        try? lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
    }

    /// Debug only: `NEXUSDESK_SHOTS=<folder>` with `NEXUSDESK_SIZES=940x620,1680x1000` has the app draw its own window for each calendar view and
    /// leave. It needs no permission to see the screen and touches test data only. Materials behind the window are not drawn.
    @MainActor static func drawIfRequested(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard model.isTestData, let out = env["NEXUSDESK_SHOTS"] else { return }
        let sizes = (env["NEXUSDESK_SIZES"] ?? "1200x780").split(separator: ",").compactMap { s -> NSSize? in
            let n = s.split(separator: "x").compactMap { Double($0) }; return n.count == 2 ? NSSize(width: n[0], height: n[1]) : nil }
        Task { @MainActor in
            try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            if let tab = env["NEXUSDESK_SETTINGSTAB"] {              // one Settings page instead, by its name
                UserDefaults.standard.set(tab, forKey: "settingsTab"); model.section = .settings; try? await Task.sleep(for: .seconds(2.5)); NSApp.activate()
                FileHandle.standardError.write(Data(("windows: " + NSApp.windows.map { "\($0.title) \($0.isVisible) \(Int($0.frame.width))" }.joined(separator: "; ") + "\n").utf8))
                if let t = env["NEXUSDESK_TRY"] { model.tryingTheme = t }; try? await Task.sleep(for: .seconds(1.5))
                if let w = NSApp.windows.first(where: { $0.isVisible && $0.title.hasSuffix("Settings") }), let v = w.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/settings.png"))
                }
                NSApp.terminate(nil); return
            }
            if let file = env["NEXUSDESK_ICON"] {                      // the Dock icon: one of the list, a picture of one's own, the theme's, and none; and the gallery
                func keep(_ n: String, _ rep: NSBitmapImageRep?) { try? rep?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(n).png")) }
                @MainActor func dock(_ n: String) async { try? await Task.sleep(for: .seconds(1)); keep(n, NSApp.applicationIconImage?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))) }
                await dock("dock-own"); model.wear(icon: DeskIcon(ref: "lib:pixel-cat")); await dock("dock-cat")
                _ = model.keepPicture(at: URL(fileURLWithPath: file)); if let p = model.data.preferences.pictures?.first { model.wear(icon: DeskIcon(ref: "asset:" + p.id, focus: ArtFocus(x: 30, y: 0, zoom: 1.6))) }; await dock("dock-photo")
                UserDefaults.standard.set("Icons", forKey: "libraryPart"); UserDefaults.standard.set("Appearance", forKey: "settingsTab"); model.section = .settings; try? await Task.sleep(for: .seconds(3))
                if let v = NSApp.windows.first(where: { $0.isVisible && $0.title == "Appearance" })?.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); keep("gallery", rep) }
                model.edit { $0.preferences.deskIconMatches = true; var l = $0.preferences.look ?? LookState(); l.theme = "ringed-giant"; $0.preferences.look = l }; await dock("dock-theme")
                model.wear(icon: nil); await dock("dock-reset"); NSApp.terminate(nil); return
            }
            if let t = env["NEXUSDESK_MENU"] {                       // text in the menu bar once froze the app: see whether it lives
                UserDefaults.standard.set(true, forKey: "menuBarEnabled"); model.edit { $0.preferences.menuBarTitle = t }; try? await Task.sleep(for: .seconds(6))
                FileHandle.standardError.write(Data("alive\n".utf8)); NSApp.terminate(nil); return
            }
            if env["NEXUSDESK_FOCUS"] != nil {                       // the timer's window: choosing, running, paused, over
                func keep(_ n: String, _ w: NSWindow?) { if let v = w?.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(n).png")) } }
                func small() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.title == "Focus" } }
                let a = model.data.assignments.first { !$0.isCompleted }; model.open(.focus(a.map { .assignment($0.id) }, minutes: 45)); try? await Task.sleep(for: .seconds(2)); keep("focus-1", small())
                model.focus = .on(a.map { .assignment($0.id) }, in: model.data, minutes: 45, now: Date().addingTimeInterval(-754)); try? await Task.sleep(for: .seconds(1.5)); keep("focus-2", small()); keep("focus-main", NSApp.windows.first { $0.canBecomeMain && $0.isVisible && $0.title != "Focus" })
                let before = model.data.workSessions.count; model.focus?.start = Date().addingTimeInterval(-3000); try? await Task.sleep(for: .seconds(2)); keep("focus-3", small())
                FileHandle.standardError.write(Data("filed: \(model.data.workSessions.count - before) of \(model.data.workSessions.last?.actualMinutes ?? 0) min\n".utf8)); model.stopFocus()
                NSApp.terminate(nil); return
            }
            if let words = env["NEXUSDESK_ZONES"] {                  // the list of time zones: the short one, then what a search finds
                for (n, q) in ["", words].enumerated() {
                    let w = NSWindow(contentViewController: NSHostingController(rootView: ZoneList(chosen: "America/Los_Angeles", query: q) { _ in }.environment(model))); w.makeKeyAndOrderFront(nil); try? await Task.sleep(for: .seconds(1.5))
                    if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/zones-\(n).png")) }
                }
                NSApp.terminate(nil); return
            }
            if env["NEXUSDESK_SHEET"] == "days" {                     // the window for breaks and days off instead
                model.section = .schedule; try? await Task.sleep(for: .seconds(1)); model.timetableSheet = .days(nil); try? await Task.sleep(for: .seconds(2))
                if let w = NSApp.windows.first(where: { $0.attachedSheet != nil })?.attachedSheet, let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/days.png"))
                }
                NSApp.terminate(nil); return
            }
            if let t = env["NEXUSDESK_TRY"] {                          // Today and Courses in a theme, as if it had been applied from the library
                model.tryingTheme = t; model.applyTrying()
                for sec in [Section.dashboard, .school] {
                    model.section = sec; try? await Task.sleep(for: .seconds(2))
                    if let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }), let v = w.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                        v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(t)-\(sec.rawValue).png"))
                    }
                }
                NSApp.terminate(nil); return
            }
            if env["NEXUSDESK_STUDIO"] != nil {                        // every subject of Studio over Home, and the first screen
                func keep(_ n: String, _ w: NSWindow?) { if let v = w?.contentView?.superview ?? w?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(n).png")) } }
                let w = NSApp.windows.first { $0.canBecomeMain && $0.isVisible }; w?.setContentSize(sizes[0]); model.section = .dashboard
                for x in Studio.Subject.allCases { model.openStudio(x); try? await Task.sleep(for: .seconds(x == .themes ? 5 : 2)); keep("studio-\(x.rawValue)", w) }
                model.adjust { $0.look.theme = "hanami" }; model.studio?.subject = .themes; try? await Task.sleep(for: .seconds(2)); keep("studio-tried", w); model.closeStudio(keep: false); try? await Task.sleep(for: .seconds(1)); keep("studio-left", w)
                model.edit { $0.preferences.onboardingDone = false }; try? await Task.sleep(for: .seconds(4)); keep("first", NSApp.windows.first { $0.sheetParent != nil }); NSApp.terminate(nil); return
            }
            if let rounds = env["NEXUSDESK_ROUNDS"].flatMap(Int.init) {    // every screen, calendar view and course again and again, to see whether memory keeps growing
                for n in 1...rounds {
                    for sec in Section.allCases where sec != .settings { model.section = sec; try? await Task.sleep(for: .milliseconds(120)) }
                    model.section = .calendar; for m in CalendarMode.allCases { model.calendarMode = m; try? await Task.sleep(for: .milliseconds(120)) }
                    model.section = .school; for c in model.data.courses.prefix(6) { model.selectedCourseID = c.id; try? await Task.sleep(for: .milliseconds(120)) }; model.selectedCourseID = nil
                    FileHandle.standardError.write(Data("round \(n)\n".utf8))
                }
                model.section = .dashboard; try? await Task.sleep(for: .seconds(60)); NSApp.terminate(nil); return
            }
            if env["NEXUSDESK_HIDEGRADES"] != nil { model.gradesHidden = true }
            if env["NEXUSDESK_STARS"] != nil { for a in model.data.assignments.filter({ $0.completedAt == nil && $0.dueDate != nil }).prefix(2) { model.star([a.id], true) } }
            if env["NEXUSDESK_SIDEBAR"] != nil {                       // the sidebar alone, wide and compact: inside the window it is glass, which cannot be drawn this way
                for compact in [false, true] {
                    let v = NSHostingView(rootView: SidebarView(compact: .constant(compact)).modifier(DeskThemed()).environment(model).frame(width: compact ? 64 : 220, height: 760))
                    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: compact ? 64 : 220, height: 760), styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = v; w.orderFront(nil)
                    try? await Task.sleep(for: .seconds(1.5))
                    if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/sidebar-\(compact ? "compact" : "wide").png")) }
                    w.close()
                }
                NSApp.terminate(nil); return
            }
            if let sheets = env["NEXUSDESK_SHEETS"] {                  // sheets by name: setup, school, report
                for n in sheets.split(separator: ",") {
                    switch n { case "setup": model.timetableSheet = .setup; case "school": model.setupSchool = "uprep-us"; model.setupStep = 1; model.timetableSheet = .setup; default: model.showReport = true }
                    try? await Task.sleep(for: .seconds(2))
                    if let v = NSApp.windows.first(where: { $0.sheetParent != nil && $0.isVisible })?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/sheet-\(n).png")) }
                    model.timetableSheet = nil; model.showReport = false; try? await Task.sleep(for: .seconds(1.5))
                }
                NSApp.terminate(nil); return
            }
            if env["NEXUSDESK_SHOTALL"] != nil {                       // every screen once, at each size
                for size in sizes { for sec in Section.allCases where sec != .settings {
                    model.section = sec
                    guard let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) else { continue }
                    w.setContentSize(size); try? await Task.sleep(for: .seconds(1.5))
                    if let v = w.contentView?.superview, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(sec.rawValue)-\(Int(size.width)).png")) }
                } }
                NSApp.terminate(nil); return
            }
            model.section = .calendar
            for size in sizes { for mode in CalendarMode.allCases {
                model.calendarMode = mode
                guard let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) else { continue }
                w.setContentSize(size); try? await Task.sleep(for: .seconds(1.2))
                guard let v = w.contentView?.superview ?? w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(mode.rawValue)-\(Int(size.width)).png"))
            } }
            NSApp.terminate(nil)
        }
    }

    static func seedGrades() {
        let now = Date().timeIntervalSince1970 * 1000, day = 86_400_000.0
        func course(_ letter: String, _ pct: Double, _ start: Double, _ drift: Double, changes: [(String, String, String, String, Double)]) -> CourseGrade {
            let series: [[Double]] = (0..<24).map { i in [now - Double(24 - i) * 2 * day, (start + (pct - start) * Double(i) / 23 + sin(Double(i) * 1.3) * drift * 100).rounded() / 100] }
            return CourseGrade(period: "Semester 1", letter: letter, pct: pct, at: now - 2 * 3_600_000, src: "schoology", series: series,
                               changes: changes.map { .init(t: $0.0, n: $0.1, from: $0.2, to: $0.3, at: now - $0.4 * day, p: "Semester 1") })
        }
        let snap = GradeSnapshot(v: 1, at: now, courses: [
            "7101": course("A-", 91.4, 87.5, 0.6, changes: [("graded", "Unit 4 test", "88", "92", 3), ("graded", "Lab: enzymes", "18", "20", 7)]),
            "7102": course("B+", 88.2, 90.5, 0.5, changes: [("graded", "Gatsby essay draft", "47", "42", 2)]),
            "7103": course("B", 84.9, 79, 0.8, changes: [("rescored", "Quiz 5", "14", "17", 1), ("graded", "Problem set 3", "20", "19", 6)]),
            "7104": course("A", 94.0, 92.8, 0.3, changes: []),
            "7105": course("A-", 90.1, 90.1, 0.2, changes: [("graded", "Vocabulario 5", "10", "10", 5)]),
        ])
        if let data = try? JSONEncoder().encode(snap) { GradeShare.stage(data, account: demoAccount, inbox: AppPaths.inbox); GradeShare.drain(inbox: AppPaths.inbox, linked: demoAccount) }
    }
}
#endif
