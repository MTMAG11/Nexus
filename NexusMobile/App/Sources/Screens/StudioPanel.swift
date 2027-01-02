import SwiftUI
import NexusCore
import NexusArt

/// Customizing with the real page in view: under it on an iPhone, beside it on an iPad. Everything that is pressed is worn at once and kept with Done.
struct StudioPanel: View {
    enum Subject: String, CaseIterable { case themes = "Themes", today = "Today", covers = "Covers", colors = "Colors", background = "Background", text = "Text", motion = "Motion"
        var icon: String { switch self { case .themes: "paintbrush.pointed"; case .colors: "paintpalette"; case .covers: "photo"; case .background: "photo.on.rectangle"; case .text: "textformat.size"; case .today: "sun.max"; case .motion: "sparkles" } } }
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.horizontalSizeClass) private var width
    @State private var subject = Subject.themes
    @State private var size = PresentationDetent.height(372)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Button("Cancel") { model.closeStudio(keep: false) }.foregroundStyle(look.quiet).frame(minHeight: 44).accessibilityIdentifier("studio-cancel")
                Spacer()
                step("arrow.uturn.backward", "Undo", model.studio?.past.isEmpty != false) { model.studio?.undo() }
                step("arrow.uturn.forward", "Redo", model.studio?.future.isEmpty != false) { model.studio?.redo() }
                // Held, the page shows what it was.
                let changed = model.studio?.hasChanged == true
                Image(systemName: "circle.lefthalf.filled").frame(width: 44, height: 44).contentShape(Rectangle()).opacity(changed ? 1 : 0.3)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if changed, model.studio?.comparing == false { model.studio?.comparing = true } }.onEnded { _ in model.studio?.comparing = false })
                    .accessibilityElement().accessibilityLabel("Compare with before").accessibilityAddTraits(.isButton).accessibilityAction { model.studio?.comparing.toggle() }.accessibilityIdentifier("studio-compare")
                Spacer()
                Button { withAnimation(.snappy) { model.closeStudio(keep: true) } } label: { Text("Done").font(.headline).foregroundStyle(look.onAccent).padding(.horizontal, 18).frame(minHeight: 36).background(look.accent, in: Capsule()).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("studio-done")
            }.padding(.horizontal, 18).padding(.top, 14)
            ScrollView(.horizontal) { HStack(spacing: 2) {
                ForEach(Subject.allCases, id: \.self) { s in
                    let on = s == subject
                    Button { withAnimation(.snappy(duration: 0.2)) { subject = s } } label: {
                        VStack(spacing: 4) { Image(systemName: s.icon).font(.system(size: 17, weight: .medium)).frame(height: 21); Text(s.rawValue).font(.caption2.weight(.medium)).lineLimit(1).fixedSize() }
                            .foregroundStyle(on ? look.accent : look.quiet).padding(.horizontal, 4).frame(minWidth: 62, minHeight: 50).background(on ? look.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("studio-\(s.rawValue)")
                }
            }.padding(.horizontal, 12) }.scrollIndicators(.hidden).padding(.top, 6).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            let tall = width == .regular || size == .large
            Group {
                switch subject {
                case .themes: StudioThemes(tall: tall)
                case .colors: StudioColors()
                case .covers: StudioCovers(tall: tall)
                case .background: StudioBackground(tall: tall)
                case .text: StudioText()
                case .today: StudioToday()
                case .motion: StudioMotion()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(look.ink).background(look.panel.ignoresSafeArea())
        .presentationDetents([.height(372), .large], selection: $size).presentationBackgroundInteraction(.enabled(upThrough: .height(372))).presentationDragIndicator(.visible).presentationCornerRadius(26).interactiveDismissDisabled()
        .onChange(of: model.studio == nil) { subject = .themes; size = .height(372) }
        .inspectorColumnWidth(min: 340, ideal: 380, max: 440)
    }
    private func step(_ icon: String, _ name: String, _ off: Bool, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: icon).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(look.ink).opacity(off ? 0.3 : 1).disabled(off).accessibilityLabel(name) }
}

/// Tiles in one row under the page, or a grid where there is height for it.
private struct Shelf<V: View>: View {
    var tall: Bool, width: CGFloat, rows = 1
    @ViewBuilder var content: V
    var body: some View {
        if tall { ScrollView { LazyVGrid(columns: [GridItem(.adaptive(minimum: width, maximum: width * 1.5), spacing: 12)], spacing: 16) { content }.padding(.horizontal, 18).padding(.vertical, 12) } }
        else { ScrollView(.horizontal) { LazyHGrid(rows: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: rows), alignment: .top, spacing: 12) { content }.padding(.horizontal, 18).fixedSize(horizontal: false, vertical: true) }.scrollIndicators(.hidden).padding(.top, 12) }
    }
}

