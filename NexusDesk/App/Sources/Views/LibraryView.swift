import SwiftUI
import UniformTypeIdentifiers
import NexusCore
import NexusArt

/// Themes, artwork and the student's own, to look through. A theme is worn by the whole app while it is tried; nothing is saved until Apply.
struct LibraryView: View {
    enum Part: String, CaseIterable { case themes = "Themes", artwork = "Artwork", icons = "Icons", mine = "My Library", others = "Community" }
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @AppStorage("libraryPart") private var part = Part.themes
    @State private var query = ""
    @State private var group: String?
    @State private var dark: Bool?
    @State private var stage: Piece?
    @State private var tuning = false
    @State private var importing = false
    @State private var problem: String?
    private let columns = [GridItem(.adaptive(minimum: 180), spacing: 16)]

    /// A picture that can go on a course: `lib:…` or `asset:…`.
    struct Piece: Identifiable, Hashable { var ref: String, title: String; var id: String { ref }; var item: ArtItem? { ArtLibrary.find(ref) }
        /// What a star is kept under: the library's own name for it, the same on every device.
        var star: String { item?.id ?? (ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : ref) } }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Picker("Library", selection: $part) { ForEach(Part.allCases.filter { $0 != .others || ServicePlace.service != nil }, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    if part != .others { TextField("Search", text: $query, prompt: Text(part == .artwork ? "Rain, flowers, city…" : part == .icons ? "Pixel, retro, moon…" : "Space, cozy, dark…")).textFieldStyle(.roundedBorder).frame(maxWidth: 260) }
                    Spacer()
                    if part != .others { Button { surprise() } label: { Label("Surprise Me", systemImage: "shuffle") }.labelStyle(.iconOnly).help("Surprise Me") }
                    Button { tuning = true } label: { Label("Fine-tune", systemImage: "slider.horizontal.3") }
                }
                if part == .themes || part == .artwork { chips }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            if part == .others { CommunityThemes(picture: { Sample(spec: $0) }) { t in do { var d = model.data; try d.take(t); model.edit { _ = try? $0.take(t) }; model.statusMessage = "Wearing “\(t.name)”. It is in My Library." } catch { model.errorMessage = error.localizedDescription } } } else { ScrollView {
                switch part {
                case .themes: grid(themes) { t in ThemeCell(id: t) }.padding(20)
                case .artwork: artwork.padding(20)
                case .icons: IconGallery(query: query).padding(20)
                case .mine: mine.padding(20)
                case .others: EmptyView()
                }
            } }
            if let t = model.tryingTheme { bar(t) }
        }
        .background(desk.bg).foregroundStyle(desk.text)
        .onAppear { if part == .others, ServicePlace.service == nil { part = .themes } }
        .onChange(of: query) { if !query.isEmpty, part == .mine { part = .artwork } }
        .sheet(item: $stage) { ArtStage(piece: $0).deskThemedSheet() }
        .sheet(isPresented: $tuning) { VStack(spacing: 0) { Form { AppearanceSettings() }.formStyle(.grouped); HStack { Spacer(); Button("Done") { tuning = false }.keyboardShortcut(.defaultAction) }.padding(14) }.frame(width: 560, height: 520) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { r in if case .success(let urls) = r { add(urls) } }
        .dropDestination(for: URL.self) { urls, _ in add(urls); return true }
    }

