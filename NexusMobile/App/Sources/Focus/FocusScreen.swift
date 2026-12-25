import SwiftUI
import NexusCore
import NexusArt

/// One thing and one length of time. A moving scene behind it is there for whoever turns it on.
struct FocusScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var height
    @AppStorage("focusMinutes") private var minutes = 25
    @AppStorage("focusMoves") private var moves = false
    @AppStorage("focusScene") private var scene = "rainy-sill"
    @State private var target: FocusTimer.Target?
    private static let scenes = ["rainy-sill", "hearth", "northern-lake", "lily-pond", "cloud-sea", "event-horizon", "moon-village", "hanami", "neon-alley", "zen-garden", "snow-globe", "open-sea"]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { at in
            let t = model.focus, wide = height == .compact, big = type.isAccessibilitySize
            let stack = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            stack {
                if moves { picture.frame(maxWidth: .infinity, maxHeight: big ? 150 : .infinity).ignoresSafeArea() }
                ScrollView { VStack(spacing: 20) { if let t { running(t, at.date) } else { choosing } }.padding(24).padding(.top, moves ? 0 : 44).frame(maxWidth: 440).frame(maxWidth: .infinity) }
                    .scrollBounceBehavior(.basedOnSize).fixedSize(horizontal: false, vertical: moves && !big && !wide)
            }
        }
        .background(look.ground.ignoresSafeArea())
        .foregroundStyle(look.ink).fontDesign(look.design).tint(look.accent)
        .overlay(alignment: .topLeading) { Button { dismiss() } label: { round("xmark") }.buttonStyle(.plain).accessibilityLabel("Close").accessibilityIdentifier("focus-close").padding(14) }
        .overlay(alignment: .topTrailing) { options.padding(14) }
        .presentationDetents(moves || type.isAccessibilitySize ? [.large] : [.height(400)]).presentationBackground(look.ground)
        .onAppear { target = model.focusWish?.target; if let m = model.focusWish?.minutes { minutes = m }; model.settleFocus() }
        .sensoryFeedback(.impact, trigger: model.focus?.phase).sensoryFeedback(.impact, trigger: model.focus?.isPaused)
    }
    private var picture: some View {
        ZStack { if let a = ArtLibrary.find("art-" + scene) { ArtPicture(a, plays: model.focus?.isPaused != true).id(scene).transition(.opacity) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .overlay(alignment: .bottom) { LinearGradient(colors: [look.ground.opacity(0), look.ground], startPoint: .top, endPoint: .bottom).frame(height: 90) }
    }
    private var options: some View {
        Menu {
            if let t = model.focus, !t.isOver(Date()) { Button("Add 5 Minutes", systemImage: "plus") { model.addToFocus(5) } }
            Toggle("Moving Background", systemImage: "photo", isOn: $moves)
            if moves { Picker("Scene", systemImage: "photo.on.rectangle.angled", selection: $scene) { ForEach(Self.scenes, id: \.self) { s in Text(ArtLibrary.find("art-" + s)?.title ?? s).tag(s) } }.pickerStyle(.menu) }
        } label: { round("ellipsis") }
            .buttonStyle(.plain).accessibilityLabel("Timer options").accessibilityIdentifier("focus-options")
    }
    private func round(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(moves ? .white : look.ink).frame(width: 44, height: 44)
            .background(moves ? AnyShapeStyle(.black.opacity(0.42)) : AnyShapeStyle(look.panel), in: Circle()).contentShape(Circle())
    }
    /// The same clock before, during and after, so nothing jumps when it starts.
    private func clock(_ s: String) -> some View {
        Text(s).font(.system(size: 76, weight: .light, design: look.design)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText(countsDown: true))
    }

    // MARK: Before

    @ViewBuilder private var choosing: some View {
        let e = target.flatMap { t in model.work.first { $0.id == Self.ref(t) } }, soon = model.work.filter { !$0.isDone && !$0.isSettled }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.prefix(8)
        Menu {
            Button("No Task") { target = nil }
            ForEach(Array(soon)) { w in Button { target = Self.target(w.id) } label: { Text(w.title); if !w.courseName.isEmpty { Text(w.courseName) } } }
        } label: {
            HStack(spacing: 6) { Text(e?.title ?? "Focus").font(.headline).lineLimit(2).multilineTextAlignment(.center); Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(look.quiet) }
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Focus on \(e?.title ?? "anything")").accessibilityIdentifier("focus-target")
        clock("\(minutes):00").accessibilityHidden(true)
        HStack(spacing: 4) {
            ForEach(FocusTimer.lengths, id: \.self) { m in
                Button { withAnimation(.snappy(duration: 0.18)) { minutes = m } } label: { Text("\(m)").font(.subheadline.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(minutes == m ? look.ink : look.quiet).background { if minutes == m { Capsule().fill(look.panel) } }.contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("\(m) minutes").accessibilityAddTraits(minutes == m ? .isSelected : []).accessibilityIdentifier("focus-\(m)")
            }
        }
        Button { model.startFocus(target, minutes: minutes) } label: { wideLabel("Start") }.buttonStyle(.borderedProminent).accessibilityLabel("Start \(minutes) minutes").accessibilityIdentifier("focus-start")
    }
    private func wideLabel(_ s: String) -> some View { Text(s).fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 36).foregroundStyle(look.onAccent) }

    // MARK: While it runs, and after

    @ViewBuilder private func running(_ t: FocusTimer, _ now: Date) -> some View {
        let over = t.isOver(now), left = Self.clock(Int(t.left(now).rounded(.up)))
        Text(t.phase == .rest ? "Break" : t.title.isEmpty ? "Focus" : t.title).font(.headline).lineLimit(2).multilineTextAlignment(.center).frame(minHeight: 44)
        if over {
            Text(t.phase == .rest ? "Break over" : "Time is up").font(.system(.largeTitle, weight: .bold)).accessibilityIdentifier("focus-over")
            Button { t.phase == .rest ? model.againFocus() : model.restFocus() } label: { wideLabel(t.phase == .rest ? "Focus again" : "Break, \(t.restMinutes) minutes") }.buttonStyle(.borderedProminent)
            HStack(spacing: 10) {
                if t.phase == .work, let e = entry(t), !e.isDone { Button { model.setDone(e.id, true); model.stopFocus() } label: { Label("Mark done", systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: 34) } }
                Button { model.stopFocus() } label: { Text("Finish").frame(maxWidth: .infinity, minHeight: 34) }.accessibilityIdentifier("focus-finish")
            }
            .buttonStyle(.bordered)
        } else {
            clock(left).opacity(t.isPaused ? 0.5 : 1).accessibilityLabel("\(left) left\(t.isPaused ? ", paused" : "")").accessibilityIdentifier("focus-left")
            Capsule().fill(look.line).frame(height: 4).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(t.colorHex.isEmpty ? look.accent : look.course(t.colorHex)).frame(width: max(4, g.size.width * t.elapsed(now) / max(1, t.length))) } }.padding(.vertical, 20).accessibilityHidden(true)
            HStack(spacing: 10) {
                Button { t.isPaused ? model.resumeFocus() : model.pauseFocus() } label: { wideLabel(t.isPaused ? "Resume" : "Pause") }.buttonStyle(.borderedProminent).accessibilityIdentifier("focus-pause")
                Button { model.stopFocus() } label: { Text("Stop").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 36) }.buttonStyle(.bordered).accessibilityIdentifier("focus-stop")
            }
        }
    }
    private func entry(_ t: FocusTimer) -> WorkEntry? { t.target.flatMap { model.entry(Self.ref($0)) } }
    static func ref(_ t: FocusTimer.Target) -> WorkEntry.Ref { switch t { case .assignment(let i): .assignment(i); case .task(let i): .task(i) } }
    static func target(_ r: WorkEntry.Ref) -> FocusTimer.Target { switch r { case .assignment(let i): .assignment(i); case .task(let i): .task(i) } }
    static func clock(_ s: Int) -> String { FocusTimer.clock(Double(s)) }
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