private struct StudioThemes: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.systemIsDark) private var systemIsDark
    @State private var which: String? = nil
    @State private var query = ""
    var tall: Bool
    var body: some View {
        let d = model.studio?.draft.look ?? LookState(), worn = d.theme ?? "system"
        let made = ArtLibrary.themes(tall ? query : "", dark: which == "dark" ? true : which == "light" ? false : nil).map(\.id), own = model.data.presets.filter { $0.deletedAt == nil }.map(\.presetID)
        let list = which == "starred" ? made.filter { model.isStarred("theme:" + $0) } : which == "mine" ? own : which == nil ? (query.isEmpty || !tall ? ["system"] + own : []) + made : made
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) { HStack(spacing: 7) {
                Button { if let t = made.filter({ $0 != worn }).randomElement() { withAnimation(.easeInOut(duration: 0.2)) { model.studio?.adjust { $0.look.theme = t; $0.look.accent = nil } } } } label: { Image(systemName: "shuffle").font(.subheadline.weight(.medium)).padding(.horizontal, 13).frame(minHeight: 32).background(look.raised, in: Capsule()) }.buttonStyle(.plain).accessibilityLabel("Surprise me").accessibilityIdentifier("studio-surprise")
                ForEach([(String?.none, "All"), ("light", "Light"), ("dark", "Dark"), ("starred", "Favorites")] + (own.isEmpty ? [] : [("mine", "Mine")]), id: \.1) { k, n in
                let on = which == k
                Button { which = k } label: { Text(n).font(.subheadline.weight(.medium)).foregroundStyle(on ? look.panel : look.ink).padding(.horizontal, 13).frame(minHeight: 32).background(on ? look.ink : look.raised, in: Capsule()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.top, 10)
            if tall { StudioSearch(text: $query, prompt: "Space, cozy, dark…") }
            if list.isEmpty { EmptyNote(symbol: "star", title: "No favorites yet", text: "Hold a theme to star it.") }
            Shelf(tall: tall, width: 104) {
                ForEach(list, id: \.self) { id in
                    let spec = model.theme(id, dark: systemIsDark), on = worn == id, star = model.isStarred("theme:" + id)
                    Button { withAnimation(.easeInOut(duration: 0.2)) { model.studio?.adjust { $0.look.theme = id; if spec.art != nil { $0.look.accent = nil } } } } label: {
                        VStack(spacing: 6) {
                            PhonePage(spec: spec).frame(height: 138).frame(minWidth: 104).clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(on ? look.accent : look.line, lineWidth: on ? 3 : 1) }
                            HStack(spacing: 3) { if star { Image(systemName: "star.fill").foregroundStyle(look.warning) }; Text(model.themeName(id)).lineLimit(1) }.font(.caption.weight(on ? .semibold : .regular)).frame(maxWidth: tall ? .infinity : 104)
                        }.contentShape(Rectangle())
                    }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(model.themeName(id)).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("try-\(id)")
                        .contextMenu { if id != "system" { Button(star ? "Remove the star" : "Star", systemImage: star ? "star.slash" : "star") { model.star("theme:" + id) } } }
                }
            }
        }
    }
}
/// A theme seen as the phone it makes.
private struct PhonePage: View {
    var spec: ThemeSpec
    var body: some View {
        let t = Look(spec), all = Worlds.pictures(Worlds.familyOf(spec)), art = all.contains(spec.id) ? [spec.id] + all.filter { $0 != spec.id } : all, r = min(7, t.corner * 0.4)
        VStack(alignment: .leading, spacing: 6) {
            Text("Today").font(TypeFaces.font(t.face, size: 12, weight: t.faceWeight) ?? .system(size: 12, weight: .bold, design: t.design)).fontDesign(nil).foregroundStyle(t.ink)
            ForEach(0..<2, id: \.self) { i in
                VStack(spacing: 0) { if let a = ArtLibrary.find(ArtItem.id(art[i % art.count])) { ArtPicture(a) } else { t.raised }; HStack { Capsule().fill(t.ink.opacity(0.6)).frame(width: 30, height: 3); Spacer(minLength: 0) }.padding(5).background(t.panel) }
                    .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)).overlay { RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(t.line, lineWidth: 0.5) }
            }
            HStack(spacing: 4) { Circle().strokeBorder(t.accent, lineWidth: 1.5).frame(width: 8, height: 8); Capsule().fill(t.quiet.opacity(0.7)).frame(width: 34, height: 3); Spacer(minLength: 0); Capsule().fill(t.accent).frame(width: 16, height: 7) }
        }.padding(9).background(t.ground)
    }
}

