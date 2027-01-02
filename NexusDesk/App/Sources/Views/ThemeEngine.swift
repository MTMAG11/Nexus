import SwiftUI
import AppKit
import NexusCore
import NexusArt

// The native appearance engine: everything a theme says beyond colour. `ThemeStyle` (shared, tested) decides what each skin
// means; this file draws it: typefaces, textures, the page background, and the type scale used by every screen.

/// Typefaces by the names themes use. Each name lists what to look for on a Mac, best first; a theme file never names a font
/// itself, so nothing is downloaded and nothing unexpected can load. A family that is not installed falls back to a system design.
enum DeskFonts {
    private static let candidates: [String: [String]] = [
        "humanist": ["Gill Sans", "Optima", "Avenir Next"], "serif": ["Charter", "Georgia"], "grotesk": ["Helvetica Neue", "Helvetica"],
        "geneva": ["Geneva", "Verdana"], "editorial": ["Palatino", "Georgia"], "geometric": ["Futura", "Avenir Next"],
        "typewriter": ["American Typewriter", "Courier New"],
    ]
    private static var found: [String: String?] = [:]
    /// The installed family for a theme font name, or nil to use the system design.
    static func family(_ key: String) -> String? {
        if let known = found[key] { return known }
        let name = candidates[key]?.first { NSFont(name: $0, size: 12) != nil }
        found[key] = .some(name)
        return name
    }
    static func design(_ key: String) -> Font.Design {
        switch key {
        case "rounded": return .rounded
        case "mono", "typewriter": return .monospaced
        case "serif", "editorial": return .serif
        default: return .default
        }
    }
    /// Desk's reading size: the screens were drawn at the Mac's small control sizes and read as cramped in a large window, so every
    /// themed size is raised by this much (layout widths and panel padding follow it). The text size setting still multiplies it.
    static let boost: CGFloat = 1.14
    /// macOS point sizes of the text styles the screens use.
    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 26
        case .title: return 22
        case .title2: return 17
        case .title3: return 15
        case .headline, .body: return 13
        case .callout: return 12
        case .subheadline: return 11
        default: return 10
        }
    }
}

extension DeskTheme {
    var style: ThemeStyle { ThemeStyle(spec) }
    /// Quiet text in the sidebar: system secondary for the native look, else the sidebar's own text softened to stay legible.
    var sidebarQuiet: Color {
        let q = ThemeStyle.sidebarQuiet(ThemeContrastRGB.of(spec.color("sidebarText")), ThemeContrastRGB.of(spec.color("sidebar")))
        return Color(red: q.0, green: q.1, blue: q.2)
    }

    /// The sidebar's strongest words, and the accent as it reads on the row that is chosen.
    var sidebarInk: Color { Color(hex: ThemeInk.readable(spec.color("sidebarText"), on: [spec.color("sidebar"), spec.color("navActive")], ratio: 9)) }
    var sidebarAccent: Color { Color(hex: ThemeInk.readable(spec.color("accent"), on: [spec.color("navActive")], ratio: 3.5)) }

    /// A font at a size and weight in the theme's typeface; headings use the heading face. Body text at the regular weight takes
    /// the theme's body weight.
    func make(_ size: CGFloat, _ weight: Font.Weight, heading: Bool, boosted: Bool = true) -> Font {
        let st = style
        let key = heading ? spec.headingFont : spec.font
        let w: Font.Weight = heading ? headingWeight : (weight == .regular ? Self.weight(st.bodyWeight) : weight)
        let pt = size * scale * (boosted ? DeskFonts.boost : 1)
        if st.monoEverywhere { return .system(size: pt, weight: w, design: .monospaced) }
        if let own = TypeFaces.font(key, size: pt, weight: Self.number(w)) { return own }
        if let family = DeskFonts.family(key) { return Font.custom(family, size: pt).weight(w) }
        return .system(size: pt, weight: w, design: DeskFonts.design(key))
    }
    static func number(_ w: Font.Weight) -> Double { [.ultraLight: 200, .thin: 200, .light: 300, .regular: 400, .medium: 500, .semibold: 600, .bold: 700, .heavy: 800, .black: 900][w] ?? 400 }
    static func weight(_ n: Double) -> Font.Weight { n >= 800 ? .heavy : n >= 700 ? .bold : n >= 600 ? .semibold : n >= 500 ? .medium : .regular }

    /// Font for a text style the way every screen asks for it.
    func font(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let heading = [.largeTitle, .title, .title2, .title3].contains(style)
        let base: Font.Weight = weight ?? (style == .headline ? .semibold : .regular)
        return make(DeskFonts.size(style), base, heading: heading && weight == nil)
    }
}

private struct DeskFontModifier: ViewModifier {
    @Environment(\.desk) private var desk
    var style: Font.TextStyle?
    var size: CGFloat?
    var weight: Font.Weight?
    func body(content: Content) -> some View {
        if let style { content.font(desk.font(style, weight: weight)) }
        else { content.font(desk.make(size ?? 13, weight ?? .regular, heading: false)) }
    }
}
extension View {
    /// Text in the theme's typeface and weight (also scaled by the text size setting).
    func deskFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View { modifier(DeskFontModifier(style: style, size: nil, weight: weight)) }
    func deskFont(size: CGFloat, weight: Font.Weight? = nil) -> some View { modifier(DeskFontModifier(style: nil, size: size, weight: weight)) }
}

