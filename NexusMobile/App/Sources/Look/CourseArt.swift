import SwiftUI
import ImageIO
import NexusCore
import NexusArt

/// The artwork packaged with the extension: the same original pixel scenes, by the same names.
enum Scenes {
    static let groups = CourseScenes.groups
    static func key(_ c: Course) -> String { CourseScenes.key(c) }
}

/// Decoded frames, kept while there is memory for them.
@MainActor enum ArtCache {
    final class Art { let frames: [CGImage], seconds: Double; init(_ f: [CGImage], _ s: Double) { frames = f; seconds = s } }
    private static let cache: NSCache<NSString, Art> = { let c = NSCache<NSString, Art>(); c.totalCostLimit = 48_000_000; return c }()

    static func scene(_ name: String, moving: Bool) -> Art? {
        load("px-\(name)-\(moving)", moving: moving) { Bundle.main.url(forResource: name, withExtension: "gif").flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) } }
    }
    static func asset(_ id: String, moving: Bool) -> Art? {
        load("\(id)-\(moving)", moving: moving) {
            guard let url = AssetStore.read(id), let comma = url.firstIndex(of: ","), let d = Data(base64Encoded: String(url[url.index(after: comma)...])) else { return nil }
            return CGImageSourceCreateWithData(d as CFData, nil)
        }
    }
    private static func load(_ key: String, moving: Bool, _ open: () -> CGImageSource?) -> Art? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let s = open() else { return nil }
        let count = CGImageSourceGetCount(s), take = moving ? min(count, 48) : 1
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 900] as CFDictionary
        var frames: [CGImage] = [], seconds = 0.0
        for i in 0..<take {
            guard let f = CGImageSourceCreateThumbnailAtIndex(s, i, options) else { continue }
            frames.append(f)
            let gif = (CGImageSourceCopyPropertiesAtIndex(s, i, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            seconds += max(0.02, gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0.1)
        }
        guard !frames.isEmpty else { return nil }
        let art = Art(frames, seconds)
        cache.setObject(art, forKey: key as NSString, cost: frames.reduce(0) { $0 + $1.bytesPerRow * $1.height })
        return art
    }
}

/// A picture that fills its space. Core Animation plays the frames, so a moving cover costs no work in the app itself.
private struct ArtView: UIViewRepresentable {
    var art: ArtCache.Art, pixels: Bool, focus = ArtFocus()
    final class Box: UIView {
        let picture = CALayer(); var size = CGSize.zero, focus = ArtFocus()
        override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); picture.frame = focus.frame(picture: size, in: bounds.size); CATransaction.commit() }
    }
    func makeUIView(context: Context) -> Box { let v = Box(); v.clipsToBounds = true; v.isUserInteractionEnabled = false; v.layer.addSublayer(v.picture); return v }
    func updateUIView(_ box: Box, context: Context) {
        box.size = CGSize(width: art.frames[0].width, height: art.frames[0].height); box.focus = focus; box.setNeedsLayout(); let v = (layer: box.picture, 0)
        v.layer.contents = art.frames[0]; v.layer.magnificationFilter = pixels ? .nearest : .linear; v.layer.removeAnimation(forKey: "art")
        guard art.frames.count > 1 else { return }
        let a = CAKeyframeAnimation(keyPath: "contents"); a.values = art.frames; a.duration = art.seconds; a.calculationMode = .discrete; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
        v.layer.add(a, forKey: "art")
    }
}

/// A course's picture: its own, or the scene it was given, or its colour drawn when neither can be shown. Never fetched from the internet.
struct CourseArt: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("movingCovers") private var moving = true
    @AppStorage("coverStyle") private var style = "scenes"
    var course: Course
    /// Moves only where one picture leads the screen.
    var mayMove = false

    var body: some View {
        let _ = model.picturesVersion
        let move = mayMove && moving && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        ZStack {
            if let item { ArtPicture(item, plays: move, focus: focus) } else if let (art, pixels) = picture(move) { ArtView(art: art, pixels: pixels, focus: focus) } else { Drawn(course: course) }
        }
        // The picture itself takes no touches, so the button around it needs a shape to be touched on. Without one, tapping a picture did nothing.
        .contentShape(Rectangle()).accessibilityHidden(true)
    }
    private var focus: ArtFocus { ArtFocus(course.coverStyle) }
    private var own: String? { model.data.hasOwnCover(course) ? course.cover : nil }
    private var item: ArtItem? {
        if let own { return ArtLibrary.find(own) }
        return style == "scenes" ? model.scene(for: course).flatMap { ArtLibrary.find($0) } : nil
    }
    private func picture(_ move: Bool) -> (ArtCache.Art, Bool)? {
        for c in [own, own == nil ? nil : course.coverArt].compactMap({ $0 }) {
            if c.hasPrefix("lib:px-"), let a = ArtCache.scene(String(c.dropFirst(7)), moving: move) { return (a, true) }
            if c.hasPrefix("asset:"), let a = ArtCache.asset(String(c.dropFirst(6)), moving: move) { return (a, false) }
        }
        guard own == nil, style == "scenes", let name = model.scene(for: course) else { return nil }
        return ArtCache.scene(name, moving: move).map { ($0, true) }
    }
    /// Lines in the course's colour, the same for the same course.
    struct Drawn: View {
        var course: Course
        var body: some View {
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: course.colorHex)))
                let seed = Double(Scenes.key(course).unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 997 })
                for i in 0..<7 {
                    var p = Path(); let y = size.height * (0.12 + 0.14 * Double(i)), sway = size.height * (0.10 + (seed.truncatingRemainder(dividingBy: 7)) / 50)
                    p.move(to: CGPoint(x: 0, y: y)); p.addCurve(to: CGPoint(x: size.width, y: y), control1: CGPoint(x: size.width * 0.33, y: y - sway * 2), control2: CGPoint(x: size.width * 0.66, y: y + sway * 2))
                    ctx.stroke(p, with: .color(.white.opacity(0.22)), lineWidth: 1.5)
                }
            }
        }
    }
}

extension MobileModel {
    /// The scene of a course without a picture of its own: the one the Schoology tab, the browser and Desk show for it.
    func scene(for c: Course) -> String? { data.scene(for: c, kept: "scenes-\(book.currentID?.uuidString ?? "")") }
}