private struct StudioColors: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    private static let some = ["#5550d6", "#2563eb", "#0e7490", "#0f766e", "#2f7d5b", "#8a6d00", "#c2410c", "#be123c", "#be185d", "#7e22ce", "#475569", "#111111"]
    var body: some View {
        let now = model.studio?.draft.look.accent
        ScrollView { VStack(alignment: .leading, spacing: 16) {
            Text("Accent, for buttons and for where you are").font(.subheadline).foregroundStyle(look.quiet)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                ForEach(Self.some, id: \.self) { h in Button { model.studio?.adjust { $0.look.accent = h } } label: { Circle().fill(Color(hex: h)).frame(width: 40, height: 40).overlay { if now == h { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) } }.overlay { Circle().strokeBorder(look.line) } }.buttonStyle(Press()).accessibilityLabel("Accent \(h)").accessibilityAddTraits(now == h ? .isSelected : []) }
            }
            ColorPicker("Any color", selection: Binding { look.accent } set: { c in model.studio?.adjust { $0.look.accent = UIColor(c).hex } }, supportsOpacity: false)
            if now != nil { Button("Use the theme’s") { model.studio?.adjust { $0.look.accent = nil } }.foregroundStyle(look.accent).frame(minHeight: 44) }
        }.padding(18) }
    }
}

private struct StudioCovers: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var chosen: UUID?
    @State private var query = ""
    var tall: Bool
    var body: some View {
        if let first = model.courses.first {
            let c = model.courses.first { $0.id == chosen } ?? first, worn = model.dressed(c), own = model.data.hasOwnCover(worn) ? worn.cover : nil
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(model.courses) { x in
                    let on = x.id == c.id
                    Button { chosen = x.id } label: { VStack(spacing: 4) { CourseArt(course: x).frame(width: 84, height: 40).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 2.5) }; Text(x.nickname ?? x.name).font(.caption2.weight(on ? .semibold : .regular)).lineLimit(1).frame(width: 84) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.top, 10)
                if tall { StudioSearch(text: $query, prompt: "Rain, flowers, city…") }
                Shelf(tall: tall, width: 138, rows: 2) {
                    if own != nil { Button { model.studio?.adjust { $0.covers[c.id] = .init(ref: "") } } label: { VStack(spacing: 5) { Image(systemName: "arrow.uturn.backward"); Text("The theme’s").font(.caption) }.frame(width: 138, height: 66).background(look.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous)) }.buttonStyle(Press()) }
                    if query.isEmpty || !tall { ForEach(model.data.preferences.pictures ?? []) { p in
                        let mine: Course = { var x = Course(name: p.name, colorHex: c.colorHex); x.cover = "asset:" + p.id; return x }(), on = own == "asset:" + p.id
                        Button { model.studio?.adjust { $0.covers[c.id] = .init(ref: "asset:" + p.id) } } label: { CourseArt(course: mine).frame(width: 138, height: 66).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 3) }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(p.name)
                    } }
                    ForEach(ArtLibrary.search(tall ? query : "")) { a in
                        let on = own == "lib:" + a.id
                        Button { model.studio?.adjust { $0.covers[c.id] = .init(ref: "lib:" + a.id) } } label: { ArtPicture(a).frame(width: 138, height: 66).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 3) }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(a.title).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        } else { EmptyNote(symbol: "books.vertical", title: "No courses yet", text: "They come once Schoology has been read.") }
    }
}

