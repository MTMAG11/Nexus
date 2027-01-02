import SwiftUI
import AppKit
import NexusCore
import NexusArt

// Course pictures: stills and animated GIFs kept in the asset store, shown filling their frame. A course with no picture Desk
// can show (none chosen, one from the extension's built-in library, or one linked from the internet) gets the scene the
// extension and the phone give it, or its colour drawn. Desk never fetches a picture from the internet.

/// Pictures decoded once. Cleared when new ones arrive.
@MainActor
enum CoverCache {
    private static let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 60; return c }()
    /// A small pixel scene packaged with the app, the same file the extension has.
    static func scene(_ name: String) -> NSImage? {
        if let hit = cache.object(forKey: ("px-" + name) as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "pixel"), let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: ("px-" + name) as NSString); return image
    }
    static func image(_ id: String) -> NSImage? {
        if let hit = cache.object(forKey: id as NSString) { return hit }
        guard let url = AssetStore.read(id), let comma = url.firstIndex(of: ","),
              let data = Data(base64Encoded: String(url[url.index(after: comma)...])), let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: id as NSString)
        return image
    }
}

extension Course {
    /// The asset a cover points at, when it is one Desk holds.
    var coverAssetID: String? { coverAssetIDs.first }
    /// Pictures this cover can be drawn from, best first: a picture chosen here, then the checked copy the extension shared for a
    /// library or web cover. The view uses the first Desk actually holds, so a reference to a picture that never arrived falls
    /// back to the next, and finally to the drawn colour.
    var coverAssetIDs: [String] {
        [cover, coverArt].compactMap { $0 }.filter { $0.hasPrefix("asset:") }.map { String($0.dropFirst(6)) }.filter(AssetStore.isID)
    }
}

/// A picture filling its frame without distortion, animated when it is a GIF (and the Mac is not set to reduce motion).
struct FilledImage: NSViewRepresentable {
    var image: NSImage
    var animate: Bool
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.imageScaling = .scaleAxesIndependently
        v.imageAlignment = .alignCenter
        return v
    }
    /// The size it is given, also when that is smaller than the picture: an image view asks for its picture's size and was cut to a corner of it.
    func sizeThatFits(_ p: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? { p.width.flatMap { w in p.height.map { CGSize(width: w, height: $0) } } }
    func updateNSView(_ v: NSImageView, context: Context) {
        v.image = image
        v.animates = animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

struct CoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    /// Courses without a picture of their own: the scene the extension and the phone show too, or the course's color drawn.
    @AppStorage("coverStyle") private var style = "scenes"
    @AppStorage("coverMotion") private var motion = "always"
    private let given: Course
    /// Whether a still frame is enough (small tiles), and whether the pointer is over it.
    private let still: Bool, pointed: Bool
    init(course: Course, still: Bool = false, pointed: Bool = false) { given = course; self.still = still; self.pointed = pointed }

    var body: some View {
        let _ = model.assetsRevision, course = model.dressed(given), plays = !still && AppActivity.shared.active && (motion == "always" || motion == "hover" && pointed)
        GeometryReader { geo in
            let own = model.data.hasOwnCover(course), focus = ArtFocus(course.coverStyle)
            let scene = own || style != "scenes" ? nil : model.data.scene(for: course, in: desk.spec)
            let cover = scene ?? (own || style == "scenes" ? course.cover ?? "" : "")
            if let art = ArtLibrary.find(cover) {
                ArtPicture(art, plays: plays, focus: focus)
            } else if let image = (cover.hasPrefix("lib:px-") ? CoverCache.scene(String(cover.dropFirst(7))) : nil) ?? course.coverAssetIDs.lazy.compactMap({ CoverCache.image($0) }).first {
                let r = focus.frame(picture: image.size, in: geo.size)
                FilledImage(image: image, animate: plays)
                    .frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
            } else {
                DrawnCover(course: course)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A cover drawn from the course's colour and symbol: quiet, and the same every time.
struct DrawnCover: View {
    var course: Course
    var body: some View {
        let c = Color(hex: course.colorHex)
        ZStack {
            LinearGradient(colors: [c.opacity(0.95), c.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { ctx, size in
                // soft overlapping discs, seeded by the course so each looks its own
                var seed = course.name.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
                func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
                for _ in 0..<5 {
                    let r = size.height * (0.35 + next() * 0.7)
                    let rect = CGRect(x: next() * size.width - r / 2, y: next() * size.height - r / 2, width: r, height: r)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.07 + next() * 0.07)))
                }
            }
            if let icon = course.icon, !icon.isEmpty {
                Text(icon).deskFont(size: 44).opacity(0.35)
            }
        }
    }
}
