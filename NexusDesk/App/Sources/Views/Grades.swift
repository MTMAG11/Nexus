import SwiftUI
import NexusCore

// Grades as Desk shows them: read only, from what the student chose to share in the extension. Colour on a grade means the course,
// never good or bad; direction is shown with a plain arrow and words.

struct Sparkline: View {
    @Environment(\.desk) private var desk
    var series: [[Double]]
    var color: Color
    var showsEnd = true
    var body: some View {
        GeometryReader { geo in
            let values = series.compactMap(\.last)
            if values.count > 1, let lo = values.min(), let hi = values.max() {
                let pad = max(1, (hi - lo) * 0.2), a = lo - pad, b = hi + pad
                let pts: [CGPoint] = values.enumerated().map { i, v in
                    CGPoint(x: geo.size.width * CGFloat(i) / CGFloat(values.count - 1), y: geo.size.height * (1 - CGFloat((v - a) / (b - a))))
                }
                let line = Path { p in p.addLines(pts) }
                let area = Path { p in p.addLines(pts); p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height)); p.addLine(to: CGPoint(x: 0, y: geo.size.height)); p.closeSubpath() }
                ZStack {
                    area.fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    line.stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    if showsEnd, let last = pts.last { Circle().fill(color).frame(width: 6, height: 6).position(last) }
                }
            } else {
                Capsule().fill(desk.muted.opacity(0.2)).frame(height: 1.5).frame(maxHeight: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

/// "A-  91%" as a small mark.
struct GradeMark: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var grade: CourseGrade
    var size: CGFloat = 15
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if model.gradesHidden { Text("•••").font(.system(size: size, weight: .semibold)).foregroundStyle(desk.muted) }
            else if !grade.letter.isEmpty { Text(grade.letter).font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(desk.text) }
            if !model.gradesHidden, let p = grade.pct { Text(String(format: "%.0f%%", p)).font(.system(size: size * 0.78, weight: .medium)).monospacedDigit().foregroundStyle(desk.muted) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.gradesHidden ? "Grade hidden" : "Grade \(grade.letter) \(grade.pct.map { String(format: "%.0f percent", $0) } ?? "")")
    }
}

extension CourseGrade {
    var trendWords: String? {
        guard let t = trend, abs(t) >= 0.05 else { return series.count > 1 ? "Steady" : nil }
        return String(format: "%@ %.1f", t > 0 ? "Up" : "Down", abs(t))
    }
    var trendSymbol: String? {
        guard let t = trend, abs(t) >= 0.05 else { return nil }
        return t > 0 ? "arrow.up.right" : "arrow.down.right"
    }
}

/// The grade panel at the head of a course: the figure, where it has been, and the latest changes.
struct CourseGradePanel: View {
    @Environment(\.desk) private var desk
    var grade: CourseGrade
    var color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Grade").font(desk.font(11.5, .semibold)).tracking(0.8).textCase(.uppercase).foregroundStyle(desk.muted)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(!grade.letter.isEmpty ? grade.letter : grade.pct.map { String(format: "%.1f%%", $0) } ?? "—").font(desk.figure(46)).foregroundStyle(desk.text)
                    if let p = grade.pct, !grade.letter.isEmpty { Text(String(format: "%.1f%%", p)).font(desk.font(18, .medium)).monospacedDigit().foregroundStyle(desk.muted) }
                }
                HStack(spacing: 6) {
                    if let s = grade.trendSymbol { Image(systemName: s).deskFont(size: 11, weight: .bold) }
                    if let w = grade.trendWords { Text(w + (grade.series.count > 1 ? " over \(grade.series.count) readings" : "")) }
                }
                .font(desk.font(12.5)).foregroundStyle(desk.muted)
                if !grade.period.isEmpty || grade.readingDate != nil {
                    Text([grade.period.isEmpty ? nil : grade.period, grade.readingDate.map { "read " + $0.formatted(.relative(presentation: .named)) }].compactMap { $0 }.joined(separator: " · "))
                        .font(desk.font(11.5)).foregroundStyle(desk.muted.opacity(0.85))
                }
            }
            .frame(minWidth: 170, alignment: .leading)
            Sparkline(series: grade.series, color: color).frame(minWidth: 140, maxWidth: .infinity).frame(height: 78)
            if !grade.changes.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Latest changes").font(desk.font(11.5, .semibold)).tracking(0.8).textCase(.uppercase).foregroundStyle(desk.muted)
                    ForEach(Array(grade.changes.suffix(3).reversed().enumerated()), id: \.offset) { _, c in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.n.isEmpty ? c.t.capitalized : c.n).font(desk.font(13, .medium)).lineLimit(1)
                            Text(c.line)
                                .font(desk.font(11.5)).foregroundStyle(desk.muted).lineLimit(1)
                        }
                    }
                }
                .frame(width: 210, alignment: .leading)
            }
        }
    }
}
