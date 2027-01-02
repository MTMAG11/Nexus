import SwiftUI
import PhotosUI
import NexusCore
import NexusArt

/// One thing to put on a course: the new artwork, a small pixel scene, or a picture of the student's own.
struct Piece: Identifiable, Hashable {
    var ref: String, title: String, group: String, tags = ""
    var id: String { ref }
    var item: ArtItem? { ArtLibrary.find(ref) }
    /// What a star is kept under, the same on every device. Only pictures of the library have one.
    var star: String { ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : "" }
    var canStar: Bool { !star.isEmpty }
    /// What the tests and VoiceOver's rotor know it by.
    var name: String { ref.hasPrefix("lib:px-") ? "scene-" + ref.dropFirst(7) : ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : "own-" + ref.dropFirst(6) }
    static let library: [Piece] = ArtLibrary.all.map { Piece(ref: "lib:" + $0.id, title: $0.title, group: $0.collection, tags: $0.tags) }
        + Scenes.groups.flatMap { g in g.1.map { Piece(ref: "lib:px-" + $0.0, title: $0.1, group: "scenes", tags: g.0 + " pixel gif") } }
    static func own(_ p: OwnPicture) -> Piece { Piece(ref: "asset:" + p.id, title: p.name, group: "mine") }
}

/// Themes, artwork and the student's own, to look through and put on.
struct AppearanceScreen: View {
    enum Part: String, CaseIterable { case themes = "Themes", artwork = "Artwork", icons = "Icons", mine = "Mine" }
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @AppStorage("libraryPart") private var kept = Part.themes.rawValue
    @State private var query = ""
    @State private var trying: Trying?
    @State private var stage: Piece?
    private var part: Part { Part(rawValue: kept) ?? .themes }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                switch part {
                case .themes: ThemeGrid(query: query) { trying = $0 }
                case .artwork: ArtGrid(query: query) { stage = $0 }
                case .icons: IconGrid(query: query)
                case .mine: MyLibrary(trying: $trying, stage: $stage)
                }
            }
            .padding(.vertical, 10)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Library", selection: Binding { part } set: { kept = $0.rawValue }) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal, 16).padding(.bottom, 8).background(look.ground).dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .scrollDismissesKeyboard(.immediately)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: part == .themes ? "Space, cozy, dark…" : part == .icons ? "Pixel, retro, moon…" : "Rain, flowers, city…")
        .screen(look).navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { NavigationLink { FineTuneScreen() } label: { Label("Fine-tune", systemImage: "slider.horizontal.3") }.accessibilityIdentifier("fine-tune") }
        }
        .onChange(of: query) { if !query.isEmpty, part == .mine { kept = Part.artwork.rawValue } }
        .fullScreenCover(item: $trying) { ThemeStage(list: $0.list, first: $0.first) }
        .fullScreenCover(item: $stage) { ArtStage(piece: $0) }
    }
    struct Trying: Identifiable { var list: [String], first: String; var id: String { first } }
}

/// What a theme id means now, with the student's own themes and settings.
extension MobileModel {
    func theme(_ id: String, dark: Bool) -> ThemeSpec {
        var l = data.preferences.look ?? LookState(); l.theme = id == "system" ? nil : id
        if Themes.builtin.first(where: { $0.id == id })?.art != nil { l.accent = nil }
        return Themes.resolve(look: l, presets: data.presets, systemIsDark: dark)
    }
    func themeName(_ id: String) -> String { id == "system" ? "Automatic" : Themes.builtin.first { $0.id == id }?.name ?? data.presets.first { $0.presetID == id }?.name ?? id }
    func star(_ key: String) { change { var l = $0.preferences.look ?? LookState(); l.star(key); $0.preferences.look = l } }
    func isStarred(_ key: String) -> Bool { data.preferences.look?.isStarred(key) == true }
}

// MARK: Icons