private struct StudioSearch: View {
    @Environment(\.look) private var look
    @Binding var text: String; var prompt: String
    var body: some View { HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(look.quiet); TextField("Search", text: $text, prompt: Text(prompt)).autocorrectionDisabled() }.font(.subheadline).padding(.horizontal, 12).frame(minHeight: 38).background(look.raised, in: Capsule()).padding(.horizontal, 18).padding(.top, 10) }
}

/// The picture behind the pages: none, or any of the artwork, as strong as the student likes.
private struct StudioBackground: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var query = ""
    var tall: Bool
    private func set(_ change: (inout [String: JSONValue]) -> Void) {
        let id = look.id
        model.studio?.adjust { d in
            var tw: [String: JSONValue] = [:], b: [String: JSONValue] = [:]
            if case .object(let o)? = d.look.tweaks[id] { tw = o }; if case .object(let o)? = tw["background"] { b = o }
            change(&b); tw["background"] = .object(b); d.look.tweaks[id] = .object(tw)
        }
    }
    var body: some View {
        let b = look.spec.background, strong = look.dark ? 0.25 : 0.16
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "circle.dotted").foregroundStyle(look.quiet); Slider(value: Binding { b.enabled ? b.opacity : 0 } set: { v in set { $0["enabled"] = .bool(v > 0.03); $0["opacity"] = .number((max(0.05, v) * 50).rounded() / 50) } }, in: 0...0.7).accessibilityLabel("How strong").disabled(!b.enabled); Image(systemName: "circle.fill").foregroundStyle(look.quiet)
            }.opacity(b.enabled ? 1 : 0.4).padding(.horizontal, 18).padding(.top, 12)
            if tall { StudioSearch(text: $query, prompt: "Rain, flowers, city…") }
            Shelf(tall: tall, width: 138, rows: 2) {
                tile("None", on: !b.enabled) { set { $0["enabled"] = .bool(false) } } picture: { ZStack { look.raised; Text("None").font(.caption) } }.accessibilityIdentifier("back-none")
                ForEach(ArtLibrary.search(tall ? query : "")) { a in
                    tile(a.title, on: b.enabled && b.media == a.id) { set { x in x["enabled"] = .bool(true); x["kind"] = .string("library"); x["media"] = .string(a.id); x["opacity"] = .number(b.enabled ? b.opacity : strong) } } picture: { ArtPicture(a) }.accessibilityIdentifier("back-\(a.id)")
                }
            }
        }
    }
    private func tile(_ name: String, on: Bool, _ go: @escaping () -> Void, @ViewBuilder picture: () -> some View) -> some View {
        Button(action: go) { picture().frame(width: 138, height: 62).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 3) }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct StudioText: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let l = model.studio?.draft.look ?? LookState()
        VStack(alignment: .leading, spacing: 10) {
            Text("Text size").font(.subheadline).foregroundStyle(look.quiet)
            HStack(spacing: 12) { Text("A").font(.system(size: 13)); Slider(value: Binding { l.fontScale ?? 1 } set: { v in let v = (v * 20).rounded() / 20; model.studio?.adjust { $0.look.fontScale = abs(v - 1) < 0.02 ? nil : v } }, in: 0.85...1.3, step: 0.05).accessibilityLabel("Text size").accessibilityIdentifier("text-size"); Text("A").font(.system(size: 22)) }
            Text("Spacing").font(.subheadline).foregroundStyle(look.quiet).padding(.top, 6)
            Picker("Spacing", selection: Binding { l.density ?? "comfortable" } set: { v in model.studio?.adjust { $0.look.density = v == "comfortable" ? nil : v } }) { Text("Compact").tag("compact"); Text("Normal").tag("comfortable"); Text("Roomy").tag("spacious") }.pickerStyle(.segmented)
        }.padding(.horizontal, 18).padding(.top, 14)
    }
}

