import SwiftUI
import AVFoundation
import ImageIO
import NexusCore
#if canImport(UIKit)
import UIKit
public typealias ArtPlatformView = UIView
#else
import AppKit
public typealias ArtPlatformView = NSView
#endif

/// The artwork's files: a film the hardware plays, a still of it, and a wide still for behind the pages.
public enum ArtFiles {
    public enum Kind: String, Sendable { case film = ".mp4", still = "-still.avif", wide = "-wide.avif", icon = "-icon.avif", darkIcon = "-icon-dark.avif" }
    public static func url(_ name: String, _ kind: Kind) -> URL? {
        guard name.range(of: "^[a-z0-9-]{1,40}$", options: .regularExpression) != nil else { return nil }
        let u = Bundle.module.bundleURL, file = name + kind.rawValue
        for base in [Bundle.module.resourceURL ?? u, u] { let f = base.appendingPathComponent("Art/" + file); if FileManager.default.fileExists(atPath: f.path) { return f } }
        return nil
    }
}

/// Stills, decoded away from the main thread and kept while there is memory for them.
@MainActor public enum ArtStills {
    private static let cache: NSCache<NSString, CGImage> = { let c = NSCache<NSString, CGImage>(); c.totalCostLimit = 40_000_000; return c }()
    // One at a time, on a thread of its own. The decoder waits for other threads while it works: a grid of pictures decoded in tasks took every
    // thread Swift had, and then each waited for the others for ever.
    private static let queue = DispatchQueue(label: "nexus.art.stills", qos: .userInitiated)
    public static func ready(_ name: String, _ kind: ArtFiles.Kind) -> CGImage? { cache.object(forKey: (name + kind.rawValue) as NSString) }
    public static func load(_ name: String, _ kind: ArtFiles.Kind) async -> CGImage? {
        if let hit = ready(name, kind) { return hit }
        let image: CGImage? = await withCheckedContinuation { done in
            queue.async {
                guard let url = ArtFiles.url(name, kind), let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return done.resume(returning: nil) }
                done.resume(returning: CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary))
            }
        }
        if let image { cache.setObject(image, forKey: (name + kind.rawValue) as NSString, cost: image.bytesPerRow * image.height) }
        return image
    }
}

/// One of the app's icons, as the home screen shows it.
public struct IconPicture: View {
    @Environment(\.colorScheme) private var scheme
    @State private var image: CGImage?
    private let id: String
    public init(_ icon: AppIcon) { id = icon.id }
    public var body: some View {
        let kind: ArtFiles.Kind = scheme == .dark ? .darkIcon : .icon
        ZStack { if let i = ArtStills.ready(id, kind) ?? image { Image(decorative: i, scale: 1).resizable().interpolation(.high) } else { Color.clear } }
            .aspectRatio(1, contentMode: .fit).task(id: kind.rawValue) { image = await ArtStills.load(id, kind) }
    }
}

/// A picture of the library that fills its space. It moves only while it is on screen, in a window, with the app in front, and never with Reduce
/// Motion or Low Power Mode on.
public struct ArtPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var image: CGImage?
    @State private var seen = true
    var name: String, wide: Bool, plays: Bool, focus: ArtFocus
    public init(_ item: ArtItem, wide: Bool = false, plays: Bool = false, focus: ArtFocus = ArtFocus()) { name = item.name; self.wide = wide; self.plays = plays; self.focus = focus }
    public var body: some View {
        let kind: ArtFiles.Kind = wide ? .wide : .still
        let moves = plays && seen && !reduceMotion && phase != .background && !ProcessInfo.processInfo.isLowPowerModeEnabled
        Surface(name: name, image: image ?? ArtStills.ready(name, kind), plays: moves, focus: focus)
            .background(Color.gray.opacity(0.18)).clipped().allowsHitTesting(false).accessibilityHidden(true)
            .modifier(Seen(seen: $seen, watch: plays))
            .task(id: name + kind.rawValue) { image = await ArtStills.load(name, kind) }
    }
    private struct Seen: ViewModifier {
        @Binding var seen: Bool
        var watch: Bool
        func body(content: Content) -> some View {
            if #available(iOS 18, macOS 15, *) { content.onScrollVisibilityChange(threshold: 0.2) { if watch { seen = $0 } } } else { content.onAppear { seen = true }.onDisappear { seen = false } }
        }
    }
    #if canImport(UIKit)
    private struct Surface: UIViewRepresentable {
        var name: String, image: CGImage?, plays: Bool, focus: ArtFocus
        func makeUIView(context: Context) -> ArtSurface { ArtSurface() }
        func updateUIView(_ v: ArtSurface, context: Context) { v.show(name, image, plays: plays, focus: focus) }
        static func dismantleUIView(_ v: ArtSurface, coordinator: ()) { v.stop() }
    }
    #else
    private struct Surface: NSViewRepresentable {
        var name: String, image: CGImage?, plays: Bool, focus: ArtFocus
        func makeNSView(context: Context) -> ArtSurface { ArtSurface() }
        func updateNSView(_ v: ArtSurface, context: Context) { v.show(name, image, plays: plays, focus: focus) }
        static func dismantleNSView(_ v: ArtSurface, coordinator: ()) { v.stop() }
    }
    #endif
}