    private var themes: [String] {
        let plain = group == nil && dark == nil, own = plain ? model.data.presets.filter { $0.deletedAt == nil && ArtLibrary.matches($0.name, query) }.map(\.presetID) : []
        return (plain && ArtLibrary.matches("match the mac automatic system", query) ? ["system"] : []) + own + ArtLibrary.themes(query, collection: group == "starred" ? nil : group, dark: dark).map(\.id).filter { group != "starred" || model.isStarred("theme:" + $0) }
    }
    private func grid<T: Hashable, V: View>(_ list: [T], @ViewBuilder _ cell: @escaping (T) -> V) -> some View {
        Group { if list.isEmpty { empty } else { LazyVGrid(columns: columns, spacing: 18) { ForEach(list, id: \.self) { cell($0) } } } }
    }
    /// Style after style, to wander through; one style or what was searched for as one wall.
    @ViewBuilder private var artwork: some View {
        if group == nil, query.isEmpty {
            LazyVStack(alignment: .leading, spacing: 26) {
                ForEach(ArtLibrary.collections, id: \.id) { c in block(c.name) { wall(ArtLibrary.search("", collection: c.id)) } }
                block("Small scenes") { small(scenes) }
            }
        } else {
            let list = ArtLibrary.search(query, collection: group == "starred" ? nil : group).filter { group != "starred" || model.isStarred($0.id) }, few = [nil, "scenes", "starred"].contains(group) ? scenes : []
            if list.isEmpty, few.isEmpty { empty } else { VStack(alignment: .leading, spacing: 22) { if !list.isEmpty { wall(list) }; if !few.isEmpty { small(few) } } }
        }
    }
    private var scenes: [Piece] { CourseScenes.search(query).map { Piece(ref: $0.ref, title: $0.title) }.filter { group != "starred" || model.isStarred($0.star) } }
    private func small(_ list: [Piece]) -> some View { LazyVGrid(columns: columns, spacing: 18) { ForEach(list) { p in ArtCell(piece: p) { stage = $0 } } } }
    private var empty: some View { Text(group == "starred" && query.isEmpty ? "Star what you like and it is here." : "Nothing found. Try another word.").foregroundStyle(desk.muted).frame(maxWidth: .infinity, minHeight: 200) }
    private func wall(_ list: [ArtItem]) -> some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 18) { ForEach(list) { a in ArtCell(piece: .init(ref: "lib:" + a.id, title: a.title), height: 140) { stage = $0 } } } }
    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                chip("All", group == nil) { group = nil }
                chip("Favorites", group == "starred", symbol: "star.fill") { group = group == "starred" ? nil : "starred" }
                ForEach(ArtLibrary.collections, id: \.id) { c in chip(c.name, group == c.id) { group = group == c.id ? nil : c.id } }
                if part == .artwork { chip("Small scenes", group == "scenes") { group = group == "scenes" ? nil : "scenes" } }
                if part == .themes { chip("Plain", group == "nexus") { group = group == "nexus" ? nil : "nexus" }; Divider().frame(height: 18); chip("Light", dark == false) { dark = dark == false ? nil : false }; chip("Dark", dark == true) { dark = dark == true ? nil : true } }
            }
        }
        .scrollIndicators(.never)
        .onChange(of: part) { if part != .themes && group == "nexus" || part != .artwork && group == "scenes" { group = nil } }
    }
    private func chip(_ name: String, _ on: Bool, symbol: String? = nil, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { HStack(spacing: 5) { if let symbol { Image(systemName: symbol).font(.system(size: 10)) }; Text(name) }.font(.system(size: 12, weight: .medium)).foregroundStyle(on ? desk.bg : desk.text).padding(.horizontal, 12).padding(.vertical, 6).background(on ? desk.text : desk.surface, in: Capsule()).overlay { Capsule().strokeBorder(desk.border) }.contentShape(Capsule()) }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func surprise() {
        if part == .icons { if let i = AppIcons.search(query).filter({ $0 != model.deskIcon?.icon }).randomElement() { model.wear(icon: i.id == AppIcons.standard ? nil : DeskIcon(ref: "lib:" + i.id)) } }
        else if part == .artwork { if let a = (ArtLibrary.search(query, collection: group == "starred" ? nil : group).filter { group != "starred" || model.isStarred($0.id) }.map { Piece(ref: "lib:" + $0.id, title: $0.title) } + ([nil, "scenes", "starred"].contains(group) ? scenes : [])).filter({ group != "scenes" || $0.item == nil }).randomElement() { stage = a } }
        else { let l = part == .mine ? ArtLibrary.themes().map(\.id) : themes; model.tryingTheme = l.filter { $0 != "system" && $0 != model.tryingTheme }.randomElement() }
    }

    /// While a theme is tried on.
    private func bar(_ id: String) -> some View {
        HStack(spacing: 14) {
            Text("Trying \(model.themeName(id))").font(desk.font(14, .semibold))
            Spacer()
            Button("Leave It") { model.tryingTheme = nil }.keyboardShortcut(.cancelAction)
            Button("Apply") { model.applyTrying() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20).padding(.vertical, 12).background(desk.surface).overlay(alignment: .top) { desk.border.frame(height: 1) }
    }

    @ViewBuilder private var mine: some View {
        let stars = model.data.preferences.look?.starred ?? [], mineThemes = model.data.presets.filter { $0.deletedAt == nil }.map(\.presetID) + stars.filter { $0.hasPrefix("theme:") }.map { String($0.dropFirst(6)) }.filter { id in Themes.builtin.contains { $0.id == id } }
        VStack(alignment: .leading, spacing: 24) {
            block("My pictures") {
                LazyVGrid(columns: columns, spacing: 18) {
                    Button { importing = true } label: { VStack(spacing: 6) { Image(systemName: "plus").font(.title2); Text("Add or drop pictures").font(.system(size: 12, weight: .medium)) }.frame(maxWidth: .infinity).frame(height: 100).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(desk.border, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }.contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(desk.accent)
                    ForEach(model.data.preferences.pictures ?? []) { p in ArtCell(piece: .init(ref: "asset:" + p.id, title: p.name)) { stage = $0 }.contextMenu { Button("Remove", role: .destructive) { model.edit { $0.preferences.pictures?.removeAll { $0.id == p.id } } } } }
                }
                if let problem { Text(problem).font(.callout).foregroundStyle(desk.danger) }
            }
            if !mineThemes.isEmpty { block("My themes") { LazyVGrid(columns: columns, spacing: 18) { ForEach(mineThemes, id: \.self) { ThemeCell(id: $0) } } } }
            let all = ArtLibrary.all.map { Piece(ref: "lib:" + $0.id, title: $0.title) } + CourseScenes.search().map { Piece(ref: $0.ref, title: $0.title) }, art = stars.compactMap { s in all.first { $0.star == s } }
            if !art.isEmpty { block("Starred artwork") { small(art) } }
        }
    }
    private func block<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View { VStack(alignment: .leading, spacing: 10) { Text(title).font(desk.font(15, .semibold)); v() }.frame(maxWidth: .infinity, alignment: .leading) }
    private func add(_ urls: [URL]) {
        problem = nil
        for u in urls { if !model.keepPicture(at: u) { problem = "“\(u.lastPathComponent)” could not be used." } }
        part = .mine
    }
}

extension AppModel {
    func themeName(_ id: String) -> String { id == "system" ? "Match the Mac" : Themes.builtin.first { $0.id == id }?.name ?? data.presets.first { $0.presetID == id }?.name ?? id }
    func isStarred(_ key: String) -> Bool { data.preferences.look?.isStarred(key) == true }
    func star(_ key: String) { edit { var l = $0.preferences.look ?? LookState(); l.star(key); $0.preferences.look = l } }
    func applyTrying() {
        guard let id = tryingTheme else { return }
        edit { if let t = Themes.builtin.first(where: { $0.id == id }) { $0.wear(t) } else { var l = $0.preferences.look ?? LookState(); l.theme = id; $0.preferences.look = l } }
        tryingTheme = nil
    }
    /// Takes a picture into the library: a small GIF as it is, anything else as a JPEG no larger than it needs to be.
    func keepPicture(at url: URL) -> Bool {
        let open = url.startAccessingSecurityScopedResource(); defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 60_000_000, let raw = try? Data(contentsOf: url) else { return false }
        guard let id = try? PictureIntake.keep(raw, inUse: data.picturesInUse) else { return false }
        edit { $0.keepPicture(OwnPicture(id: id, name: String(url.deletingPathExtension().lastPathComponent.prefix(60)))) }
        return true
    }
}

private extension View { func deskThemedSheet() -> some View { modifier(DeskThemed()) } }

/// A theme seen small: its picture, and a page in its colors.
private struct Sample: View {
    var spec: ThemeSpec, following = false
    var body: some View {
        let t = DeskTheme(spec, following: following)
        ZStack(alignment: .bottomTrailing) {
            if let a = spec.art { ArtPicture(a, plays: AppActivity.shared.active) } else { t.bg }
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) { ForEach(0..<3, id: \.self) { i in Capsule().fill(i == 0 ? t.accent : t.sidebarText.opacity(0.5)).frame(width: 14, height: 4) } }.padding(7).frame(maxHeight: .infinity, alignment: .top).background(t.sidebar)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Today").font(t.make(12, .semibold, heading: true, boosted: false)).fontDesign(nil).foregroundStyle(t.text)
                    RoundedRectangle(cornerRadius: min(4, t.cardRadius)).fill(t.surface).overlay(alignment: .leading) { Capsule().fill(t.text.opacity(0.7)).frame(width: 58, height: 4).padding(.leading, 6) }.frame(height: 16)
                    // Without a picture to show, the page itself is the picture.
                    if spec.art == nil { HStack(spacing: 6) { ForEach(["#2F7D5B", "#C2410C", "#4338CA"], id: \.self) { c in VStack(spacing: 0) { Color(hex: c).frame(height: 18); t.surface }.frame(height: 34).clipShape(RoundedRectangle(cornerRadius: min(5, t.cardRadius))).overlay { RoundedRectangle(cornerRadius: min(5, t.cardRadius)).strokeBorder(t.border, lineWidth: 1) } } } }
                    HStack { Spacer(); Capsule().fill(t.accent).frame(width: 24, height: 8) }
                }.padding(8)
            }
            .frame(maxWidth: spec.art == nil ? .infinity : 134).frame(height: spec.art == nil ? 118 : 74).background(t.bg).clipShape(UnevenRoundedRectangle(topLeadingRadius: spec.art == nil ? 0 : 7))
        }
    }
}
private struct StarButton: View {
    @Environment(AppModel.self) private var model
    var key: String, shown: Bool
    var body: some View {
        let on = model.isStarred(key)
        if on || shown { Button { model.star(key) } label: { Image(systemName: on ? "star.fill" : "star").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.5), in: Circle()) }.buttonStyle(.plain).padding(7).help(on ? "Remove the star" : "Star").accessibilityLabel(on ? "Remove the star" : "Star") }
    }
}