/// The app's icon on the home screen. One touch puts it on; iOS says so itself.
@MainActor enum HomeIcon {
    static var now: AppIcon { AppIcons.named(UIApplication.shared.alternateIconName) }
    static func wear(_ i: AppIcon) async throws { if i != now { try await UIApplication.shared.setAlternateIconName(i.alternate) } }
}
private struct IconGrid: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.systemIsDark) private var systemIsDark
    @AppStorage("iconMatches") private var matches = false
    @State private var worn = HomeIcon.now
    @State private var problem: String?
    var query: String
    /// What counts is the icon that is there: iOS reports a failure when its own notice is left standing, though it did change it.
    private func wear(_ i: AppIcon) { problem = nil; worn = i; Task { try? await HomeIcon.wear(i); worn = HomeIcon.now; if worn != i { problem = "iOS did not change the icon. Try again." } } }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if query.isEmpty {
                HStack(spacing: 14) {
                    IconPicture(worn).frame(width: 74).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(worn.name).font(.headline).foregroundStyle(look.ink).accessibilityIdentifier("icon-worn")
                        if worn.id != AppIcons.standard { Button("Reset") { matches = false; wear(AppIcons.find(AppIcons.standard)!) }.font(.subheadline.weight(.medium)).frame(minHeight: 32).accessibilityIdentifier("icon-reset") }
                    }
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 16)
                Toggle("Match the theme", isOn: $matches).foregroundStyle(look.ink).padding(.horizontal, 16).accessibilityIdentifier("icon-matches")
                    .onChange(of: matches) { if matches { wear(AppIcons.matching(model.theme(model.data.preferences.look?.theme ?? "system", dark: systemIsDark))) } }
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(look.warning).padding(.horizontal, 16) }
            ForEach(AppIcons.shelves, id: \.self) { s in
                let list = AppIcons.search(query, shelf: s)
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(s).font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 110), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) { ForEach(list) { cell($0) } }
                    }
                    .padding(.horizontal, 16)
                }
            }
            if AppIcons.search(query).isEmpty { EmptyNote(symbol: "magnifyingglass", title: "Nothing found", text: "Try another word.") }
        }
    }
    private func cell(_ i: AppIcon) -> some View {
        let on = i == worn
        return Button { matches = false; wear(i) } label: {
            VStack(spacing: 7) {
                IconPicture(i).padding(4).overlay { if on { RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(look.accent, lineWidth: 3) } }
                    .overlay(alignment: .bottomTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(look.ground, look.accent) } }
                Text(i.name).font(.caption).foregroundStyle(on ? look.ink : look.quiet).lineLimit(2).multilineTextAlignment(.center)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(i.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("icon-" + i.id)
    }
}

private struct NothingHere: View {
    var starred: Bool
    var body: some View { if starred { EmptyNote(symbol: "star", title: "No favorites yet", text: "Hold a picture or a theme to star it.") } else { EmptyNote(symbol: "magnifyingglass", title: "Nothing found", text: "Try another word.") } }
}
struct Chips: View {
    @Environment(\.look) private var look
    var all: [(id: String, name: String)]
    @Binding var chosen: String?
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(nil, "All"); ForEach(all, id: \.id) { chip($0.id, $0.name) }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }
    private func chip(_ id: String?, _ name: String) -> some View {
        let on = chosen == id
        return Button { withAnimation(.snappy(duration: 0.2)) { chosen = on ? nil : id } } label: {
            Text(name).font(.subheadline.weight(.medium)).foregroundStyle(on ? look.ground : look.ink).padding(.horizontal, 14).frame(minHeight: 36)
                .background(on ? look.ink : look.panel, in: Capsule()).overlay { if !on { Capsule().strokeBorder(look.line, lineWidth: 1) } }.frame(minHeight: 44)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("chip-" + (id ?? "all"))
    }
}

/// A round button that floats over a picture.
struct OverPicture: View {
    var symbol: String, label: String, action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(.white).frame(width: 38, height: 38).background(.black.opacity(0.5), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

// MARK: Themes

private struct ThemeGrid: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var group: String?
    private var dark: Bool? { group == "light" ? false : group == "dark" ? true : nil }
    /// What was worn when the screen opened stands first, so it is there to go back to and does not jump when another is chosen.
    @State private var worn: String?
    var query: String
    var open: (AppearanceScreen.Trying) -> Void
    init(query: String, open: @escaping (AppearanceScreen.Trying) -> Void) { self.query = query; self.open = open }
    private var list: [String] {
        let own = group == nil && dark == nil ? model.data.presets.filter { $0.deletedAt == nil && ArtLibrary.matches($0.name, query) }.map(\.presetID) : []
        let system = (group == nil || group == "nexus") && dark == nil && ArtLibrary.matches("automatic system light dark", query) ? ["system"] : []
        let all = system + own + ArtLibrary.themes(query, collection: group == "starred" || dark != nil ? nil : group, dark: dark).map(\.id).filter { group != "starred" || model.isStarred("theme:" + $0) }
        guard let worn, group == nil, query.isEmpty, all.contains(worn) else { return all }
        return [worn] + all.filter { $0 != worn }
    }
    var body: some View {
        let list = list
        VStack(alignment: .leading, spacing: 4) {
            Color.clear.frame(height: 0).onAppear { if worn == nil { worn = model.data.preferences.look?.theme ?? "system" } }
            HStack(spacing: 0) {
                Chips(all: [("starred", "Favorites"), ("light", "Light"), ("dark", "Dark")] + ArtLibrary.collections + [("nexus", "Plain")], chosen: $group)
                Button { if let one = list.filter({ $0 != "system" }).randomElement() { open(.init(list: list, first: one)) } } label: { Image(systemName: "shuffle").frame(width: 44, height: 44) }.buttonStyle(SmallButton()).disabled(list.isEmpty).accessibilityLabel("Surprise me").accessibilityIdentifier("shuffle").padding(.trailing, 6)
            }
        }
        if ServicePlace.service != nil, group == nil, query.isEmpty {
            NavigationLink { FromOthers() }
                label: { HStack { Label("Themes others made", systemImage: "person.2"); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(look.quiet) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(look.ink).padding(.horizontal, 16).accessibilityIdentifier("community")
        }
        if list.isEmpty { NothingHere(starred: group == "starred" && query.isEmpty) }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 154), spacing: 14)], spacing: 16) { ForEach(list, id: \.self) { id in ThemeCell(id: id) { open(.init(list: list, first: id)) } } }.padding(.horizontal, 16)
    }
}

