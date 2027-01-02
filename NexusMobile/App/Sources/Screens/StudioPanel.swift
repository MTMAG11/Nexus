import SwiftUI
import NexusCore
import NexusArt

/// Customizing with the real page in view: under it on an iPhone, beside it on an iPad. Everything that is pressed is worn at once and kept with Done.
struct StudioPanel: View {
    enum Subject: String, CaseIterable { case themes = "Themes", colors = "Colors", covers = "Covers", today = "Today", motion = "Motion"
        var icon: String { switch self { case .themes: "paintbrush.pointed"; case .colors: "paintpalette"; case .covers: "photo"; case .today: "sun.max"; case .motion: "sparkles" } } }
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
                Spacer()
                Button { withAnimation(.snappy) { model.closeStudio(keep: true) } } label: { Text("Done").font(.headline).foregroundStyle(look.onAccent).padding(.horizontal, 18).frame(minHeight: 36).background(look.accent, in: Capsule()).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("studio-done")
            }.padding(.horizontal, 18).padding(.top, 14)
            HStack(spacing: 4) {
                ForEach(Subject.allCases, id: \.self) { s in
                    let on = s == subject
                    Button { withAnimation(.snappy(duration: 0.2)) { subject = s } } label: {
                        VStack(spacing: 4) { Image(systemName: s.icon).font(.system(size: 17, weight: .medium)).frame(height: 21); Text(s.rawValue).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8) }
                            .foregroundStyle(on ? look.accent : look.quiet).frame(maxWidth: .infinity, minHeight: 50).background(on ? look.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("studio-\(s.rawValue)")
                }
            }.padding(.horizontal, 12).padding(.top, 6).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            let tall = width == .regular || size == .large
            Group {
                switch subject {
                case .themes: StudioThemes(tall: tall)
                case .colors: StudioColors()
                case .covers: StudioCovers(tall: tall)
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
    var tall: Bool
    var body: some View {
        let d = model.studio?.draft.look ?? LookState(), worn = d.theme ?? "system"
        let made = ArtLibrary.themes("", dark: which == "dark" ? true : which == "light" ? false : nil).map(\.id), own = model.data.presets.filter { $0.deletedAt == nil }.map(\.presetID)
        let list = which == "starred" ? made.filter { model.isStarred("theme:" + $0) } : which == "mine" ? own : which == nil ? ["system"] + own + made : made
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) { HStack(spacing: 7) { ForEach([(String?.none, "All"), ("light", "Light"), ("dark", "Dark"), ("starred", "Favorites")] + (own.isEmpty ? [] : [("mine", "Mine")]), id: \.1) { k, n in
                let on = which == k
                Button { which = k } label: { Text(n).font(.subheadline.weight(.medium)).foregroundStyle(on ? look.panel : look.ink).padding(.horizontal, 13).frame(minHeight: 32).background(on ? look.ink : look.raised, in: Capsule()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.top, 10)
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
    var tall: Bool
    var body: some View {
        if let first = model.courses.first {
            let c = model.courses.first { $0.id == chosen } ?? first, worn = model.dressed(c), own = model.data.hasOwnCover(worn) ? worn.cover : nil
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(model.courses) { x in
                    let on = x.id == c.id
                    Button { chosen = x.id } label: { VStack(spacing: 4) { CourseArt(course: x).frame(width: 84, height: 40).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 2.5) }; Text(x.nickname ?? x.name).font(.caption2.weight(on ? .semibold : .regular)).lineLimit(1).frame(width: 84) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                } }.padding(.horizontal, 18) }.scrollIndicators(.hidden).padding(.top, 10)
                Shelf(tall: tall, width: 138, rows: 2) {
                    if own != nil { Button { model.studio?.adjust { $0.covers[c.id] = .init(ref: "") } } label: { VStack(spacing: 5) { Image(systemName: "arrow.uturn.backward"); Text("The theme’s").font(.caption) }.frame(width: 138, height: 66).background(look.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous)) }.buttonStyle(Press()) }
                    ForEach(ArtLibrary.all) { a in
                        let on = own == "lib:" + a.id
                        Button { model.studio?.adjust { $0.covers[c.id] = .init(ref: "lib:" + a.id) } } label: { ArtPicture(a).frame(width: 138, height: 66).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(on ? look.accent : .clear, lineWidth: 3) }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(a.title).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        } else { EmptyNote(symbol: "books.vertical", title: "No courses yet", text: "They come once Schoology has been read.") }
    }
}

private struct StudioToday: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let away = DashboardLayout.hidden(model.homePreferences)
        ScrollView { VStack(spacing: 4) { ForEach([DashboardSection.classes, .courses, .comingUp, .progress]) { s in Toggle(s.title, isOn: Binding { !away.contains(s) } set: { on in withAnimation(.snappy) { model.hide(s, !on) } }).frame(minHeight: 46).accessibilityIdentifier("show-\(s.rawValue)") } }.padding(.horizontal, 18).padding(.top, 10) }
    }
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
