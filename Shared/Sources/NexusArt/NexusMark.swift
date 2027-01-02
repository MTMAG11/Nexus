import SwiftUI

/// The Nexus mark (the extension's icon, drawn natively so it follows nothing but the brand): an indigo tile, a white N, an amber dot.
public struct NexusMark: View {
    var size: CGFloat
    public init(size: CGFloat = 22) { self.size = size }
    private static func rgb(_ v: Int) -> Color { Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    public var body: some View {
        Canvas { ctx, sz in
            // The same numbers as Artwork/shapes.py, a little larger in its square.
            let k = sz.width / 1024 * 1.2, o = sz.width / 2 - 512 * k
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * k + o, y: y * k + o, width: w * k, height: h * k) }
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: sz), cornerRadius: sz.width * 0.225, style: .continuous), with: .linearGradient(Gradient(colors: [Self.rgb(0x6a5cf0), Self.rgb(0x3f31bd)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height)))
            var slant = Path(); for (i, p) in [(296.0, 286.0), (402, 286), (728, 738), (622, 738)].enumerated() { let q = CGPoint(x: p.0 * k + o, y: p.1 * k + o); if i == 0 { slant.move(to: q) } else { slant.addLine(to: q) } }
            slant.closeSubpath(); ctx.fill(slant, with: .color(Self.rgb(0xcfc8ff)))
            for r in [box(270, 286, 132, 452), box(622, 468, 132, 270)] { ctx.fill(Path(roundedRect: r, cornerRadius: 34 * k), with: .color(.white)) }
            ctx.fill(Path(ellipseIn: box(606, 262, 164, 164)), with: .color(Self.rgb(0xffb02e)))
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}
