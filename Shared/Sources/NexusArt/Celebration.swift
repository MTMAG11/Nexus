import SwiftUI
import NexusCore

/// A small burst of paper where something was finished: once, for what the student did, never for a page that opened. Off with Reduce Motion and by its switch
/// (`confetti`), and nothing of it is there or costs anything between two of them.
@MainActor @Observable public final class Celebration {
    public static let shared = Celebration()
    public struct Burst: Equatable, Identifiable { public let id = UUID(); let at: CGPoint, began: Date, colors: [Color]; public static func == (a: Burst, b: Burst) -> Bool { a.id == b.id } }
    public private(set) var burst: Burst?
    public static let length = 1.1
    public static var isOn: Bool { UserDefaults.standard.object(forKey: "confetti") as? Bool ?? true }
    /// `at` is in the window's own coordinates.
    public func finished(at p: CGPoint, color: Color) {
        guard Self.isOn else { return }
        let b = Burst(at: p, began: Date(), colors: [color, Color(red: 1, green: 0.69, blue: 0.18), Color(red: 0.33, green: 0.31, blue: 0.84), Color(red: 0.94, green: 0.42, blue: 0.56), Color(red: 0.3, green: 0.73, blue: 0.55)]); burst = b
        Task { try? await Task.sleep(for: .seconds(Self.length)); if burst == b { burst = nil } }
    }
}

private struct Paper: View {
    var burst: Celebration.Burst
    private struct Bit { var angle, speed, spin, size: Double; var color: Int }
    private static let bits: [Bit] = (0..<34).map { i in
        func r(_ n: Int) -> Double { let v = sin(Double(i * 97 + n * 31) * 12.9898) * 43758.5453; return v - v.rounded(.down) }
        return Bit(angle: -.pi / 2 + (r(1) - 0.5) * 2.7, speed: 150 + r(2) * 260, spin: (r(3) - 0.5) * 18, size: 5 + r(4) * 5, color: i % 5)
    }
    var body: some View {
        TimelineView(.animation) { t in
            Canvas { c, _ in
                let s = t.date.timeIntervalSince(burst.began); guard s < Celebration.length else { return }
                for b in Self.bits {
                    let slow = (1 - exp(-3.2 * s)) / 3.2, x = burst.at.x + cos(b.angle) * b.speed * slow * 1.5, y = burst.at.y + sin(b.angle) * b.speed * slow * 1.5 + 260 * s * s
                    var g = c; g.opacity = min(1, (Celebration.length - s) * 2.6); g.translateBy(x: x, y: y); g.rotate(by: .radians(b.spin * s)); g.scaleBy(x: 1, y: abs(cos(b.spin * s * 0.8)) * 0.8 + 0.2)
                    g.fill(Path(roundedRect: CGRect(x: -b.size / 2, y: -b.size / 3, width: b.size, height: b.size * 0.66), cornerRadius: 1.2), with: .color(burst.colors[b.color % burst.colors.count]))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct Celebrates: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.overlay { if !still, let b = Celebration.shared.burst { GeometryReader { g in Paper(burst: b).id(b.id).frame(width: g.size.width, height: g.size.height).offset(x: 0, y: 0).environment(\.layoutDirection, .leftToRight) }.ignoresSafeArea() } }
    }
}
extension View { /// Where the paper falls: once, around a whole window.
    public func celebrates() -> some View { modifier(Celebrates()) } }