// MARK: Texture

/// A quiet pattern over the page, drawn once and never animated. Light and dark themes get different strengths.
struct TextureView: View {
    var kind: String
    var dark: Bool
    var body: some View {
        Canvas { ctx, size in
            let ink = (dark ? Color.white : Color.black)
            switch kind {
            case "grain":
                var g = SeededRandom(seed: 7)
                for _ in 0..<Int(size.width * size.height / 520) {
                    let p = CGPoint(x: g.next() * size.width, y: g.next() * size.height)
                    ctx.fill(Path(CGRect(x: p.x, y: p.y, width: 1, height: 1)), with: .color(ink.opacity(0.05 + 0.05 * g.next())))
                }
            case "ruled":
                var y: CGFloat = 28
                while y < size.height { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(ink.opacity(0.07))); y += 28 }
            case "grid":
                var x: CGFloat = 0
                while x < size.width { ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(ink.opacity(0.06))); x += 24 }
                var y: CGFloat = 0
                while y < size.height { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(ink.opacity(0.06))); y += 24 }
            case "dots":
                var y: CGFloat = 9
                while y < size.height { var x: CGFloat = 9; while x < size.width { ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(ink.opacity(0.14))); x += 18 }; y += 18 }
            case "stripes":
                var x: CGFloat = -size.height
                while x < size.width {
                    var p = Path(); p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    ctx.stroke(p, with: .color(ink.opacity(0.05)), lineWidth: 1); x += 14
                }
            default: break
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small deterministic generator, so a texture is the same every time it is drawn.
struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return CGFloat(state % 10_000) / 10_000
    }
}

// MARK: The page background

/// What is behind every page: the theme's ground, its texture, and the picture, gradient or colour it asks for. The picture is
/// the checked copy the extension shared (`LookState.backgroundArt`); with none, a picture or library background is simply absent.
struct DeskBackdrop: View {
    var veil = 0.0
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let b = desk.spec.background
        ZStack {
            desk.bg
            if b.enabled {
                art(b)
                // Whatever the picture is, the page stays readable: the page's own colour sits over it.
                // A theme made with artwork already says how much of it may show.
                if (b.kind == "picture" || b.kind == "library"), veil > 0 || desk.spec.art == nil { desk.bg.opacity(max(veil, desk.spec.art == nil ? 0.4 : 0)) }
            }
            TextureView(kind: desk.style.texture, dark: desk.isDark)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func art(_ b: ThemeSpec.Background) -> some View {
        switch b.kind {
        case "color":
            Color(hex: b.color).opacity(b.opacity).blur(radius: b.blur)
        case "gradient":
            let r = b.angle * .pi / 180, dx = sin(r), dy = -cos(r)
            LinearGradient(colors: [Color(hex: b.color), Color(hex: b.color2)],
                           startPoint: UnitPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2), endPoint: UnitPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2))
                .opacity(b.opacity).blur(radius: b.blur)
        default:
            if let a = desk.spec.art {
                ArtPicture(a, wide: !b.animate, plays: b.animate && AppActivity.shared.active).opacity(b.opacity).blur(radius: b.blur)
            } else if let id = model.data.preferences.look?.backgroundArt.flatMap({ $0.hasPrefix("asset:") ? String($0.dropFirst(6)) : nil }), AssetStore.isID(id),
               let image = CoverCache.image(id) {
                BackgroundPicture(image: image, fit: b.fit, position: b.position, animate: b.animate && !reduceMotion && AppActivity.shared.active)
                    .opacity(b.opacity).blur(radius: b.blur)
                    .clipped()
            }
        }
    }
}

/// Whether the app is in front. Animated backgrounds stop while Nexus Desk is in the background, so it costs no CPU, GPU or battery
/// when nobody is looking at it.
@Observable final class AppActivity {
    static let shared = AppActivity()
    var active = NSApplication.shared.isActive
    private init() {
        let c = NotificationCenter.default
        c.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in self.active = true }
        c.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in self.active = false }
    }
}

private struct BackgroundPicture: View {
    var image: NSImage
    var fit: String
    var position: String
    var animate: Bool
    var body: some View {
        GeometryReader { geo in
            let iw = max(1, image.size.width), ih = max(1, image.size.height)
            let scale = fit == "contain" ? min(geo.size.width / iw, geo.size.height / ih) : max(geo.size.width / iw, geo.size.height / ih)
            let w = iw * scale, h = ih * scale
            let x = position == "left" ? w / 2 : position == "right" ? geo.size.width - w / 2 : geo.size.width / 2
            let y = position == "top" ? h / 2 : position == "bottom" ? geo.size.height - h / 2 : geo.size.height / 2
            FilledImage(image: image, animate: animate).frame(width: w, height: h).position(x: x, y: y)
        }
    }
}

enum ThemeContrastRGB {
    static func of(_ hex: String) -> (Double, Double, Double) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
    }
}
