import SwiftUI
import NexusArt
import NexusCore

/// One thing, one length of time, and something good to look at: a small window that can stay over the others.
struct FocusView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @AppStorage("focusMinutes") private var minutes = 25
    @AppStorage("focusScene") private var scene = "rainy-sill"
    @AppStorage("focusOnTop") private var onTop = false
    @State private var target: FocusTimer.Target?
    static let scenes = ["rainy-sill", "hearth", "northern-lake", "lily-pond", "cloud-sea", "event-horizon", "moon-village", "hanami", "neon-alley", "zen-garden", "snow-globe", "open-sea"]

    var body: some View {
        VStack(spacing: 0) {
            ZStack { if let a = ArtLibrary.find("art-" + scene) { ArtPicture(a, plays: model.focus?.isPaused != true && AppActivity.shared.active).id(scene).transition(.opacity) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                .overlay(alignment: .bottom) { LinearGradient(colors: [desk.bg.opacity(0), desk.bg], startPoint: .top, endPoint: .bottom).frame(height: 60) }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 8) {
                        round(onTop ? "pin.fill" : "pin", onTop ? "Stop keeping on top" : "Keep on top") { onTop.toggle() }
                        round("photo.on.rectangle.angled", "Another scene") { withAnimation(.easeInOut(duration: 0.6)) { scene = Self.scenes[((Self.scenes.firstIndex(of: scene) ?? 0) + 1) % Self.scenes.count] } }
                    }
                    .padding(12)
                }
            TimelineView(.periodic(from: .now, by: 1)) { at in
                VStack(spacing: 14) { if let t = model.focus { running(t, at.date) } else { choosing } }
                    .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 22)
                    .onChange(of: model.focus?.isOver(at.date) == true) { _, over in if over { model.settleFocus() } }
            }
        }
        .background(desk.bg).foregroundStyle(desk.text)
        .ignoresSafeArea()
        .frame(minWidth: 320, idealWidth: 360, minHeight: 440, idealHeight: 520)
        .background(WindowLevel(floats: onTop))
        .onAppear { wish(); model.settleFocus() }.onChange(of: model.focusRequests) { wish() }
    }
    private func wish() { target = model.focusWish?.target; if let m = model.focusWish?.minutes { minutes = m } }
    private func round(_ symbol: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(width: 28, height: 28).background(.black.opacity(0.42), in: Circle()) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    private func filled(_ on: Bool) -> some ShapeStyle { on ? AnyShapeStyle(desk.accent) : AnyShapeStyle(desk.surface2) }
    private var onAccent: Color { Color.isLight(hex: desk.spec.color("accent")) ? .black : .white }

    @ViewBuilder private var choosing: some View {
        let work = WorkList.items(model.data, now: model.now, calendar: model.schoolCalendar), e = target.flatMap { t in work.first { Self.target($0.id) == t } }
        let soon = work.filter { !$0.isDone && !$0.isSettled }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.prefix(10)
        Menu {
            Button("Anything") { target = nil }; Divider()
            ForEach(Array(soon)) { w in Button(w.courseName.isEmpty ? w.title : "\(w.title) · \(w.courseName)") { target = Self.target(w.id) } }
        } label: { Text(e?.title ?? "Anything").font(desk.font(15, .semibold, heading: true)).lineLimit(1) }
            .menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 260).accessibilityLabel("Focus on \(e?.title ?? "anything")")
        HStack(spacing: 6) {
            ForEach(FocusTimer.lengths, id: \.self) { m in
                Button { minutes = m } label: { Text("\(m)").font(desk.font(14, .semibold)).monospacedDigit().foregroundStyle(minutes == m ? onAccent : desk.text).frame(maxWidth: .infinity, minHeight: 38).background(filled(minutes == m), in: RoundedRectangle(cornerRadius: min(12, desk.radius), style: .continuous)).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("\(m) minutes").accessibilityAddTraits(minutes == m ? .isSelected : [])
            }
        }
        Button { model.startFocus(target, minutes: minutes) } label: { Text("Start \(minutes) minutes").frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        let today = FocusTimer.worked(on: model.now, in: model.data, calendar: .current)
        if today > 0 { Text("\(Workload.hours(today)) today").font(desk.font(12)).foregroundStyle(desk.muted) }
    }

    @ViewBuilder private func running(_ t: FocusTimer, _ now: Date) -> some View {
        VStack(spacing: 2) {
            Text(t.phase == .rest ? "Break" : t.title.isEmpty ? "Focus" : t.title).font(desk.font(15, .semibold, heading: true)).lineLimit(2).multilineTextAlignment(.center)
            if t.phase == .work, !t.course.isEmpty { Text(t.course).font(desk.font(12)).foregroundStyle(desk.muted) }
        }
        if t.isOver(now) {
            Text(t.phase == .rest ? "Break over" : "Time is up").font(desk.font(28, .bold, heading: true))
            Button { t.phase == .rest ? model.againFocus() : model.restFocus() } label: { Text(t.phase == .rest ? "Focus again" : "Break, \(t.restMinutes) minutes").frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            HStack(spacing: 8) {
                if t.phase == .work, let w = t.target, !model.isDone(w) { Button { model.markDone(w); model.stopFocus() } label: { Label("Mark Done", systemImage: "checkmark").frame(maxWidth: .infinity) } }
                Button { model.stopFocus() } label: { Text("Finish").frame(maxWidth: .infinity) }
            }
            .controlSize(.large)
        } else {
            let left = FocusTimer.clock(t.left(now))
            Text(left).font(desk.figure(54)).minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText(countsDown: true)).opacity(t.isPaused ? 0.5 : 1).accessibilityLabel("\(left) left\(t.isPaused ? ", paused" : "")")
            Capsule().fill(desk.border).frame(height: 4).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(t.colorHex.isEmpty ? desk.accent : Color(hex: t.colorHex)).frame(width: max(4, g.size.width * t.elapsed(now) / max(1, t.length))) } }.accessibilityHidden(true)
            HStack(spacing: 8) {
                Button { model.pauseFocus() } label: { Label(t.isPaused ? "Resume" : "Pause", systemImage: t.isPaused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity) }.keyboardShortcut(.space, modifiers: [])
                Button("+5") { model.addToFocus(5) }.accessibilityLabel("Add 5 minutes")
                Button { model.stopFocus() } label: { Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity) }
            }
            .controlSize(.large)
        }
    }
    static func target(_ r: WorkEntry.Ref) -> FocusTimer.Target { switch r { case .assignment(let i): .assignment(i); case .task(let i): .task(i) } }
}

