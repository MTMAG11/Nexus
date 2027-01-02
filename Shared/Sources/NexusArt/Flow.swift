import SwiftUI

/// Small things side by side, on as many lines as they need.
public struct Flow: Layout {
    private let gap: CGFloat
    public init(gap: CGFloat = 6) { self.gap = gap }
    private func places(_ width: CGFloat, _ views: Subviews) -> ([CGPoint], CGSize) {
        var at = CGPoint.zero, high: CGFloat = 0, wide: CGFloat = 0, out: [CGPoint] = []
        for v in views { let s = v.sizeThatFits(.init(width: width, height: nil)); if at.x > 0, at.x + s.width > width { at = CGPoint(x: 0, y: at.y + high + gap); high = 0 }; out.append(at); at.x += s.width + gap; high = max(high, s.height); wide = max(wide, at.x - gap) }
        return (out, CGSize(width: wide, height: at.y + high))
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { places(proposal.width ?? .infinity, subviews).1 }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for (v, p) in zip(subviews, places(bounds.width, subviews).0) { v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .init(width: bounds.width, height: nil)) } }
}
