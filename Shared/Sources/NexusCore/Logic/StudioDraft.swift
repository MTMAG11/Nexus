import Foundation

/// What is being tried in Studio. The whole app wears it meanwhile, and nothing of it is kept, shared or sent before Done.
public struct StudioDraft: Equatable, Sendable {
    public struct Cover: Equatable, Sendable {
        public var ref: String, focus: ArtFocus
        public init(ref: String, focus: ArtFocus = ArtFocus()) { self.ref = ref; self.focus = focus }
    }
    public var look: LookState
    /// An empty `ref` gives the course its theme's picture back.
    public var covers: [UUID: Cover] = [:]
    public var order: [String]?, hidden: [String]?
    public var oneColumn: Bool?
    public var blocks: [String]?, progress: String?
    public init(_ p: Preferences) { look = p.look ?? LookState(); order = p.dashboardOrder; hidden = p.dashboardHidden; oneColumn = p.dashboardOneColumn; blocks = p.homeBlocks; progress = p.progressKind }

    /// Home as it is being tried.
    public func home(_ p: Preferences) -> Preferences { var p = p; p.dashboardOrder = order; p.dashboardHidden = hidden; p.dashboardOneColumn = oneColumn; p.homeBlocks = blocks; p.progressKind = progress; return p }
    public mutating func setHome(_ p: Preferences) { order = p.dashboardOrder; hidden = p.dashboardHidden; oneColumn = p.dashboardOneColumn; blocks = p.homeBlocks; progress = p.progressKind }
    /// The course with the picture that is being tried on it.
    public func dressed(_ c: Course) -> Course {
        guard let x = covers[c.id] else { return c }
        var c = c; c.cover = x.ref.isEmpty ? nil : x.ref; c.coverArt = nil; c.coverStyle = x.ref.isEmpty ? nil : x.focus.style(); return c
    }
    /// Done: only what differs from how Studio was opened is written, so what arrived from another device meanwhile stays.
    public func keep(since start: StudioDraft, in d: inout AppData) {
        if look != start.look { var l = look; l.starred = d.preferences.look?.starred; d.preferences.look = l }
        if order != start.order { d.preferences.dashboardOrder = order }
        if hidden != start.hidden { d.preferences.dashboardHidden = hidden }
        if oneColumn != start.oneColumn { d.preferences.dashboardOneColumn = oneColumn }
        if blocks != start.blocks { d.preferences.homeBlocks = blocks }
        if progress != start.progress { d.preferences.progressKind = progress }
        for (id, c) in covers {
            if !c.ref.isEmpty { d.place(c.ref, on: [id], focus: c.focus) }
            else if let i = d.courses.firstIndex(where: { $0.id == id }) { d.courses[i].cover = nil; d.courses[i].coverArt = nil; d.courses[i].coverStyle = nil }
        }
    }
}

/// A draft, how it began, and the steps between.
public struct StudioRun: Sendable {
    public private(set) var draft: StudioDraft, start: StudioDraft
    public private(set) var past: [StudioDraft] = [], future: [StudioDraft] = []
    private var changed = Date.distantPast
    /// While the button is held the page shows what it was.
    public var comparing = false
    public var shown: StudioDraft { comparing ? start : draft }
    public var hasChanged: Bool { draft != start }
    public init(_ p: Preferences) { draft = StudioDraft(p); start = draft }
    /// Changes that follow each other at once, as from a slider being dragged, are one step.
    public mutating func adjust(at now: Date = Date(), _ change: (inout StudioDraft) -> Void) {
        var d = draft; change(&d); guard d != draft else { return }
        if past.isEmpty || now.timeIntervalSince(changed) > 0.5 { past.append(draft); if past.count > 80 { past.removeFirst() } }
        changed = now; draft = d; future = []
    }
    public mutating func undo() { guard let b = past.popLast() else { return }; future.append(draft); draft = b; changed = .distantPast }
    public mutating func redo() { guard let b = future.popLast() else { return }; past.append(draft); draft = b; changed = .distantPast }
}
