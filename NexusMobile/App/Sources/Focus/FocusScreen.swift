import SwiftUI
import NexusCore
import NexusArt

/// One thing, one length of time, and something good to look at.
struct FocusScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var height
    @AppStorage("focusMinutes") private var minutes = 25
    @AppStorage("focusScene") private var scene = "rainy-sill"
    @State private var target: FocusTimer.Target?
    private static let scenes = ["rainy-sill", "hearth", "northern-lake", "lily-pond", "cloud-sea", "event-horizon", "moon-village", "hanami", "neon-alley", "zen-garden", "snow-globe", "open-sea"]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { at in
            let t = model.focus, wide = height == .compact
            let stack = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            stack {
                picture.frame(maxWidth: .infinity, maxHeight: type.isAccessibilitySize ? 150 : .infinity).ignoresSafeArea(edges: wide ? [.top, .leading, .bottom] : .top)
                ScrollView { VStack(spacing: 18) { if let t { running(t, at.date) } else { choosing } }.padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity) }.scrollBounceBehavior(.basedOnSize).fixedSize(horizontal: false, vertical: !type.isAccessibilitySize && !wide)
            }
            .background(look.ground.ignoresSafeArea())
        }
        .foregroundStyle(look.ink).fontDesign(look.design).tint(look.accent)
        .overlay(alignment: .topLeading) { round("chevron.down", "Close") { dismiss() }.accessibilityIdentifier("focus-close").padding(16) }
        .overlay(alignment: .topTrailing) { round("photo.on.rectangle.angled", "Another scene") { withAnimation(.easeInOut(duration: 0.6)) { let i = Self.scenes.firstIndex(of: scene) ?? 0; scene = Self.scenes[(i + 1) % Self.scenes.count] } }.padding(16) }
        .onAppear { target = model.focusWish?.target; if let m = model.focusWish?.minutes { minutes = m }; model.settleFocus() }
        .sensoryFeedback(.impact, trigger: model.focus?.phase).sensoryFeedback(.impact, trigger: model.focus?.isPaused)
    }
    private var picture: some View {
        ZStack { if let a = ArtLibrary.find("art-" + scene) { ArtPicture(a, plays: model.focus?.isPaused != true).id(scene).transition(.opacity) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .overlay(alignment: .bottom) { LinearGradient(colors: [look.ground.opacity(0), look.ground], startPoint: .top, endPoint: .bottom).frame(height: 90) }
    }
    private func round(_ symbol: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.42), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(label)
    }

    // MARK: Before

    @ViewBuilder private var choosing: some View {
        let e = target.flatMap { t in model.work.first { $0.id == Self.ref(t) } }, soon = model.work.filter { !$0.isDone && !$0.isSettled }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.prefix(8)
        Menu {
            Button("Anything") { target = nil }
            ForEach(Array(soon)) { w in Button { target = Self.target(w.id) } label: { Text(w.title); if !w.courseName.isEmpty { Text(w.courseName) } } }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 6) { Text(e?.title ?? "Anything").font(.title3.weight(look.heading)).lineLimit(2).multilineTextAlignment(.center); Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(look.quiet) }
                if let c = model.course(e?.courseID) { Text(c.nickname ?? c.name).font(.subheadline).foregroundStyle(look.quiet) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Focus on \(e?.title ?? "anything")").accessibilityIdentifier("focus-target")
        HStack(spacing: 8) {
            ForEach(FocusTimer.lengths, id: \.self) { m in
                Button { minutes = m } label: { Text("\(m)").font(.title3.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: .infinity, minHeight: 54).foregroundStyle(minutes == m ? look.onAccent : look.ink).background(minutes == m ? look.accent : look.panel, in: RoundedRectangle(cornerRadius: look.corner == 0 ? 0 : 14, style: .continuous)) }
                    .buttonStyle(.plain).accessibilityLabel("\(m) minutes").accessibilityAddTraits(minutes == m ? .isSelected : []).accessibilityIdentifier("focus-\(m)")
            }
        }
        Button { model.startFocus(target, minutes: minutes) } label: { Text("Start \(minutes) minutes").frame(maxWidth: .infinity, minHeight: 40).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent).accessibilityIdentifier("focus-start")
        if model.workedToday > 0 { Text("\(Workload.hours(model.workedToday)) today").font(.subheadline).foregroundStyle(look.quiet) }
    }

    // MARK: While it runs, and after

    @ViewBuilder private func running(_ t: FocusTimer, _ now: Date) -> some View {
        let over = t.isOver(now), left = Int(t.left(now).rounded(.up))
        VStack(spacing: 3) {
            Text(t.phase == .rest ? "Break" : t.title.isEmpty ? "Focus" : t.title).font(.title3.weight(look.heading)).lineLimit(2).multilineTextAlignment(.center)
            if t.phase == .work, !t.course.isEmpty { Text(t.course).font(.subheadline).foregroundStyle(look.quiet) }
        }
        if over {
            Text(t.phase == .rest ? "Break over" : "Time is up").font(.system(.largeTitle, weight: .bold)).accessibilityIdentifier("focus-over")
            Button { t.phase == .rest ? model.againFocus() : model.restFocus() } label: { Text(t.phase == .rest ? "Focus again" : "Break, \(t.restMinutes) minutes").frame(maxWidth: .infinity, minHeight: 40).foregroundStyle(look.onAccent) }.buttonStyle(.borderedProminent)
            HStack(spacing: 10) {
                if t.phase == .work, let e = entry(t), !e.isDone { Button { model.setDone(e.id, true); model.stopFocus() } label: { Label("Mark done", systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: 34) } }
                Button { model.stopFocus() } label: { Text("Finish").frame(maxWidth: .infinity, minHeight: 34) }.accessibilityIdentifier("focus-finish")
            }
            .buttonStyle(.bordered)
        } else {
            Text(Self.clock(left)).font(.system(size: 76, weight: .semibold, design: look.design)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText(countsDown: true)).opacity(t.isPaused ? 0.5 : 1)
                .accessibilityLabel("\(Self.clock(left)) left\(t.isPaused ? ", paused" : "")").accessibilityIdentifier("focus-left")
            Capsule().fill(look.line).frame(height: 5).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(t.colorHex.isEmpty ? look.accent : look.course(t.colorHex)).frame(width: max(5, g.size.width * t.elapsed(now) / max(1, t.length))) } }.accessibilityHidden(true)
            HStack(spacing: 10) {
                Button { t.isPaused ? model.resumeFocus() : model.pauseFocus() } label: { Label(t.isPaused ? "Resume" : "Pause", systemImage: t.isPaused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity, minHeight: 40) }.buttonStyle(.bordered).accessibilityIdentifier("focus-pause")
                Button { model.addToFocus(5) } label: { Text("+5").monospacedDigit().frame(minWidth: 40, minHeight: 40) }.buttonStyle(.bordered).accessibilityLabel("Add 5 minutes")
                Button { model.stopFocus() } label: { Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 40) }.buttonStyle(.bordered).accessibilityIdentifier("focus-stop")
            }
        }
    }
    private func entry(_ t: FocusTimer) -> WorkEntry? { t.target.flatMap { model.entry(Self.ref($0)) } }
    static func ref(_ t: FocusTimer.Target) -> WorkEntry.Ref { switch t { case .assignment(let i): .assignment(i); case .task(let i): .task(i) } }
    static func target(_ r: WorkEntry.Ref) -> FocusTimer.Target { switch r { case .assignment(let i): .assignment(i); case .task(let i): .task(i) } }
    static func clock(_ s: Int) -> String { let s = max(0, s); return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
}