/// A view of its own, so that it changes with the theme taken in it.
private struct FromOthers: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        CommunityThemes(creator: model.creator, picture: { ThemeCell.Small(spec: $0) }) { t in
            do { var d = model.data; try d.take(t); model.change("Wearing \(t.name)") { _ = try? $0.take(t) } } catch { model.notice = .init(text: (error as? StoreError)?.message ?? "") }
        }.screen(look).navigationTitle("From the community").navigationBarTitleDisplayMode(.inline)
    }
}
private struct ThemeCell: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.systemIsDark) private var systemIsDark
    var id: String, open: () -> Void
    var body: some View {
        let spec = model.theme(id, dark: systemIsDark), name = model.themeName(id), chosen = (model.data.preferences.look?.theme ?? "system") == id, star = model.isStarred("theme:" + id)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                Small(spec: spec).frame(height: 126).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(chosen ? look.accent : look.line, lineWidth: chosen ? 3 : 1) }
                    .overlay(alignment: .topTrailing) { if star { Image(systemName: "star.fill").font(.caption).foregroundStyle(.white).padding(6).background(.black.opacity(0.5), in: Circle()).padding(7) } }
                HStack(spacing: 4) { Text(name).font(.subheadline.weight(.medium)).foregroundStyle(look.ink).lineLimit(1); if chosen { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(look.accent) } }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(name + (star ? ", starred" : "")).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("theme-\(id)")
        .contextMenu { Button(star ? "Remove the star" : "Star", systemImage: star ? "star.slash" : "star") { model.star("theme:" + id) } }
    }
    /// The picture, and a corner of the app as it would look on it.
    struct Small: View {
        @AppStorage("movingCovers") private var moving = true
        var spec: ThemeSpec
        var body: some View {
            let t = Look(spec)
            ZStack(alignment: .bottomTrailing) {
                if let a = spec.art { ArtPicture(a, plays: moving) } else { Page(t: t) }
                if spec.art != nil { VStack(alignment: .leading, spacing: 6) {
                    Text("Today").font(.system(size: 13, weight: t.heading == .bold ? .bold : .semibold, design: t.design)).foregroundStyle(t.ink)
                    HStack(spacing: 5) { Circle().strokeBorder(t.accent, lineWidth: 1.5).frame(width: 9, height: 9); Capsule().fill(t.ink.opacity(0.75)).frame(width: 62, height: 4) }
                    HStack(spacing: 5) { Circle().strokeBorder(t.quiet, lineWidth: 1.5).frame(width: 9, height: 9); Capsule().fill(t.quiet.opacity(0.7)).frame(width: 40, height: 4); Spacer(minLength: 0); Capsule().fill(t.accent).frame(width: 22, height: 9) }
                }
                .padding(10).frame(width: 118, alignment: .leading).background(t.panel, in: UnevenRoundedRectangle(topLeadingRadius: t.corner / 2)).overlay { UnevenRoundedRectangle(topLeadingRadius: t.corner / 2).strokeBorder(t.line, lineWidth: min(1.5, t.border)) } }
            }
        }
    }
    /// A theme without a picture shows its page: heading, courses, work.
    private struct Page: View {
        var t: Look
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: min(7, t.corner), style: .continuous)
            VStack(alignment: .leading, spacing: 8) {
                Text("Today").font(.system(size: 14, weight: t.heading == .bold ? .bold : .semibold, design: t.design)).foregroundStyle(t.ink)
                HStack(spacing: 7) { ForEach(["#2F7D5B", "#C2410C", "#4338CA"], id: \.self) { c in VStack(spacing: 0) { t.course(c).frame(height: 20); t.panel.overlay(alignment: .leading) { Capsule().fill(t.ink.opacity(0.7)).frame(width: 22, height: 4).padding(.leading, 6) } }.frame(height: 40).clipShape(shape).overlay { shape.strokeBorder(t.line, lineWidth: 1) } } }
                HStack(spacing: 6) { Circle().strokeBorder(t.accent, lineWidth: 1.5).frame(width: 10, height: 10); Capsule().fill(t.ink.opacity(0.75)).frame(width: 62, height: 4); Spacer(minLength: 0); Capsule().fill(t.accent).frame(width: 24, height: 9) }
                    .padding(8).background(t.panel, in: shape).overlay { shape.strokeBorder(t.line, lineWidth: 1) }
            }
            .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(t.ground)
        }
    }
}

