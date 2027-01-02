import SwiftUI
import NexusCore
import NexusArt

/// Studio on the Mac: the run, and which subject is open.
struct Studio {
    enum Subject: String, CaseIterable, Identifiable {
        case themes = "Themes", home = "Today", covers = "Covers", colors = "Colors", background = "Background", type = "Text", motion = "Motion"
        var id: String { rawValue }
        var icon: String { switch self { case .themes: "paintbrush.pointed"; case .colors: "paintpalette"; case .covers: "photo"; case .background: "square.3.layers.3d.down.right"; case .type: "textformat"; case .motion: "sparkles"; case .home: "house" } }
    }
    var subject: Subject = .themes
    var run: StudioRun
    var draft: StudioDraft { run.draft }
    var shown: StudioDraft { run.shown }
}

extension AppModel {
    /// Home as it stands now, or as it is being tried.
    var homePreferences: Preferences {
        studio?.shown.home(data.preferences) ?? data.preferences
    }
    /// A change to Home from Home itself: kept at once, or part of what is being tried.
    func home(announce: String? = nil, _ change: @escaping (inout Preferences) -> Void) {
        if studio != nil { var p = homePreferences; change(&p); adjust { $0.setHome(p) } }
        else { perform("Change Home", announce: announce) { change(&$0.preferences) } }
    }
    var wornLook: LookState? { studio?.shown.look ?? data.preferences.look }
    /// The course with the picture that is being tried on it.
    func dressed(_ c: Course) -> Course { studio?.shown.dressed(c) ?? c }

    func openStudio(_ s: Studio.Subject = .themes) {
        guard studio == nil else { studio?.subject = s; return }
        tryingTheme = nil
        if section == .settings { section = .dashboard }
        studio = Studio(subject: s, run: StudioRun(data.preferences))
    }
    func adjust(_ change: (inout StudioDraft) -> Void) { studio?.run.adjust(change) }
    func closeStudio(keep: Bool) {
        guard let s = studio else { return }; studio = nil; guard keep, s.run.hasChanged else { return }
        perform("Customize", announce: "Your look is saved.") { s.run.draft.keep(since: s.run.start, in: &$0) }
    }
}