/// The timer while you are elsewhere in the app.
struct FocusBar: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        if let t = model.focus {
            TimelineView(.periodic(from: .now, by: 1)) { at in
                let over = t.isOver(at.date)
                HStack(spacing: 10) {
                    Button { model.focusOn(nil) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: t.phase == .rest ? "cup.and.saucer.fill" : "timer").foregroundStyle(t.colorHex.isEmpty ? look.accent : look.course(t.colorHex))
                            Text(t.phase == .rest ? "Break" : t.title.isEmpty ? "Focus" : t.title).lineLimit(1)
                            Spacer(minLength: 6)
                            Text(over ? "Time is up" : FocusScreen.clock(Int(t.left(at.date).rounded(.up)))).monospacedDigit().fontWeight(.semibold).opacity(t.isPaused ? 0.5 : 1)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("focus-bar")
                    if !over { Button { t.isPaused ? model.resumeFocus() : model.pauseFocus() } label: { Image(systemName: t.isPaused ? "play.fill" : "pause.fill").frame(width: 44, height: 44) }.accessibilityLabel(t.isPaused ? "Resume" : "Pause") }
                }
                .buttonStyle(.plain).font(.subheadline).foregroundStyle(look.ink).padding(.leading, 16).padding(.trailing, over ? 16 : 6)
                .background(look.raised, in: Capsule()).overlay { Capsule().strokeBorder(look.line) }.padding(.horizontal, 16).padding(.vertical, 6).background(look.ground)
                .onChange(of: over) { _, o in if o { model.settleFocus() } }
            }
        }
    }
}