/// A theme over the whole screen, on the student's own day. Sideways to the next one.
struct ThemeStage: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.systemIsDark) private var systemIsDark
    @Environment(\.dismiss) private var dismiss
    var list: [String]
    @State private var at: String?
    @State private var publishing: ThemePreset?
    init(list: [String], first: String) { self.list = list; _at = State(initialValue: first) }
    var body: some View {
        let id = at ?? list.first ?? "system", spec = model.theme(id, dark: systemIsDark), t = Look(spec)
        TabView(selection: $at) { ForEach(list, id: \.self) { ThemePage(spec: model.theme($0, dark: systemIsDark), leads: $0 == id).ignoresSafeArea().tag(Optional($0)) } }
        .tabViewStyle(.page(indexDisplayMode: .never)).background(t.ground).ignoresSafeArea()
        .overlay(alignment: .top) {
            HStack { OverPicture(symbol: "xmark", label: "Close") { dismiss() }; Spacer(); OverPicture(symbol: model.isStarred("theme:" + id) ? "star.fill" : "star", label: model.isStarred("theme:" + id) ? "Remove the star" : "Star") { model.star("theme:" + id) } }.padding(.horizontal, 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                HStack { Text(model.themeName(id)).font(t.title(.title3)).fontDesign(nil).accessibilityIdentifier("stage-name"); Spacer(); if ServicePlace.service != nil, let p = model.data.presets.first(where: { $0.presetID == id && $0.deletedAt == nil }) { Button("Publish…") { publishing = p }.accessibilityIdentifier("publish") } }.frame(minHeight: 34)
                Button { let old = model.data.preferences.look?.theme ?? "system"; model.change(old == id ? nil : "Wearing \(model.themeName(id))") { $0.wear(id == "system" ? nil : spec) }; dismiss(); if UserDefaults.standard.bool(forKey: "iconMatches") { Task { try? await Task.sleep(for: .seconds(0.6)); try? await HomeIcon.wear(AppIcons.matching(spec)) } } } label: { Text("Apply").font(.headline).foregroundStyle(t.onAccent).frame(maxWidth: .infinity, minHeight: 50).background(t.accent, in: RoundedRectangle(cornerRadius: max(8, t.corner), style: .continuous)) }
                    .buttonStyle(.plain).accessibilityIdentifier("apply")
            }
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 6).foregroundStyle(t.ink).tint(t.accent).background { t.panel.overlay(alignment: .top) { t.line.frame(height: 1) }.ignoresSafeArea() }
        }
        .sheet(item: $publishing) { ShareThemeForm($0, creator: model.creator) }
        .preferredColorScheme(t.dark ? .dark : .light).animation(.easeInOut(duration: 0.2), value: id)
        .accessibilityAdjustableAction { d in if let i = list.firstIndex(of: id) { let n = d == .increment ? i + 1 : i - 1; if list.indices.contains(n) { at = list[n] } } }
    }
}

