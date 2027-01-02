import Foundation
import NexusCore

/// Studio for the programs around the engine: the same draft as on the Mac and the iPhone. Every screen is answered as it is being tried, and nothing is kept,
/// shared or sent before `studio.close` with `keep`.
extension Engine {
    /// The preferences the screens are drawn with: the student's own, or what is being tried.
    var worn: Preferences { guard let s = studio?.shown else { return data.preferences }; var p = s.home(data.preferences); p.look = s.look; return p }

    /// Changes the look: at once, or only in Studio while it is open.
    func dress(_ name: String? = nil, _ body: (inout AppData) -> Void) throws {
        guard studio != nil else { return try change(name) { body(&$0) } }
        let d = data; studio?.adjust { s in var x = d; x.preferences.look = s.look; body(&x); s.look = x.preferences.look ?? LookState() }; revision += 1
    }
    func replyStudio(_ what: String, _ q: Ask) throws -> Answer {
        switch what {
        case "studio.open": if studio == nil { studio = StudioRun(data.preferences) }
        case "studio.undo": studio?.undo()
        case "studio.redo": studio?.redo()
        case "studio.compare": studio?.comparing = q.flag("on") ?? false
        case "studio.close":
            guard let s = studio else { break }; studio = nil
            if q.flag("keep") == true, s.hasChanged { try change("Your look is saved.") { s.draft.keep(since: s.start, in: &$0) } }
        default: throw StoreError("Nexus does not know \(what).")
        }
        revision += 1; return studioView().map { ["studio": $0] } ?? [:]
    }
    func studioView() -> Answer? { studio.map { ["undo": !$0.past.isEmpty, "redo": !$0.future.isEmpty, "changed": $0.hasChanged, "comparing": $0.comparing] } }

    /// Which parts Today shows. Changed from Studio, or from anywhere else at once.
    static let parts: [DashboardSection] = [.classes, .courses, .comingUp, .progress]
    func partsView() -> [Answer] { let away = DashboardLayout.hidden(worn); return Self.parts.map { ["id": $0.rawValue, "name": $0.title, "on": !away.contains($0)] } }
    /// Changes how Today is arranged: at once, or only in Studio while it is open.
    private func arrange(_ set: @escaping (inout Preferences) -> Void) throws {
        guard studio != nil else { return try change { set(&$0.preferences) } }
        let d = data.preferences; studio?.adjust { s in var x = s.home(d); set(&x); s.setHome(x) }; revision += 1
    }
    func showPart(_ q: Ask) throws {
        guard let p = q.text("part").flatMap(DashboardSection.init(rawValue:)) else { throw StoreError("That part is not here.") }
        try arrange { x in var h = (x.dashboardHidden ?? []).filter { $0 != p.rawValue }; if q.flag("on") == false { h.append(p.rawValue) }; x.dashboardHidden = h.isEmpty ? nil : h }
    }
    /// The same parts in the student's order, and how progress is drawn.
    func blocksView() -> [Answer] { let away = DashboardLayout.hidden(worn); return HomeBlock.order(worn).map { b in answer(["id": b.rawValue, "name": b.title, "part": b.section?.rawValue, "on": b.section.map { !away.contains($0) } ?? true, "beside": b.isBeside]) } }
    func moveBlock(_ q: Ask) throws { guard let b = q.text("block").flatMap(HomeBlock.init(rawValue:)), let to = q.int("to") else { throw StoreError("That part is not here.") }; try arrange { HomeBlock.move(b, to: to, in: &$0) } }
    func drawProgress(_ q: Ask) throws { guard let k = q.text("kind").flatMap(ProgressLook.init(rawValue:)) else { throw StoreError("Progress is not drawn that way.") }; try arrange { $0.progressKind = k == .rings ? nil : k.rawValue } }
}