/// Today's parts: shown or not, in the order they are dragged to, and how the progress is drawn.
private struct StudioToday: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let p = model.homePreferences, order = HomeBlock.order(p)
        List {
            Section {
                ForEach(order) { b in
                    HStack {
                        Text(b.title)
                        Spacer()
                        if b.section != nil { Toggle(b.title, isOn: Binding { b.isShown(p) } set: { on in withAnimation(.snappy) { model.arrange { b.show(on, in: &$0) } } }).labelsHidden().accessibilityIdentifier("show-\(b.rawValue)") }
                    }
                    .accessibilityAction(named: "Move up") { move(b, -1, order) }.accessibilityAction(named: "Move down") { move(b, 1, order) }
                }
                .onMove { from, to in var l = order; l.move(fromOffsets: from, toOffset: to); withAnimation(.snappy) { model.arrange { HomeBlock.arrange(l, in: &$0) } } }
            }.listRowBackground(look.panel).listRowSeparatorTint(look.line)
            Section {
                HStack { Text("Progress as"); Spacer(minLength: 16); Picker("Progress", selection: Binding { ProgressLook.of(p) } set: { k in withAnimation(.snappy) { model.arrange { $0.progressKind = k == .rings ? nil : k.rawValue } } }) { ForEach(ProgressLook.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).frame(maxWidth: 220) }.accessibilityIdentifier("progress-kind")
            }.listRowBackground(look.panel).listRowSeparatorTint(look.line)
            Section("In the to-do list") {
                ForEach(TodoPart.allCases) { t in HStack { Text(t.title); Spacer(); Toggle(t.title, isOn: Binding { t.isShown(p) } set: { on in withAnimation(.snappy) { model.arrange { t.show(on, in: &$0) } } }).labelsHidden().accessibilityIdentifier("show-\(t.rawValue)") } }
            }.listRowBackground(look.panel).listRowSeparatorTint(look.line)
            Section {
                if model.hasSide { HStack { Text("Everything in one column"); Spacer(); Toggle("Everything in one column", isOn: Binding { p.dashboardOneColumn == true } set: { on in withAnimation(.snappy) { model.arrange { $0.dashboardOneColumn = on ? true : nil } } }).labelsHidden().accessibilityIdentifier("one-column") } }
                Button("Back to the usual layout") { withAnimation(.snappy) { model.arrange { DashboardLayout.reset(&$0); $0.progressKind = nil } } }.foregroundStyle(look.accent).accessibilityIdentifier("usual-layout")
            }.listRowBackground(look.panel).listRowSeparatorTint(look.line)
        }
        .listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, .constant(.active)).environment(\.defaultMinListRowHeight, 46)
    }
    private func move(_ b: HomeBlock, _ by: Int, _ order: [HomeBlock]) { guard let i = order.firstIndex(of: b) else { return }; model.arrange { HomeBlock.move(b, to: i + by, in: &$0) } }
}
private struct StudioMotion: View {
    @Environment(\.look) private var look
    @AppStorage("movingCovers") private var moving = true
    @AppStorage("confetti") private var confetti = true
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Course pictures move", isOn: $moving).frame(minHeight: 46); Toggle("Confetti when you finish something", isOn: $confetti).frame(minHeight: 46)
            Text("Both rest in Low Power Mode and with Reduce Motion.").font(.footnote).foregroundStyle(look.quiet).padding(.top, 4)
        }.padding(.horizontal, 18).padding(.top, 10)
    }
}