/// What the app looks like in a theme: the student's courses and work, or a stand-in when there are none yet.
private struct ThemePage: View {
    @Environment(MobileModel.self) private var model
    var spec: ThemeSpec, leads: Bool
    var body: some View {
        let t = Look(spec, art: model.data.preferences.look?.backgroundArt), given = model.data.dress(spec)
        let courses = (model.courses.isEmpty ? Self.stand : Array(model.courses.prefix(4))).map { c in var x = c; if let g = given[c.id] { x.cover = g }; return x }
        let work = model.work.filter { !$0.isDone }.prefix(3).map { ($0.title, model.course($0.courseID)) }
        let rows: [(String, Course?)] = work.isEmpty ? [("Lab report", courses.first), ("Read chapter 4", courses.last), ("Vocabulary quiz", nil)] : Array(work)
        VStack(alignment: .leading, spacing: 18) {
            if let a = spec.art { ArtPicture(a, plays: leads).frame(height: 300).mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }.padding(.horizontal, -18) } else { Color.clear.frame(height: 90) }
            Text("Today").font(t.title(.largeTitle)).fontDesign(nil).padding(.top, spec.art == nil ? 0 : -76)
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if let c = courses.first { CourseArt(course: c).frame(height: 70).clipped(); VStack(alignment: .leading, spacing: 2) { Text(c.nickname ?? c.name).font(.headline); Text("23 min left").font(.footnote).foregroundStyle(t.quiet) }.padding(14) }
                }
            }
            Panel { VStack(alignment: .leading, spacing: 14) { ForEach(Array(rows.enumerated()), id: \.offset) { _, r in HStack(spacing: 10) { Circle().strokeBorder(r.1.map { t.course($0.colorHex) } ?? t.quiet, lineWidth: 2).frame(width: 20, height: 20); VStack(alignment: .leading, spacing: 1) { Text(r.0).lineLimit(1); if let c = r.1 { Text(c.nickname ?? c.name).font(.footnote).foregroundStyle(t.quiet).lineLimit(1) } }; Spacer(minLength: 0) } } } }
            HStack(spacing: 12) { ForEach(courses.dropFirst().prefix(2)) { c in Panel(padding: 0) { VStack(alignment: .leading, spacing: 0) { CourseArt(course: c).frame(height: 64).clipped(); Text(c.nickname ?? c.name).font(.subheadline).lineLimit(1).padding(10) } } } }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).frame(maxWidth: 560).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
        .background { Ground(look: t) }
        .environment(\.look, t).fontDesign(t.design).foregroundStyle(t.ink).tint(t.accent).allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel("\(spec.name), a preview")
    }
    static let stand = [("Biology", "#5FA05A"), ("Algebra", "#3E8EDE"), ("World History", "#C9702E")].enumerated().map { i, n in var c = Course(name: n.0, colorHex: n.1); c.id = UUID(uuidString: "00000000-0000-0000-0000-0000000000A\(i)")!; return c }
}

// MARK: Artwork

/// A piece in a grid. The library's own moves while it is looked at; a photo or GIF of the student's waits for its large view, where its frames fit in memory.
struct ArtCell: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @AppStorage("movingCovers") private var moving = true
    var piece: Piece, chosen = false, height: CGFloat = 96, tap: () -> Void
    var body: some View {
        let key = piece.star, star = piece.canStar && model.isStarred(key)
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 5) {
                CourseArt(course: { var c = Course(name: piece.title, colorHex: "#888888"); c.cover = piece.ref; return c }(), mayMove: piece.canStar).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(chosen ? look.accent : .clear, lineWidth: 3) }
                    .overlay(alignment: .topTrailing) { if star { Image(systemName: "star.fill").font(.caption).foregroundStyle(.white).padding(6).background(.black.opacity(0.5), in: Circle()).padding(7) } }
                Text(piece.title).font(height > 100 ? .subheadline.weight(.semibold) : .footnote.weight(.medium)).foregroundStyle(look.ink).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(piece.title + (star ? ", starred" : "")).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier(piece.name)
        .contextMenu { if piece.canStar { Button(star ? "Remove the star" : "Star", systemImage: star ? "star.slash" : "star") { model.star(key) } } }
    }
}

