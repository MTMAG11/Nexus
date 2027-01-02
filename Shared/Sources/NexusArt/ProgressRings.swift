import SwiftUI
import NexusCore

/// What of a ring or bar is not filled yet: its own color, strong enough to be seen on white and on black.
let progressTrack = 0.34

/// A ring for each course, one inside the other, filled as its work for the week is finished, with the whole in the middle. It moves once when a count changes.
public struct ProgressRings: View {
    var progress: WorkProgress, size: Double, color: (WorkProgress.Ring) -> Color
    @Environment(\.accessibilityReduceMotion) private var still
    public init(_ progress: WorkProgress, size: Double, color: @escaping (WorkProgress.Ring) -> Color) { self.progress = progress; self.size = size; self.color = color }
    public var body: some View {
        // However many courses there are, the numbers in the middle keep their room.
        let n = Double(max(1, progress.rings.count)), step = min(size * 0.078, size * 0.28 / n), wide = min(size * 0.056, step * 0.72)
        ZStack {
            if progress.rings.isEmpty { Circle().inset(by: wide / 2).stroke(.quaternary, lineWidth: wide) }
            ForEach(Array(progress.rings.enumerated()), id: \.element.id) { i, r in
                let c = color(r), inset = wide / 2 + Double(i) * step
                Circle().inset(by: inset).stroke(c.opacity(progressTrack), lineWidth: wide)
                // A ring nothing is finished in yet still says whose it is: a dot where it will start.
                if r.done == 0 { Circle().fill(c).frame(width: wide, height: wide).offset(y: inset - size / 2) }
                Circle().inset(by: inset).trim(from: 0, to: r.part).stroke(c, style: StrokeStyle(lineWidth: wide, lineCap: .round)).rotationEffect(.degrees(-90)).opacity(r.done == 0 ? 0 : 1)
            }
            VStack(spacing: 0) {
                Text("\(progress.percent)%").font(.system(size: size * 0.155, weight: .bold)).contentTransition(.numericText())
                Text("\(progress.done)/\(progress.total)").font(.system(size: size * 0.085, weight: .medium))
            }.monospacedDigit()
        }
        .frame(width: size, height: size).animation(still ? nil : .timingCurve(0.3, 0.9, 0.3, 1, duration: 0.9), value: progress)
        .accessibilityElement(children: .ignore).accessibilityLabel("Progress this week").accessibilityValue("\(progress.done) of \(progress.total) done" + (progress.words.isEmpty ? "" : ". " + progress.words))
    }
}

/// The week's progress in the way the student chose: rings, a bar for each course, or everything on one line.
public struct ProgressFigure: View {
    var progress: WorkProgress, kind: ProgressLook, size: Double, text: Font, quiet: Color, color: (WorkProgress.Ring) -> Color
    public init(_ progress: WorkProgress, kind: ProgressLook, size: Double, text: Font, quiet: Color, color: @escaping (WorkProgress.Ring) -> Color) { self.progress = progress; self.kind = kind; self.size = size; self.text = text; self.quiet = quiet; self.color = color }
    public var body: some View {
        switch kind {
        case .rings: ProgressRings(progress, size: size, color: color)
        case .bars:
            VStack(spacing: 9) {
                ForEach(progress.rings) { r in
                    VStack(spacing: 4) {
                        HStack { Text(r.name).lineLimit(1); Spacer(minLength: 6); Text("\(r.done)/\(r.total)").monospacedDigit().foregroundStyle(quiet) }.font(text)
                        GeometryReader { g in Capsule().fill(color(r).opacity(progressTrack)); Capsule().fill(color(r)).frame(width: r.done == 0 ? 0 : max(6, g.size.width * r.part)) }.frame(height: 7)
                    }.accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue("\(r.done) of \(r.total) done")
                }
            }
        case .line:
            VStack(alignment: .leading, spacing: 7) {
                HStack { Text("\(progress.done) of \(progress.total) done"); Spacer(minLength: 6); Text("\(progress.percent)%").monospacedDigit().foregroundStyle(quiet) }.font(text)
                // Each course has as much of the line as it has work, filled as far as that is done.
                GeometryReader { g in
                    let gap = 3.0, n = Double(max(1, progress.rings.count)), room = max(0, g.size.width - gap * (n - 1)), all = Double(max(1, progress.total))
                    HStack(spacing: gap) { ForEach(progress.rings) { r in let w = room * Double(r.total) / all; ZStack(alignment: .leading) { Rectangle().fill(color(r).opacity(progressTrack)); Rectangle().fill(color(r)).frame(width: w * r.part) }.frame(width: w) } }.clipShape(Capsule())
                }.frame(height: 8)
            }.accessibilityElement(children: .ignore).accessibilityLabel("Progress this week").accessibilityValue("\(progress.done) of \(progress.total) done")
        }
    }
}
