#if DEBUG
import AppKit
import SwiftUI
import EventKit
import NexusCore

/// Debug and test data only: `NEXUSDESK_CALCHECK=<file>` has the app work its own calendar with a pointer, keys, a trackpad swipe, drops and
/// right-clicks, sent to its own window, and writes what happened. No permission to control the Mac is needed and the real pointer is not touched.
/// scripts/calendar-check.sh runs it.
@MainActor enum CalendarCheck {
    private static var lines: [String] = []
    private static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") { NSLog("%@", name); lines.append((ok ? "PASS  " : "FAIL  ") + name + (ok ? "" : "  [\(detail())]")) }
    private static func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    static func runIfRequested(_ model: AppModel) {
        if model.isTestData, let out = ProcessInfo.processInfo.environment["NEXUSDESK_APPLECHECK"] {
            Task { @MainActor in
                await apple(model); lines.append("DONE")
                try? lines.joined(separator: "\n").appending("\n").write(toFile: out, atomically: true, encoding: .utf8); NSApp.terminate(nil)
            }
            return
        }
        guard model.isTestData, let out = ProcessInfo.processInfo.environment["NEXUSDESK_CALCHECK"] else { return }
        Task { @MainActor in
            await run(model)
            lines.append("DONE")
            NSLog("check finished")
            try? lines.joined(separator: "\n").appending("\n").write(toFile: out, atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }

    /// The app is not brought to the front, so nobody's typing is interrupted; it only believes that it is. macOS otherwise drops the first click.
    private static func believeInFront(_ w: NSWindow) {
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }, first: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        for c in [type(of: w) as AnyClass, NSWindow.self] { for n in ["isKeyWindow", "isMainWindow"] { class_replaceMethod(c, NSSelectorFromString(n), imp_implementationWithBlock(yes), "B@:") } }
        class_replaceMethod(type(of: NSApp!) as AnyClass, NSSelectorFromString("isActive"), imp_implementationWithBlock(yes), "B@:")
        for c in Set((w.contentView?.superview).map(views)?.map { ObjectIdentifier(type(of: $0)) } ?? []) { class_replaceMethod(unsafeBitCast(c, to: AnyClass.self), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(first), "B@:@") }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp); NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: w)
    }

    // MARK: Hands

    private static func mouse(_ t: NSEvent.EventType, _ p: NSPoint, _ w: NSWindow) {
        guard let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: t == .leftMouseUp ? 0 : 1) else { return }
        NSApp.postEvent(e, atStart: false)
    }
    private static func drag(_ a: NSPoint, _ b: NSPoint, _ w: NSWindow, before up: (() async -> Void)? = nil) async {
        mouse(.mouseMoved, a, w); mouse(.leftMouseDown, a, w); await wait(0.12)
        for i in 1...8 { let f = CGFloat(i) / 8; mouse(.leftMouseDragged, NSPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f), w); await wait(0.04) }
        await up?()
        mouse(.leftMouseUp, b, w); await wait(0.35)
    }
    private static func key(_ characters: String, _ code: UInt16, _ w: NSWindow) async {
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) { NSApp.sendEvent(e) }
        }
        await wait(0.3)
    }
    private static func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }

    /// The hours, found by their height, so a change to the header does not matter here.
    @MainActor private struct Hours {
        var view: NSView, days: [LocalDate]
        /// The days' columns, as the strip above them says: the scroll view also lies under the sidebar.
        var columns: [NSRect]
        func point(_ day: LocalDate, _ minute: Int, across: CGFloat = 0.6) -> NSPoint {
            let c = columns[days.firstIndex(of: day) ?? 0], y = CGFloat(minute) / 60 * 48
            return NSPoint(x: c.minX + across * c.width, y: view.convert(NSPoint(x: 0, y: view.isFlipped ? y : view.bounds.height - y), to: nil).y)
        }
        func show(_ minute: Int) { view.scrollToVisible(NSRect(x: 0, y: CGFloat(minute) / 60 * 48 - 200, width: 10, height: 460)) }
    }
    private static func hours(_ model: AppModel, _ w: NSWindow) -> Hours? {
        guard let v = w.contentView.map(views)?.compactMap({ ($0 as? NSScrollView)?.documentView }).first(where: { abs($0.bounds.height - 1152) < 4 }) else { return nil }
        let days = model.calendarMode == .day ? [model.calendarDay] : CalendarDays.week(model.calendarDay, weekStart: Calendar.current.firstWeekday == 2 ? 2 : 1, count: 7), columns = places(w.contentView!)
        return columns.count == days.count ? Hours(view: v, days: days, columns: columns) : nil
    }

    /// What AppKit hands a view when something is dropped on it.
    private final class Drop: NSObject, NSDraggingInfo {
        let board: NSPasteboard, at: NSPoint, window: NSWindow
        init(_ text: String, _ at: NSPoint, _ w: NSWindow) { board = NSPasteboard(name: .init("nexus-check-\(UUID())")); self.at = at; window = w; super.init(); board.clearContents(); board.setString(text, forType: .string) }
        var draggingDestinationWindow: NSWindow? { window }
        var draggingSourceOperationMask: NSDragOperation { [.copy, .move, .generic] }
        var draggingLocation: NSPoint { at }
        var draggedImageLocation: NSPoint { at }
        var draggedImage: NSImage? { nil }
        var draggingPasteboard: NSPasteboard { board }
        var draggingSource: Any? { nil }
        var draggingSequenceNumber: Int { 1 }
        func slideDraggedImage(to screenPoint: NSPoint) {}
        var draggingFormation: NSDraggingFormation = .default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
            var stop: ObjCBool = false
            for (i, o) in (board.readObjects(forClasses: classes, options: searchOptions) ?? []).enumerated() { if let w = o as? NSPasteboardWriting { block(NSDraggingItem(pasteboardWriter: w), i, &stop) } }
        }
        var springLoadingHighlight: NSSpringLoadingHighlight { .none }
        func resetSpringLoading() {}
    }
    /// Where things can be dropped, in reading order. The sidebar's courses take work too and are not meant.
    private static func places(_ root: NSView) -> [NSRect] {
        var out: [NSRect] = []
        for v in views(root) where !v.registeredDraggedTypes.isEmpty { let r = v.convert(v.bounds, to: nil); if r.minX > 150 { out.append(r) } }
        return out.sorted { (a: NSRect, b: NSRect) -> Bool in if abs(a.midY - b.midY) > 4 { return a.midY > b.midY }; return a.minX < b.minX }
    }
    private static func drop(_ id: String, _ at: NSPoint, _ w: NSWindow) async -> Bool {
        let info = Drop(id, at, w)
        for v in w.contentView.map(views) ?? [] where !v.registeredDraggedTypes.isEmpty && v.bounds.contains(v.convert(at, from: nil)) {
            guard !v.draggingEntered(info).isEmpty, !v.draggingUpdated(info).isEmpty, v.prepareForDragOperation(info) else { continue }
            let ok = v.performDragOperation(info); v.concludeDragOperation(info); await wait(0.6)
            if ok { return true }
        }
        return false
    }
    private static func menu(_ at: NSPoint, _ w: NSWindow) -> [String] {
        guard let e = NSEvent.mouseEvent(with: .rightMouseDown, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1), let root = w.contentView else { return [] }
        var v = root.hitTest(root.superview?.convert(at, from: nil) ?? at)
        while let x = v { if let m = x.menu(for: e) { m.update(); m.delegate?.menuNeedsUpdate?(m); return m.items.map(\.title) }; v = x.superview }
        return []
    }

    // MARK: What is checked

    private static func run(_ model: AppModel) async {
        await wait(1.5); model.section = .calendar
        guard let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) else { return check("a window", false) }
        w.setContentSize(NSSize(width: 1500, height: 940))
        func event(_ t: String) -> EventItem? { model.data.events.first { $0.title == t && $0.deletedAt == nil } }
        func wall(_ t: String) -> EventWall? { event(t)?.wall }
        func item(_ t: String, _ d: LocalDate) -> AgendaItem? { model.visibleAgenda(from: d, through: d).first { $0.title == t } }
        func week(_ d: LocalDate) async -> Hours? { model.calendarMode = .week; model.calendarDay = d; await wait(0.9); believeInFront(w); return hours(model, w) }
        /// A day beside this one in the same week.
        func beside(_ d: LocalDate, _ h: Hours) -> LocalDate { h.days.contains(d.adding(days: 1)) ? d.adding(days: 1) : d.adding(days: -1) }

        guard let dentist = wall("Dentist"), let h = await week(dentist.start.day) else { return check("the week is drawn", false, "hours \((w.contentView.map(views) ?? []).compactMap { ($0 as? NSScrollView)?.documentView.map { Int($0.bounds.height) } }), columns \(places(w.contentView!).count)") }
        h.show(dentist.start.minute); await wait(0.3)
        let to = beside(dentist.start.day, h)
        await drag(h.point(dentist.start.day, dentist.start.minute + 20), h.point(to, dentist.start.minute + 80), w)
        check("week: a pointer drag moves an event to another day and an hour later", wall("Dentist")?.start == WallTime(to, minute: dentist.start.minute + 60) && wall("Dentist")?.end == WallTime(to, minute: dentist.end.minute + 60), "\(String(describing: wall("Dentist")))")
        w.undoManager?.undo(); await wait(0.4)
        check("undo puts it back", wall("Dentist") == dentist, "\(String(describing: wall("Dentist")))")

        await drag(h.point(dentist.start.day, dentist.start.minute + 20), h.point(to, dentist.start.minute + 80), w) { await key("\u{1b}", 53, w) }
        check("Escape during a drag leaves it where it was", wall("Dentist") == dentist, "\(String(describing: wall("Dentist")))")

        let edge = h.point(dentist.start.day, dentist.end.minute); await drag(NSPoint(x: edge.x, y: edge.y + 4), h.point(dentist.start.day, dentist.end.minute + 30), w)
        check("its lower edge makes it longer", wall("Dentist")?.start == dentist.start && wall("Dentist")?.end.minute == dentist.end.minute + 30, "\(String(describing: wall("Dentist")))")
        w.undoManager?.undo(); await wait(0.4)

        // A repeat asks which.
        if let series = event("Orchestra rehearsal"), let sw = series.wall, let on = (0..<14).map({ model.calendarToday.adding(days: $0) }).first(where: { d in item("Orchestra rehearsal", d) != nil && !model.visibleAgenda(from: d, through: d).contains { $0.title != "Orchestra rehearsal" && !$0.allDay && !$0.isDeadline && WallTime($0.start, zone: model.calendarZone).minute < sw.end.minute && WallTime($0.end, zone: model.calendarZone).minute > sw.start.minute } }), let h = await week(on) {
            h.show(sw.start.minute); await wait(0.3)
            let to = beside(on, h)
            await drag(h.point(on, sw.start.minute + 20), h.point(to, sw.start.minute + 20), w)
            check("dragging a repeat asks which repeats", model.repeatChange != nil, "on \(on) to \(to) days \(h.days) at \(h.point(on, sw.start.minute + 20)) wall \(sw) visible \(h.view.visibleRect) editor \(model.editor != nil)")
            model.repeatChange?.apply(.this); model.repeatChange = nil; await wait(0.6)
            let copies = model.data.events.filter { $0.title == "Orchestra rehearsal" && $0.deletedAt == nil }
            check("this event only: one moves, the series stays", copies.count == 2 && copies.contains { $0.recurrence == nil && $0.wall?.start == WallTime(to, minute: sw.start.minute) } && item("Orchestra rehearsal", on) == nil && item("Orchestra rehearsal", on.adding(days: 7)) != nil, "\(copies.count)")
            w.undoManager?.undo(); await wait(0.6)
            check("and undo joins it again", model.data.events.filter { $0.title == "Orchestra rehearsal" && $0.deletedAt == nil }.count == 1 && item("Orchestra rehearsal", on) != nil)
        } else { check("a repeat to drag", false) }

        if let night = wall("Movie night"), let h = await week(night.start.day) {
            h.show(night.start.minute); await wait(0.3)
            let to = night.start.day.adding(days: -1)
            if h.days.contains(to) {
                await drag(h.point(night.start.day, night.start.minute + 20), h.point(to, night.start.minute + 20), w)
                check("an event over midnight moves whole", wall("Movie night")?.start == night.start.adding(minutes: -1440) && wall("Movie night")?.end == night.end.adding(minutes: -1440), "\(String(describing: wall("Movie night")))")
                w.undoManager?.undo(); await wait(0.4)
            }
        }
        await swipe(model, w)
        await month(model, w, item: item, wall: wall)
        await keys(model, w)
        await menus(model, w, dentist: dentist)
    }

    /// A trackpad's scroll, belonging to this window.
    private final class Scroll: NSEvent {
        var w: NSWindow?, dx: CGFloat = 0, dy: CGFloat = 0, p: NSEvent.Phase = [], at = NSPoint.zero
        override var type: NSEvent.EventType { .scrollWheel }
        override var window: NSWindow? { w }
        override var windowNumber: Int { MainActor.assumeIsolated { w?.windowNumber ?? 0 } }
        override var locationInWindow: NSPoint { at }
        override var phase: NSEvent.Phase { p }
        override var momentumPhase: NSEvent.Phase { [] }
        override var scrollingDeltaX: CGFloat { dx }
        override var scrollingDeltaY: CGFloat { dy }
        override var hasPreciseScrollingDeltas: Bool { true }
        override var modifierFlags: NSEvent.ModifierFlags { [] }
        override var timestamp: TimeInterval { ProcessInfo.processInfo.systemUptime }
    }
    private static func swipe(_ model: AppModel, _ w: NSWindow) async {
        model.calendarMode = .week; await wait(0.4)
        let was = model.calendarDay
        func scroll(_ dx: CGFloat, _ dy: CGFloat, _ phase: NSEvent.Phase) { let e = Scroll(); e.w = w; e.dx = dx; e.dy = dy; e.p = phase; e.at = NSPoint(x: w.frame.width / 2, y: w.frame.height / 2); NSApp.sendEvent(e) }
        func gesture(_ dx: CGFloat, _ dy: CGFloat) async { scroll(dx, dy, .began); for _ in 0..<12 { scroll(dx, dy, .changed); await wait(0.01) }; scroll(dx / 24, 0, .ended); await wait(0.6) }
        await gesture(-24, 0)
        check("a sideways trackpad swipe goes one week, once", model.calendarDay == was.adding(days: 7), "\(was) -> \(model.calendarDay)")
        await gesture(24, 0)
        check("and back", model.calendarDay == was, "\(model.calendarDay)")
    }

    private static func month(_ model: AppModel, _ w: NSWindow, item: (String, LocalDate) -> AgendaItem?, wall: (String) -> EventWall?) async {
        guard let dentist = wall("Dentist"), let trip = wall("Family trip") else { return }
        model.calendarMode = .month; model.calendarDay = dentist.start.day; await wait(1); believeInFront(w)
        guard let root = w.contentView else { return }
        let days = CalendarDays.month(model.calendarDay, weekStart: Calendar.current.firstWeekday == 2 ? 2 : 1)
        let cells = places(root)
        guard cells.count == days.count, let d = days.first(where: { $0.month == dentist.start.day.month && $0.day == 2 }), let it = item("Dentist", dentist.start.day) else { return check("month: a cell for every day", false, "\(cells.count) of \(days.count)") }
        /// The foot of a cell, below anything in it.
        func foot(_ d: LocalDate) -> NSPoint { let c = cells[days.firstIndex(of: d)!]; return NSPoint(x: c.midX, y: c.minY + 16) }
        var clicked = 0
        for n in [3, 8, 11] { let day = LocalDate(year: d.year, month: d.month, day: n), p = foot(day); mouse(.leftMouseDown, p, w); await wait(0.05); mouse(.leftMouseUp, p, w); await wait(0.5); if model.calendarDay == day { clicked += 1 } }
        check("month: a click chooses its day", clicked == 3, "\(clicked)")
        model.calendarDay = dentist.start.day; await wait(0.4)
        let to = d, p = foot(d)
        let ok = await drop(it.id, p, w)
        check("month: dropping an event on a day moves it there at the same time", ok && wall("Dentist")?.start == WallTime(to, minute: dentist.start.minute), "\(ok) \(to) \(String(describing: wall("Dentist")))")
        w.undoManager?.undo(); await wait(0.5)
        if let it = item("Family trip", trip.start.day) {
            let ok = await drop(it.id, p, w)
            let now = wall("Family trip") ?? trip, long: Int = now.start.day.days(until: now.end.day), was: Int = trip.start.day.days(until: trip.end.day)
            check("month: an all-day event of several days keeps its length", ok && now.start.day == to && long == was, "from \(trip.start.day) item \(it.start) days \(model.days(of: it)) to \(to) shown \(model.calendarDay) cells \(places(root).prefix(9).map { Int($0.midY) }) p \(p) " + "\(ok) \(String(describing: wall("Family trip")))")
            w.undoManager?.undo(); await wait(0.5)
        }
        // The strip above the hours takes drops too.
        model.calendarMode = .week; model.calendarDay = trip.start.day; await wait(0.9)
        let strip = places(root)
        if let h = hours(model, w), strip.count == 7, let it = item("Family trip", trip.start.day) {
            let i = h.days.firstIndex { $0 != trip.start.day }!, to = h.days[i]
            check("the strip is as tall on every day", Set(strip.map { (r: NSRect) -> Int in Int(r.height) }).count == 1, "\(strip.map(\.height))")
            let ok = await drop(it.id, NSPoint(x: strip[i].midX, y: strip[i].minY + 8), w)
            check("week: the bottom of the strip above the hours takes an all-day event", ok && wall("Family trip")?.start.day == to, "\(ok) \(to) \(String(describing: wall("Family trip")))")
            w.undoManager?.undo(); await wait(0.5)
        }
        check("a deadline cannot be moved", !model.visibleAgenda(from: model.calendarToday, through: model.calendarToday.adding(days: 6)).contains { if case .assignment = $0.kind { return model.isMovable($0) }; return false })
    }

    private static func keys(_ model: AppModel, _ w: NSWindow) async {
        model.section = .tasks; await wait(0.4); model.section = .calendar; model.calendarMode = .month; model.calendarDay = model.calendarToday; await wait(0.8)
        let today = model.calendarToday
        await key("w", 13, w); check("W shows the week", model.calendarMode == .week, "\(model.calendarMode)")
        await key("m", 46, w); check("M shows the month", model.calendarMode == .month, "\(model.calendarMode)")
        await key("\u{F703}", 124, w); check("an arrow goes a day on", model.calendarDay == today.adding(days: 1), "\(model.calendarDay)")
        await key("\u{F701}", 125, w); check("down goes a week on in the month", model.calendarDay == today.adding(days: 8), "\(model.calendarDay)")
        await key("t", 17, w); check("T comes back to today", model.calendarDay == today, "\(model.calendarDay)")
        await key("a", 0, w); check("A shows the list", model.calendarMode == .agenda, "\(model.calendarMode)")
        await key("d", 2, w); check("D shows the day", model.calendarMode == .day, "\(model.calendarMode)")
        await key("n", 45, w); check("N begins an event", model.editor != nil); model.editor = nil; await wait(0.6)
    }

    private static func menus(_ model: AppModel, _ w: NSWindow, dentist: EventWall) async {
        model.calendarMode = .week; model.calendarDay = dentist.start.day; await wait(0.9)
        guard let h = hours(model, w) else { return }
        h.show(dentist.start.minute); await wait(0.3)
        let on = menu(h.point(dentist.start.day, dentist.start.minute + 20), w), empty = menu(h.point(dentist.start.day, dentist.start.minute + 100), w)
        check("a right-click on an event offers Open, Move, Length and Delete", ["Open", "Move", "Length", "Delete…"].allSatisfy(on.contains), "\(on)")
        check("a right-click on empty time offers New Event", empty.contains("New Event"), "\(empty)")
    }

    // MARK: Apple Calendar

    /// Saves for real, through the same calls as the event sheet, into a calendar made for this and removed at the end. It is kept on this Mac when
    /// there is a place for that; otherwise in iCloud, and only when the person said so. The events in other calendars are not read.
    private static func apple(_ model: AppModel) async {
        for w in NSApp.windows { w.orderFrontRegardless() }
        NSApp.activate(ignoringOtherApps: true)
        await model.enableCalendars()
        guard model.calendar.calendarAccess else { return check("macOS allows Calendar", false, "status \(EKEventStore.authorizationStatus(for: .event).rawValue)") }
        check("macOS allows Calendar", true)
        let ek = model.calendar.store, name = "Nexus test, safe to delete"
        let online = ProcessInfo.processInfo.environment["NEXUSDESK_APPLECHECK_ICLOUD"] == "1"
        guard let place = ek.sources.first(where: { $0.sourceType == .local }) ?? (online ? ek.sources.first { $0.sourceType == .calDAV && $0.title == "iCloud" } : nil) else { return check("a place for calendars kept only on this Mac", false, "only \(ek.sources.map { "\($0.sourceType.rawValue)" })") }
        for left in ek.calendars(for: .event) where left.title == name && left.source == place { try? ek.removeCalendar(left, commit: true) }   // a run that was cut off
        let made = EKCalendar(for: .event, eventStore: ek); made.title = name; made.source = place; made.cgColor = NSColor.systemTeal.cgColor
        do { try ek.saveCalendar(made, commit: true) } catch { return check("a test calendar can be made", false, "\(error)") }
        defer { do { try ek.removeCalendar(made, commit: true); check("the test calendar is removed", ek.calendar(withIdentifier: made.calendarIdentifier) == nil) } catch { check("the test calendar is removed", false, "\(error)") } }
        let id = made.calendarIdentifier, cal = Calendar.current, day = cal.startOfDay(for: Date()), from = cal.date(byAdding: .day, value: -2, to: day)!, to = cal.date(byAdding: .day, value: 40, to: day)!
        func at(_ d: Int, _ h: Int) -> Date { cal.date(bySettingHour: h, minute: 30, second: 0, of: cal.date(byAdding: .day, value: d, to: day)!)! }
        /// Read back through a second store, so it is what Calendar kept and not what this one remembers.
        func kept(_ t: String) -> [ExternalEvent] { CalendarService().events(from: from, to: to, calendarIDs: [id]).filter { $0.title == t }.sorted { $0.start < $1.start } }
        /// While iCloud takes in a new calendar, a store just opened does not know it for a moment. The app's own store does throughout.
        func settle() async { for _ in 0..<40 { if CalendarService().calendars().contains(where: { $0.id == id }) { return }; await wait(0.25) }; check("the calendar is still there after ten seconds", false) }
        func attempt(_ what: String, _ body: () throws -> Void) { do { try body() } catch { check(what, false, "\(error.localizedDescription)") } }
        check("Desk lists it, and may write in it", model.calendar.calendars().contains { $0.id == id && $0.writable })
        model.edit { $0.preferences.selectedCalendarIDs = [id] }

        attempt("save") { try model.calendar.save(EventDraft(title: "Lab", start: at(1, 9), end: at(1, 10), location: "Room 4", notes: "Bring goggles"), replacing: nil, calendarID: id) }
        let lab = kept("Lab").first
        check("a new event is kept with its time, place and notes", kept("Lab").count == 1 && lab?.start == at(1, 9) && lab?.end == at(1, 10) && lab?.location == "Room 4" && lab?.notes == "Bring goggles", "\(kept("Lab"))")
        if let lab { attempt("change") { try model.calendar.save(EventDraft(title: "Lab", start: at(2, 13), end: at(2, 15), location: "", notes: "Bring goggles"), replacing: lab, calendarID: id) } }
        check("changing it moves it and makes no second one", kept("Lab").map(\.start) == [at(2, 13)] && kept("Lab").first?.end == at(2, 15) && kept("Lab").first?.location == "", "\(kept("Lab"))")
        await wait(1)
        check("Desk's calendar shows it there", model.visibleAgenda(from: LocalDate(at(2, 13), zone: model.schoolZone), through: LocalDate(at(2, 13), zone: model.schoolZone)).contains { $0.title == "Lab" })

        attempt("all day") { try model.calendar.save(EventDraft(title: "Trip", start: cal.date(byAdding: .day, value: 3, to: day)!, end: cal.date(byAdding: .day, value: 5, to: day)!, allDay: true), replacing: nil, calendarID: id) }
        func days(_ e: ExternalEvent?) -> [Int] { e.map { [$0.start, $0.end].map { cal.dateComponents([.day], from: day, to: cal.startOfDay(for: $0)).day ?? -1 } } ?? [] }
        check("an all-day event keeps its first and last day", days(kept("Trip").first) == [3, 5] && kept("Trip").first?.allDay == true, "\(days(kept("Trip").first))")
        if let trip = kept("Trip").first { attempt("all day again") { try model.calendar.save(EventDraft(title: "Trip", start: trip.start, end: trip.end, allDay: true), replacing: trip, calendarID: id) } }
        check("saved again unchanged, it is no longer than before", days(kept("Trip").first) == [3, 5], "\(days(kept("Trip").first))")

        let club = EKEvent(eventStore: ek); club.calendar = made; club.title = "Club"; club.startDate = at(0, 16); club.endDate = at(0, 17)
        club.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 5)))
        attempt("a repeating event") { try ek.save(club, span: .futureEvents) }
        check("a repeating event has its five dates", kept("Club").count == 5, "\(kept("Club").count)")
        if kept("Club").count == 5 {
            attempt("one date") { try model.calendar.save(EventDraft(title: "Club", start: at(7, 18), end: at(7, 19)), replacing: kept("Club")[1], calendarID: id) }
            await settle()
            check("changing one date leaves the other four", kept("Club").map(\.start) == [at(0, 16), at(7, 18), at(14, 16), at(21, 16), at(28, 16)], "\(kept("Club").map(\.start))")
            if let third = kept("Club").first(where: { $0.start == at(14, 16) }) { attempt("following") { try model.calendar.save(EventDraft(title: "Club", start: at(14, 15), end: at(14, 16)), replacing: third, calendarID: id, future: true) } }
            await settle()
            check("changing a date and those after it leaves the earlier ones", kept("Club").map(\.start) == [at(0, 16), at(7, 18), at(14, 15), at(21, 15), at(28, 15)], "\(kept("Club").map(\.start))")
            if let last = kept("Club").last { attempt("delete one") { try model.calendar.delete(last) } }
            await settle()
            check("deleting one date takes only that one", kept("Club").map(\.start) == [at(0, 16), at(7, 18), at(14, 15), at(21, 15)], "\(kept("Club").map(\.start))")
        }
        if let e = kept("Lab").first { attempt("delete") { try model.calendar.delete(e) } }
        await settle()
        check("a deleted event is gone", kept("Lab").isEmpty)
    }
}
#endif