/// Keeps this window over the others, or not.
private struct WindowLevel: NSViewRepresentable {
    var floats: Bool
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ v: NSView, context: Context) { let f = floats; DispatchQueue.main.async { v.window?.level = f ? .floating : .normal } }
}

/// The timer while you are elsewhere in Desk: in the sidebar, and in the menu bar's window.
struct FocusLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var compact = false
    var body: some View {
        if let t = model.focus {
            TimelineView(.periodic(from: .now, by: 1)) { at in
                let over = t.isOver(at.date), left = over ? "Time is up" : FocusTimer.clock(t.left(at.date))
                HStack(spacing: 8) {
                    Button { model.focusOn(nil) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: t.phase == .rest ? "cup.and.saucer.fill" : "timer").foregroundStyle(t.colorHex.isEmpty ? desk.accent : Color(hex: t.colorHex)).frame(width: 22)
                            if !compact { Text(t.phase == .rest ? "Break" : t.title.isEmpty ? "Focus" : t.title).lineLimit(1); Spacer(minLength: 4); Text(left).monospacedDigit().fontWeight(.semibold).opacity(t.isPaused ? 0.5 : 1) }
                        }
                        .contentShape(Rectangle())
                    }
                    if !compact, !over { Button { model.pauseFocus() } label: { Image(systemName: t.isPaused ? "play.fill" : "pause.fill").frame(width: 20, height: 20).contentShape(Rectangle()) }.accessibilityLabel(t.isPaused ? "Resume" : "Pause") }
                }
                .buttonStyle(.plain).font(desk.nav(12)).help(compact ? left : t.title).accessibilityElement(children: .contain)
                .onChange(of: over) { _, o in if o { model.settleFocus() } }
            }
        }
    }
}
struct FocusCommand: View {
    @Environment(\.openWindow) private var openWindow
    var model: AppModel
    var body: some View { Button("Focus Timer") { model.focusWish = nil; openWindow(id: "focus") }.keyboardShortcut("f", modifiers: [.command, .shift]) }
}