struct ArtGrid: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var group: String?
    @State private var wide = false
    var query: String, chosen: String? = nil, open: (Piece) -> Void
    var body: some View {
        let list = Piece.library.filter { (group == nil || $0.group == group || group == "starred" && model.isStarred($0.star)) && ArtLibrary.matches("\($0.title) \(ArtLibrary.collectionName($0.group)) \($0.tags)", query) }
        HStack(spacing: 0) {
            Chips(all: [("starred", "Favorites")] + ArtLibrary.collections + [("scenes", "Small scenes")], chosen: $group)
            Button { if let p = list.randomElement() { open(p) } } label: { Image(systemName: "shuffle").frame(width: 44, height: 44) }.buttonStyle(SmallButton()).disabled(list.isEmpty).accessibilityLabel("Surprise me").accessibilityIdentifier("shuffle").padding(.trailing, 6)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > 600 } action: { wide = $0 }
        if list.isEmpty { NothingHere(starred: group == "starred" && query.isEmpty) }
        if group == nil, query.isEmpty {
            // Style after style, to wander through.
            ForEach(ArtLibrary.collections, id: \.id) { c in Text(c.name).font(.title3.weight(.semibold)).padding(.horizontal, 16).padding(.top, 10).accessibilityAddTraits(.isHeader); wall(list.filter { $0.group == c.id }) }
            Text("Small scenes").font(.title3.weight(.semibold)).padding(.horizontal, 16).padding(.top, 10).accessibilityAddTraits(.isHeader); small(list.filter { $0.group == "scenes" })
        } else if ["scenes", "starred"].contains(group) || !query.isEmpty { small(list) } else { wall(list) }
    }
    /// One large, two beside each other, and again; with an iPad's width, large ones in rows.
    @ViewBuilder private func wall(_ list: [Piece]) -> some View {
        if wide { LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 16) { ForEach(list) { cell($0, 140) } }.padding(.horizontal, 16) } else { rows(list) }
    }
    private func rows(_ list: [Piece]) -> some View {
        let rows = stride(from: 0, to: list.count, by: 3).map { Array(list[$0..<min($0 + 3, list.count)]) }
        return ForEach(rows, id: \.first) { r in
            VStack(spacing: 12) {
                cell(r[0], 168)
                if r.count > 1 { HStack(spacing: 12) { ForEach(r.dropFirst()) { cell($0, 96) } } }
            }
            .padding(.horizontal, 16)
        }
    }
    private func small(_ list: [Piece]) -> some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: 154), spacing: 12)], spacing: 14) { ForEach(list) { cell($0, 96) } }.padding(.horizontal, 16) }
    private func cell(_ p: Piece, _ h: CGFloat) -> some View { ArtCell(piece: p, chosen: p.ref == chosen, height: h) { open(p) } }
}

/// One picture, large: move it, enlarge it, and say where it goes.
struct ArtStage: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.systemIsDark) private var systemIsDark
    @Environment(\.dismiss) private var dismiss
    @State private var piece: Piece
    init(piece: Piece) { _piece = State(initialValue: piece) }
    @State private var focus = ArtFocus()
    @State private var from: ArtFocus?
    @State private var on: Set<UUID> = []
    @State private var pages = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GeometryReader { g in
                        CourseArt(course: shown, mayMove: true)
                            .gesture(DragGesture(minimumDistance: 4).onChanged { v in let f = from ?? focus; if from == nil { from = f }; focus = ArtFocus(x: f.x - v.translation.width / g.size.width * 130 / f.zoom, y: f.y - v.translation.height / g.size.height * 130 / f.zoom, zoom: f.zoom) }.onEnded { _ in from = nil })
                            .simultaneousGesture(MagnifyGesture().onChanged { v in let f = from ?? focus; if from == nil { from = f }; focus = ArtFocus(x: f.x, y: f.y, zoom: f.zoom * v.magnification) }.onEnded { _ in from = nil })
                    }
                    .aspectRatio(2.5, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).accessibilityElement(children: .ignore).accessibilityLabel(piece.title).accessibilityIdentifier("stage-art")
                    .overlay { HStack { OverPicture(symbol: "chevron.left", label: "Previous picture") { step(-1) }; Spacer(); OverPicture(symbol: "chevron.right", label: "Next picture") { step(1) }.accessibilityIdentifier("next-art") }.padding(.horizontal, 6) }
                    HStack(spacing: 12) { Image(systemName: "minus.magnifyingglass").foregroundStyle(look.quiet).accessibilityHidden(true); Slider(value: Binding { focus.zoom } set: { focus.zoom = $0 }, in: 1...3).accessibilityLabel("Zoom"); Image(systemName: "plus.magnifyingglass").foregroundStyle(look.quiet).accessibilityHidden(true) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(model.courses) { c in choice(c.nickname ?? c.name, on.contains(c.id), look.course(c.colorHex), "put-" + c.name) { if on.remove(c.id) == nil { on.insert(c.id) } } }
                    }
                    choice("Behind every page", pages, look.accent, "put-pages") { pages.toggle() }
                }
                .padding(18).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .screen(look).navigationTitle(piece.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if piece.canStar { let k = piece.star; ToolbarItem(placement: .topBarTrailing) { Button { model.star(k) } label: { Label(model.isStarred(k) ? "Remove the star" : "Star", systemImage: model.isStarred(k) ? "star.fill" : "star") } } }
            }
            .safeAreaInset(edge: .bottom) {
                Button { let ids = on, f = focus, dark = systemIsDark, back = pages; model.change("Applied") { $0.place(piece.ref, on: ids, focus: f, behindPages: back, systemIsDark: dark) }; dismiss() } label: { Text("Apply").font(.headline).foregroundStyle(look.onAccent).frame(maxWidth: .infinity, minHeight: 50).background(on.isEmpty && !pages ? look.quiet : look.accent, in: RoundedRectangle(cornerRadius: max(8, look.corner), style: .continuous)) }
                    .buttonStyle(.plain).disabled(on.isEmpty && !pages).accessibilityIdentifier("apply").padding(.horizontal, 18).padding(.vertical, 8).background(look.ground)
            }
        }
        .tint(look.accent)
    }
    /// The one beside it, without going back to the wall. Where it goes stays chosen.
    private func step(_ n: Int) {
        let all = piece.group == "mine" ? (model.data.preferences.pictures ?? []).map(Piece.own) : Piece.library; guard let i = all.firstIndex(where: { $0.ref == piece.ref }), !all.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.2)) { piece = all[(i + n + all.count) % all.count]; focus = ArtFocus() }
    }
    private var shown: Course { var c = Course(name: piece.title, colorHex: "#888888"); c.cover = piece.ref; c.coverStyle = focus.style(); return c }
    private func choice(_ name: String, _ chosen: Bool, _ color: Color, _ id: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 8) { Image(systemName: chosen ? "checkmark.circle.fill" : "circle").foregroundStyle(color); Text(name).font(.subheadline).foregroundStyle(look.ink).lineLimit(1); Spacer(minLength: 0) }
                .padding(.horizontal, 12).frame(minHeight: 46).background(look.panel, in: RoundedRectangle(cornerRadius: min(12, look.corner), style: .continuous)).overlay { RoundedRectangle(cornerRadius: min(12, look.corner), style: .continuous).strokeBorder(chosen ? color : look.line, lineWidth: chosen ? 2 : 1) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier(id)
    }
}

