import Foundation

/// One of the app's icons. The phone has them as layered icons of the system's own kind; the Mac shows their pictures in the Dock.
public struct AppIcon: Identifiable, Hashable, Sendable {
    public var id: String, name: String, shelf: String
    /// What the icon is called inside the iPhone app; nil for the one the app comes with.
    public var alternate: String? { id == AppIcons.standard ? nil : "Icon-" + id }
}

/// The icons there are (`Artwork/icons.py` draws them and writes the list).
public enum AppIcons {
    public static let standard = "nexus"
    public static var shelves: [String] { var seen = Set<String>(); return all.map(\.shelf).filter { seen.insert($0).inserted } }
    public static func find(_ id: String?) -> AppIcon? { all.first { $0.id == id } }
    public static func named(_ alternate: String?) -> AppIcon { all.first { $0.alternate == alternate } ?? find(standard)! }
    public static func search(_ words: String, shelf: String? = nil) -> [AppIcon] { all.filter { (shelf == nil || $0.shelf == shelf) && ArtLibrary.matches($0.name + " " + $0.shelf, words) } }
    /// The icon that goes with a theme. A theme of the student's own has none, and gets the app's own icon.
    public static func matching(_ theme: ThemeSpec) -> AppIcon { find(themes[theme.id]) ?? find(standard)! }
}

/// The icon Nexus Desk wears: one of the list, or a picture of the student's own and the part of it that is shown.
public struct DeskIcon: Codable, Equatable, Sendable {
    /// `lib:moon`, or `asset:…` for a picture in My Library.
    public var ref: String
    var x: Double?, y: Double?, zoom: Double?
    public init(ref: String, focus: ArtFocus = ArtFocus()) { self.ref = ref; if focus != ArtFocus() { x = focus.x; y = focus.y; zoom = focus.zoom } }
    public var focus: ArtFocus { ArtFocus(x: x ?? 50, y: y ?? 50, zoom: zoom ?? 1) }
    public var icon: AppIcon? { ref.hasPrefix("lib:") ? AppIcons.find(String(ref.dropFirst(4))) : nil }
    public var asset: String? { ref.hasPrefix("asset:") ? String(ref.dropFirst(6)) : nil }
}