private struct ThemeCell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.colorScheme) private var scheme
    var id: String
    @State private var hover = false
    var body: some View {
        let spec = Themes.resolve(look: { var l = model.data.preferences.look ?? LookState(); l.theme = id; if model.tryingTheme != id { l.accent = nil }; return l }(), presets: model.data.presets, systemIsDark: MacLook.shared.isDark)
        let worn = (model.data.preferences.look?.theme ?? "system") == id, chosen = model.tryingTheme.map { $0 == id } ?? worn
        VStack(alignment: .leading, spacing: 6) {
            Button { model.tryingTheme = worn ? nil : id } label: {
                Sample(spec: spec, following: id == "system")
                .frame(height: 118).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(chosen ? desk.accent : desk.border, lineWidth: chosen ? 3 : 1) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(model.themeName(id)).accessibilityAddTraits(chosen ? .isSelected : [])
            .overlay(alignment: .topTrailing) { if id != "system" { StarButton(key: "theme:" + id, shown: hover) } }
            HStack(spacing: 4) { Text(model.themeName(id)).font(.system(size: 12.5, weight: .medium)).lineLimit(1); if worn { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(desk.accent) } }.accessibilityHidden(true)
        }
        .onHover { hover = $0 }
    }
}

private struct ArtCell: View {
    @Environment(\.desk) private var desk
    var piece: LibraryView.Piece, height: CGFloat = 100, open: (LibraryView.Piece) -> Void
    @State private var hover = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { open(piece) } label: { CoverView(course: piece.course()).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(hover ? desk.accent : .clear, lineWidth: 2) }.contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(piece.title).overlay(alignment: .topTrailing) { if piece.ref.hasPrefix("lib:") { StarButton(key: piece.star, shown: hover) } }
            Text(piece.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).accessibilityHidden(true)
        }
        .onHover { hover = $0 }
    }
}
private extension LibraryView.Piece { func course(_ f: ArtFocus = ArtFocus()) -> Course { var c = Course(name: title, colorHex: "#888888"); c.cover = ref; c.coverStyle = f.style(); return c } }