// MARK: My Library

private struct MyLibrary: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Binding var trying: AppearanceScreen.Trying?
    @Binding var stage: Piece?
    @State private var photos: [PhotosPickerItem] = []
    @State private var removing: OwnPicture?
    private let columns = [GridItem(.adaptive(minimum: 154), spacing: 12)]
    var body: some View {
        let stars = model.data.preferences.look?.starred ?? []
        let themes = model.data.presets.filter { $0.deletedAt == nil }.map(\.presetID) + stars.filter { $0.hasPrefix("theme:") }.map { String($0.dropFirst(6)) }.filter { id in Themes.builtin.contains { $0.id == id } }
        let art = stars.compactMap { s in Piece.library.first { $0.ref == "lib:" + s } }
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "My pictures")
                LazyVGrid(columns: columns, spacing: 14) {
                    PhotosPicker(selection: $photos, maxSelectionCount: 10, matching: .images) {
                        VStack(spacing: 6) { Image(systemName: "plus").font(.title2); Text("Add pictures").font(.footnote.weight(.medium)) }.frame(maxWidth: .infinity).frame(height: 96).overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(look.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(look.accent).frame(maxHeight: .infinity, alignment: .top).accessibilityIdentifier("add-pictures")
                    ForEach(model.data.preferences.pictures ?? []) { p in ArtCell(piece: .own(p)) { stage = .own(p) }.contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { removing = p } } }
                }
            }
            if !themes.isEmpty { VStack(alignment: .leading, spacing: 8) { SectionTitle(text: "My themes"); LazyVGrid(columns: columns, spacing: 16) { ForEach(themes, id: \.self) { id in ThemeCell(id: id) { trying = .init(list: themes, first: id) } } } } }
            if !art.isEmpty { VStack(alignment: .leading, spacing: 8) { SectionTitle(text: "Starred artwork"); LazyVGrid(columns: columns, spacing: 14) { ForEach(art) { p in ArtCell(piece: p) { stage = p } } } } }
        }
        .padding(.horizontal, 16)
        .onChange(of: photos) { let list = photos; guard !list.isEmpty else { return }; photos = []; Task { for p in list { _ = await model.keep(p) } } }
        .confirmationDialog("Remove this picture?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, titleVisibility: .visible, presenting: removing) { p in
            Button("Remove", role: .destructive) { model.change("Picture removed") { $0.preferences.pictures?.removeAll { $0.id == p.id } } }
        } message: { _ in Text("Courses that show it keep it.") }
    }
}

extension MobileModel {
    /// Takes a photo into the library, made smaller and without what the camera noted about it. A moving GIF goes on moving.
    func keep(_ item: PhotosPickerItem) async -> String? {
        guard let raw = try? await item.loadTransferable(type: Data.self) else { return nil }
        let used = data.picturesInUse, name = book.currentID, folder = AssetStore.assetsFolder       // of the account that chose it, whichever is open when it is done
        do {
            let id = try await Task.detached { try PictureIntake.keep(raw, in: folder, inUse: used) }.value
            guard book.currentID == name else { return nil }; change { $0.keepPicture(OwnPicture(id: id, name: "My picture")) }; return "asset:" + id
        } catch PictureIntake.Refused.full { notice = Notice(text: "There is no room for more pictures. Remove some from Mine first.") } catch { notice = Notice(text: "That picture could not be read.") }
        return nil
    }
}