/// One still and, over it, one film: both placed by the same focus.
public final class ArtSurface: ArtPlatformView {
    private let still = CALayer(), film = AVPlayerLayer()
    private var name = "", wants = false, focus = ArtFocus(), size = CGSize(width: 5, height: 2)
    private var player: AVQueuePlayer?, looper: AVPlayerLooper?, ready: NSKeyValueObservation?
    /// How many films are open now, for the tests and the measurements.
    @MainActor public private(set) static var playing = 0
    /// A device can only decode so many films at once; past that they would all stutter. The ones that did not fit stay stills until one makes room.
    #if canImport(UIKit)
    @MainActor public static let most = 14
    #else
    @MainActor public static let most = 28
    #endif
    @MainActor private static let waiting = NSHashTable<ArtSurface>.weakObjects()
    @MainActor private static func freed() { playing -= 1; if let next = waiting.allObjects.first(where: { $0.wants && $0.window != nil }) { waiting.remove(next); next.follow() } }
    override init(frame: CGRect) {
        super.init(frame: frame)
        #if canImport(UIKit)
        clipsToBounds = true; isUserInteractionEnabled = false; let root = layer
        #else
        wantsLayer = true; layer = CALayer(); let root = layer!; root.masksToBounds = true
        #endif
        for l in [still, film] { l.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull()]; root.addSublayer(l) }
        still.contentsGravity = .resize; film.videoGravity = .resize; film.opacity = 0
    }
    required init?(coder: NSCoder) { nil }

    func show(_ name: String, _ image: CGImage?, plays: Bool, focus: ArtFocus) {
        if name != self.name { stop(); self.name = name }
        if let image { still.contents = image; size = CGSize(width: image.width, height: image.height) }
        self.focus = focus; wants = plays; place(); follow()
    }
    private func place() {
        var r = focus.frame(picture: size, in: bounds.size)
        #if !canImport(UIKit)
        r.origin.y = bounds.height - r.maxY
        #endif
        CATransaction.begin(); CATransaction.setDisableActions(true); still.frame = r; film.frame = r; CATransaction.commit()
    }
    #if canImport(UIKit)
    public override func layoutSubviews() { super.layoutSubviews(); place() }
    public override func didMoveToWindow() { super.didMoveToWindow(); follow() }
    #else
    public override func layout() { super.layout(); place() }
    public override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); follow() }
    public override func hitTest(_ p: NSPoint) -> NSView? { nil }
    #endif
    private func follow() { if wants, window != nil { play() } else { stop() } }
    private func play() {
        guard player == nil, let url = ArtFiles.url(name, .film) else { return }
        guard Self.playing < Self.most else { Self.waiting.add(self); return }
        #if canImport(UIKit)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)      // never quiets somebody's music
        #endif
        let p = AVQueuePlayer(); p.isMuted = true; p.preventsDisplaySleepDuringVideoPlayback = false; p.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: p, templateItem: AVPlayerItem(url: url)); film.player = p; player = p; Self.playing += 1
        ready = film.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] l, _ in if l.isReadyForDisplay { DispatchQueue.main.async { guard self?.player != nil else { return }; self?.film.opacity = 1 } } }
        p.play()
    }
    func stop() {
        Self.waiting.remove(self)
        guard player != nil else { return }
        ready = nil; looper?.disableLooping(); looper = nil; player?.pause(); player?.removeAllItems(); player = nil; film.player = nil; film.opacity = 0; Self.freed()
    }
    deinit { if player != nil { player?.pause(); DispatchQueue.main.async { ArtSurface.freed() } } }
}