/// One picture, large: move it, enlarge it, and say where it goes.
private struct ArtStage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var piece: LibraryView.Piece
    init(piece: LibraryView.Piece) { _piece = State(initialValue: piece) }
    @State private var focus = ArtFocus()
    @State private var from: ArtFocus?
    @State private var on: Set<UUID> = []
    @State private var pages = false
    /// In steps with their types said: an older Swift cannot choose between Double and CGFloat in one long line.
    private func drag(_ by: CGSize, in size: CGSize) {
        let f = from ?? focus; if from == nil { from = f }
        let dx = Double(by.width / size.width), dy = Double(by.height / size.height)
        focus = ArtFocus(x: f.x - dx * 130 / f.zoom, y: f.y - dy * 130 / f.zoom, zoom: f.zoom)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GeometryReader { g in
                CoverView(course: piece.course(focus)).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2).onChanged { v in drag(v.translation, in: g.size) }.onEnded { _ in from = nil })
            }
            .aspectRatio(2.5, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).help("Drag to move it").accessibilityElement(children: .ignore).accessibilityLabel(piece.title)
            HStack {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut(.leftArrow, modifiers: []).help("Previous picture").accessibilityLabel("Previous picture")
                Button { step(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut(.rightArrow, modifiers: []).help("Next picture").accessibilityLabel("Next picture")
                Text(piece.title).font(desk.font(17, .semibold)); Spacer(); Text("Zoom").foregroundStyle(desk.muted); Slider(value: $focus.zoom, in: 1...3).frame(width: 160).accessibilityLabel("Zoom") }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
                    ForEach(model.data.courses.filter { !$0.archived && $0.hidden != true }) { c in choice(model.courseLabel(c), on.contains(c.id), Color(hex: c.colorHex)) { if on.remove(c.id) == nil { on.insert(c.id) } } }
                    choice("Behind every page", pages, desk.accent) { pages.toggle() }
                }
            }
            .frame(maxHeight: 150).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction); Button("Apply") { model.edit { $0.place(piece.ref, on: on, focus: focus, behindPages: pages, systemIsDark: scheme == .dark) }; dismiss() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(on.isEmpty && !pages) }
        }
        .padding(20).frame(width: 620).background(desk.bg).foregroundStyle(desk.text)
    }
    /// The one beside it, without going back. Where it goes stays chosen.
    private func step(_ n: Int) {
        let own: [LibraryView.Piece] = (model.data.preferences.pictures ?? []).map { LibraryView.Piece(ref: "asset:" + $0.id, title: $0.name) }
        let all: [LibraryView.Piece] = piece.item == nil ? own : ArtLibrary.all.map { LibraryView.Piece(ref: "lib:" + $0.id, title: $0.title) }
        guard let i = all.firstIndex(where: { $0.ref == piece.ref }) else { return }
        piece = all[(i + n + all.count) % all.count]; focus = ArtFocus()
    }
    private func choice(_ name: String, _ chosen: Bool, _ color: Color, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { HStack(spacing: 7) { Image(systemName: chosen ? "checkmark.circle.fill" : "circle").foregroundStyle(color); Text(name).lineLimit(1); Spacer(minLength: 0) }.padding(.horizontal, 10).padding(.vertical, 8).background(desk.surface, in: RoundedRectangle(cornerRadius: 8)).overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? color : desk.border, lineWidth: chosen ? 2 : 1) }.contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