/// Choosing the picture of one course.
struct ArtPicker: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var chosen: String?
    var pick: (String) -> Void
    init(chosen: String?, pick: @escaping (String) -> Void) { self.chosen = chosen; self.pick = pick }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                let own = model.data.preferences.pictures ?? []
                if !own.isEmpty, query.isEmpty { ScrollView(.horizontal) { HStack(spacing: 12) { ForEach(own) { p in ArtCell(piece: .own(p), chosen: chosen == "asset:" + p.id) { pick("asset:" + p.id); dismiss() }.frame(width: 160) } }.padding(.horizontal, 16) }.scrollIndicators(.hidden) }
                ArtGrid(query: query, chosen: chosen) { pick($0.ref); dismiss() }
            }
            .padding(.vertical, 10)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rain, flowers, city…")
        .screen(look).navigationTitle("Pictures").navigationBarTitleDisplayMode(.inline)
    }
}

/// The few settings that are not a picture to choose.
struct FineTuneScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @AppStorage("movingCovers") private var moving = true
    @AppStorage("coverStyle") private var coverStyle = "scenes"
    @State private var joining: LookSync.Part?
    private func together(_ p: LookSync.Part, _ name: String) -> some View {
        Toggle(name, isOn: Binding { !model.data.preferences.isApart(p) } set: { on in if !on { model.change { $0.lookApart(p) } } else if model.data.looksDiffer(p) { joining = p } else { model.change { $0.lookTogether(p, taking: true) } } })
    }
    var body: some View {
        let back = Themes.resolve(look: model.data.preferences.look, presets: model.data.presets, systemIsDark: look.dark).background
        Form {
            Section("Theme") {
                ColorPicker("Accent", selection: Binding { look.accent } set: { v in set { $0.accent = UIColor(v).hex } }, supportsOpacity: false)
                if model.data.preferences.look?.accent != nil { Button("Use the theme’s own") { set { $0.accent = nil } } }
            }
            Section("Behind every page") {
                Toggle("Picture", isOn: Binding { back.enabled } set: { v in tweak { $0["enabled"] = .bool(v) } }).accessibilityIdentifier("back-on")
                if back.enabled { LabeledContent("Strength") { Slider(value: Binding { back.opacity } set: { v in tweak { $0["opacity"] = .number((v * 100).rounded() / 100) } }, in: 0.05...0.6).accessibilityLabel("Strength") } }
            }
            Section("Course pictures") {
                Toggle("Move", isOn: $moving)
            }
            Section("Today") {
                Toggle("Progress this week", isOn: Binding { !DashboardLayout.hidden(model.data.preferences).contains(.progress) } set: { v in model.change { DashboardLayout.setHidden(&$0.preferences, .progress, !v) } }).accessibilityIdentifier("progress-shown")
                Picker("Without one of your own", selection: $coverStyle) { Text("Artwork").tag("scenes"); Text("Color lines").tag("lines") }
            }
            if model.data.syncLink != nil {
                Section("Across your devices") { together(.theme, "Same theme everywhere"); together(.art, "Same course pictures everywhere") }
            }
        }
        .confirmationDialog("They look different now. Which should all your devices use?", isPresented: Binding { joining != nil } set: { if !$0 { joining = nil } }, titleVisibility: .visible, presenting: joining) { p in
            Button("This device’s") { model.change { $0.lookTogether(p, taking: false) } }
            Button("My other devices’") { model.change { $0.lookTogether(p, taking: true) } }
        }
        .formScreen(look).navigationTitle("Fine-tune").navigationBarTitleDisplayMode(.inline)
    }
    private func set(_ body: @escaping (inout LookState) -> Void) { model.change { var l = $0.preferences.look ?? LookState(); body(&l); $0.preferences.look = l } }
    private func tweak(_ body: (inout [String: JSONValue]) -> Void) {
        let id = look.id; var l = model.data.preferences.look ?? LookState(), tw: [String: JSONValue] = [:], b: [String: JSONValue] = [:]
        if case .object(let o)? = l.tweaks[id] { tw = o }; if case .object(let o)? = tw["background"] { b = o }
        body(&b); tw["background"] = .object(b); l.tweaks[id] = .object(tw); model.change { $0.preferences.look = l }
    }
}
