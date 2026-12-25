import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents
import NexusCore

private func tint(_ hex: String) -> Color { hex.isEmpty ? .orange : Color(hex: ThemeInk.readable(hex, on: ["#000000"], ratio: 4.5)) }

/// The timer on the Lock Screen and around the camera.
struct FocusActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { c in
            let s = c.state, over = c.isStale && s.paused == nil
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(over ? (s.isRest ? "Break over" : "Time is up") : s.isRest ? "Break" : s.title.isEmpty ? "Focus" : s.title).font(.headline).lineLimit(1)
                    if !s.isRest, !s.course.isEmpty { Text(s.course).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                    if !over { Clock(s: s).font(.system(size: 34, weight: .semibold)) }
                }
                Spacer(minLength: 0)
                Buttons(s: s, over: over)
            }
            .padding(16).activityBackgroundTint(Color.black.opacity(0.72)).activitySystemActionForegroundColor(.white).foregroundStyle(.white).widgetURL(DeepLink.focus(nil, minutes: nil).url)
        } dynamicIsland: { c in
            let s = c.state, over = c.isStale && s.paused == nil
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { VStack(alignment: .leading, spacing: 1) { Text(s.isRest ? "Break" : s.title.isEmpty ? "Focus" : s.title).font(.headline).lineLimit(1); if !s.course.isEmpty, !s.isRest { Text(s.course).font(.caption).foregroundStyle(.secondary).lineLimit(1) } }.padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { Buttons(s: s, over: over) }
                DynamicIslandExpandedRegion(.bottom) { if over { Text(s.isRest ? "Break over" : "Time is up").font(.title2.weight(.semibold)) } else { Clock(s: s).font(.system(size: 38, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6) } }
            } compactLeading: { Image(systemName: s.isRest ? "cup.and.saucer.fill" : "timer").foregroundStyle(tint(s.colorHex)) }
            compactTrailing: { if over { Image(systemName: "checkmark").foregroundStyle(tint(s.colorHex)) } else { Clock(s: s).font(.caption.weight(.semibold)).frame(maxWidth: 48) } }
            minimal: { if over || s.paused != nil { Image(systemName: over ? "checkmark" : "pause.fill").foregroundStyle(tint(s.colorHex)) } else { ProgressView(timerInterval: s.start...max(s.end, s.start.addingTimeInterval(1)), countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.circular).tint(tint(s.colorHex)) } }
            .widgetURL(DeepLink.focus(nil, minutes: nil).url).keylineTint(tint(s.colorHex))
        }
    }
    struct Clock: View {
        var s: FocusAttributes.ContentState
        var body: some View {
            if let p = s.paused { Text(Duration.seconds(p.rounded(.up)).formatted(.time(pattern: p >= 3600 ? .hourMinuteSecond : .minuteSecond))).monospacedDigit().opacity(0.6) }
            else { Text(timerInterval: s.start...max(s.end, s.start.addingTimeInterval(1)), countsDown: true).monospacedDigit() }
        }
    }
    struct Buttons: View {
        var s: FocusAttributes.ContentState, over: Bool
        var body: some View {
            HStack(spacing: 10) {
                if over { round(FocusNext(rest: !s.isRest), s.isRest ? "play.fill" : "cup.and.saucer.fill", s.isRest ? "Focus again" : "Take a break") }
                else { round(FocusPause(resume: s.paused != nil), s.paused != nil ? "play.fill" : "pause.fill", s.paused != nil ? "Resume" : "Pause") }
                round(FocusStop(), "xmark", "Stop")
            }
        }
        private func round(_ i: some LiveActivityIntent, _ symbol: String, _ label: String) -> some View {
            Button(intent: i) { Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).background(.white.opacity(0.18), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(label)
        }
    }
}

/// The class that is on. When it ends, the same activity turns to the next one by itself; what follows that is told by the app.
struct ClassActivity: Widget {
    typealias Stop = ClassAttributes.ContentState.Stop
    /// What is shown now: the class, or the wait for the next.
    private struct Shown { var title: String, room: String, hex: String, from: Date, to: Date, waits: Bool, then: Stop?, over = false
        init(_ s: ClassAttributes.ContentState, stale: Bool) {
            if let n = s.now, !stale { (title, room, hex, from, to, waits, then) = (n.title, n.room, n.colorHex, n.start, n.end, false, s.next) }
            else if let x = s.next { let begun = stale && s.now == nil; (title, room, hex, from, to, waits, then) = (x.title, x.room, x.colorHex, begun ? x.start : s.now?.end ?? Date(), begun ? x.end : x.start, !begun, nil) }
            else { (title, room, hex, from, to, waits, then) = ("No more classes", "", "", Date(), Date(), false, nil); over = true }
            if to <= from { to = from.addingTimeInterval(1) }
        }
    }
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassAttributes.self) { c in
            let s = Shown(c.state, stale: c.isStale)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(tint(s.hex)).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.headline).lineLimit(1); if !s.room.isEmpty { Text(s.room).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) } }
                    Spacer(minLength: 8)
                    if !s.over { VStack(alignment: .trailing, spacing: 0) { Text(timerInterval: s.from...s.to, countsDown: true).font(.title2.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 96, alignment: .trailing); Text(s.waits ? "until it starts" : "left").font(.caption).foregroundStyle(.secondary) } }
                }
                if !s.over, !s.waits { ProgressView(timerInterval: s.from...s.to, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(tint(s.hex)) }
                if let t = s.then { Text("Then \(t.title)\(t.room.isEmpty ? "" : ", \(t.room)")").font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(16).activityBackgroundTint(Color.black.opacity(0.72)).foregroundStyle(.white).widgetURL(DeepLink.today.url)
        } dynamicIsland: { c in
            let s = Shown(c.state, stale: c.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.headline).lineLimit(1); Text(s.room).font(.caption).foregroundStyle(.secondary).lineLimit(1) }.padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { if !s.over { Text(timerInterval: s.from...s.to, countsDown: true).font(.title2.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 90) } }
                DynamicIslandExpandedRegion(.bottom) { if let t = s.then { Text("Then \(t.title)").font(.footnote).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6) } }
            } compactLeading: { Circle().fill(tint(s.hex)).frame(width: 12, height: 12) }
            compactTrailing: { if s.over { Image(systemName: "checkmark") } else { Text(timerInterval: s.from...s.to, countsDown: true).font(.caption.weight(.semibold)).monospacedDigit().frame(maxWidth: 48) } }
            minimal: { if s.over { Image(systemName: "checkmark") } else { ProgressView(timerInterval: s.from...s.to, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.circular).tint(tint(s.hex)) } }
            .widgetURL(DeepLink.today.url)
        }
    }
}
