import SwiftUI
import NexusCore
import NexusArt

/// Customizing, as the extension has it: subjects at the left, their options beside them, and the student's own page, live, in the rest of the window.
struct StudioPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        if let s = model.studio {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    VStack(spacing: 4) {
                        ForEach(Studio.Subject.allCases) { x in
                            let on = s.subject == x
                            Button { model.studio?.subject = x } label: {
                                VStack(spacing: 4) { Image(systemName: x.icon).font(.system(size: 16, weight: .medium)).frame(height: 20); Text(x.rawValue).font(.system(size: 10.5, weight: .medium)) }
                                    .frame(width: 72, height: 54).foregroundStyle(on ? desk.accentInk : desk.muted).background(on ? desk.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        }
                        Spacer()
                    }.padding(.horizontal, 8).padding(.top, 14)
                    Rectangle().fill(desk.border).frame(width: 1)
                    Group {
                        switch s.subject {
                        case .themes: StudioThemes()
                        case .colors: StudioColors()
                        case .covers: StudioCovers()
                        case .background: StudioBackground()
                        case .type: StudioType()
                        case .motion: StudioMotion()
                        case .home: StudioHome()
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                Rectangle().fill(desk.border).frame(height: 1)
                HStack(spacing: 6) {
                    icon("arrow.uturn.backward", "Undo", s.run.past.isEmpty) { model.studio?.run.undo() }
                    icon("arrow.uturn.forward", "Redo", s.run.future.isEmpty) { model.studio?.run.redo() }
                    Image(systemName: "rectangle.on.rectangle").font(.system(size: 13, weight: .medium)).frame(width: 30, height: 28).foregroundStyle(s.run.past.isEmpty ? desk.muted.opacity(0.4) : desk.text).contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: 60) {} onPressingChanged: { model.studio?.run.comparing = $0 }.help("Hold to see what it was").accessibilityLabel("Show what it was")
                    Spacer()
                    Button("Cancel") { model.closeStudio(keep: false) }.keyboardShortcut(.cancelAction).buttonStyle(.plain).foregroundStyle(desk.muted).padding(.horizontal, 10)
                    Button("Done") { model.closeStudio(keep: true) }.keyboardShortcut(.defaultAction).buttonStyle(MainPill())
                }.padding(.horizontal, 12).padding(.vertical, 10)
            }.background(desk.surface).foregroundStyle(desk.text)
        }
    }
    private func icon(_ n: String, _ name: String, _ off: Bool, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: n).font(.system(size: 13, weight: .medium)).frame(width: 30, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(off).opacity(off ? 0.35 : 1).help(name).accessibilityLabel(name) }
}

/// One subject's page: its title, then its options.
private struct StudioPage<V: View>: View {
    @Environment(\.desk) private var desk
    var title: String
    @ViewBuilder var content: V
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 18) { Text(title).font(.system(size: 17, weight: .semibold)); content }.padding(16).frame(maxWidth: .infinity, alignment: .leading) } }
}
private struct StudioLabel: View { @Environment(\.desk) private var desk; var text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(desk.muted) } }
private struct StudioChip: View {
    @Environment(\.desk) private var desk
    var name: String, on: Bool, tap: () -> Void
    var body: some View { Button(action: tap) { Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? desk.bg : desk.text).padding(.horizontal, 11).padding(.vertical, 5).background(on ? desk.text : desk.surface2, in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []) }
}
private struct StudioSearch: View {
    @Environment(\.desk) private var desk
    @Binding var text: String; var prompt: String
    var body: some View { HStack(spacing: 7) { Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(desk.muted); TextField("Search", text: $text, prompt: Text(prompt)).textFieldStyle(.plain).font(.system(size: 13)) }.padding(.horizontal, 10).frame(height: 30).background(desk.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous)) }
}

// MARK: Themes

private struct StudioThemes: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var query = ""
    @State private var which = "all"
    var body: some View {
        let look = model.studio?.draft.look ?? LookState(), worn = look.theme ?? "system"
        let own = model.data.presets.filter { $0.deletedAt == nil && ArtLibrary.matches($0.name, query) }.map(\.presetID)
        let made = ArtLibrary.themes(query, dark: which == "dark" ? true : which == "light" ? false : nil).map(\.id)
        let list = switch which { case "yours": own; case "stars": made.filter { look.isStarred("theme:" + $0) }; case "all": (query.isEmpty ? ["system"] : []) + own + made; default: made }
        StudioPage(title: "Themes") {
            StudioSearch(text: $query, prompt: "Space, cozy, dark…")
            HStack(spacing: 6) { ForEach([("all", "All"), ("light", "Light"), ("dark", "Dark"), ("stars", "Favorites"), ("yours", "Yours")], id: \.0) { k, n in StudioChip(name: n, on: which == k) { which = k } } }.fixedSize()
            if list.isEmpty { Text(which == "stars" ? "Star a theme and it is here." : which == "yours" ? "Themes you save, import or get from others are here. Appearance in Settings has those." : "Nothing found. Try another word.").font(.system(size: 13)).foregroundStyle(desk.muted) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 16) {
                ForEach(list, id: \.self) { id in
                    StudioTheme(id: id, on: worn == id) {
                        model.adjust { d in d.look.theme = id; if Themes.builtin.first(where: { $0.id == id })?.art != nil { d.look.accent = nil } }
                    }
                }
            }
            Button { if let t = made.filter({ $0 != worn }).randomElement() { model.adjust { $0.look.theme = t; $0.look.accent = nil } } } label: { Label("Surprise me", systemImage: "shuffle") }.controlSize(.large)
        }
    }
}

/// A theme seen as the page it makes: its side bar, its pictures on courses, its type.
struct ThemePage: View {
    var spec: ThemeSpec, following = false
    var body: some View {
        let t = DeskTheme(spec, following: following), art = Worlds.pictures(Worlds.familyOf(spec)), r = min(5, t.cardRadius * 0.5), lead = art.firstIndex(of: spec.id).map { [art[$0]] + art.enumerated().filter { $0.element != spec.id }.map(\.element) } ?? art
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) { ForEach(0..<5, id: \.self) { i in Capsule().fill(i == 0 ? t.accent : t.sidebarText.opacity(0.45)).frame(width: 13, height: 3.5) } }.padding(6).frame(maxHeight: .infinity, alignment: .top).background(t.sidebar)
            VStack(alignment: .leading, spacing: 5) {
                Text("Today").font(t.make(11, .semibold, heading: true, boosted: false)).fontDesign(nil).foregroundStyle(t.text).lineLimit(1)
                HStack(spacing: 2) { ForEach(["#2F7D5B", "#C2410C", "#4338CA", "#B3315C"], id: \.self) { Capsule().fill(Color(hex: $0)).frame(height: 2.5) } }
                Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(0..<2, id: \.self) { row in GridRow { ForEach(0..<2, id: \.self) { col in
                        VStack(spacing: 0) { if let a = ArtLibrary.find(ArtItem.id(lead[(row * 2 + col) % lead.count])) { ArtPicture(a) } else { t.surface2 }; HStack { Capsule().fill(t.text.opacity(0.6)).frame(width: 22, height: 2.5); Spacer(minLength: 0) }.padding(4).background(t.surface) }
                            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(t.border, lineWidth: 0.5))
                    } } }
                }
            }.padding(7)
        }.background(t.bg)
    }
}

private struct StudioTheme: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var id: String, on: Bool, wear: () -> Void
    @State private var hover = false
    var body: some View {
        let spec = Themes.resolve(look: { var l = LookState(); l.theme = id; return l }(), presets: model.data.presets, systemIsDark: MacLook.shared.isDark), key = "theme:" + id, star = model.isStarred(key)
        VStack(alignment: .leading, spacing: 6) {
            Button(action: wear) { ThemePage(spec: spec, following: id == "system").frame(height: 108).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? desk.accent : hover ? desk.muted : desk.border, lineWidth: on ? 2.5 : 1)).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(model.themeName(id)).accessibilityAddTraits(on ? .isSelected : [])
            HStack(spacing: 4) {
                Text(model.themeName(id)).font(.system(size: 12.5, weight: .medium)).lineLimit(1).accessibilityHidden(true); Spacer(minLength: 2)
                if id != "system", hover || star { Button { model.star(key) } label: { Image(systemName: star ? "star.fill" : "star").font(.system(size: 11)).foregroundStyle(star ? Theme.warm : desk.muted) }.buttonStyle(.plain).accessibilityLabel(star ? "Remove the star" : "Star") }
            }
        }.onHover { hover = $0 }
    }
}

// MARK: Colors, text, background, motion

private struct StudioColors: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    private static let some = ["#5550d6", "#2563eb", "#0e7490", "#0f766e", "#2f7d5b", "#8a6d00", "#c2410c", "#be123c", "#be185d", "#7e22ce", "#475569", "#111111"]
    var body: some View {
        let now = model.studio?.draft.look.accent
        StudioPage(title: "Colors") {
            StudioLabel("Accent, for buttons and for where you are")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                ForEach(Self.some, id: \.self) { h in Button { model.adjust { $0.look.accent = h } } label: { Circle().fill(Color(hex: h)).frame(width: 32, height: 32).overlay(Circle().strokeBorder(.white, lineWidth: now == h ? 2 : 0).padding(3)).overlay(Circle().strokeBorder(now == h ? desk.accent : .primary.opacity(0.1), lineWidth: now == h ? 2 : 1)) }.buttonStyle(.plain).accessibilityLabel("Accent \(h)") }
            }
            ColorPicker("Any color", selection: Binding(get: { Color(hex: now ?? desk.spec.color("accent")) }, set: { c in model.adjust { $0.look.accent = c.hexString } }), supportsOpacity: false)
            Button("Use the theme’s") { model.adjust { $0.look.accent = nil } }.disabled(now == nil)
            Divider()
            StudioLabel("Your courses keep their own colors. Press a course’s ⋯ to change one.")
        }
    }
}

private struct StudioType: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let l = model.studio?.draft.look ?? LookState()
        StudioPage(title: "Text and spacing") {
            StudioLabel("Text size")
            HStack { Text("A").font(.system(size: 12)); Slider(value: Binding(get: { l.fontScale ?? 1 }, set: { v in let v = (v * 20).rounded() / 20; model.adjust { $0.look.fontScale = abs(v - 1) < 0.02 ? nil : v } }), in: 0.85...1.3).accessibilityLabel("Text size"); Text("A").font(.system(size: 19)) }
            StudioLabel("Spacing")
            Picker("Spacing", selection: Binding(get: { l.density ?? "comfortable" }, set: { v in model.adjust { $0.look.density = v == "comfortable" ? nil : v } })) { Text("Compact").tag("compact"); Text("Normal").tag("comfortable"); Text("Roomy").tag("spacious") }.pickerStyle(.segmented).labelsHidden()
        }
    }
}

private struct StudioMotion: View {
    @AppStorage("coverMotion") private var motion = "always"
    @AppStorage("confetti") private var confetti = true
    @AppStorage("coverStyle") private var style = "scenes"
    var body: some View {
        StudioPage(title: "Motion") {
            StudioLabel("Course pictures move")
            Picker("Course pictures", selection: $motion) { Text("Always").tag("always"); Text("When pointed at").tag("hover"); Text("Never").tag("never") }.pickerStyle(.segmented).labelsHidden()
            Toggle("Confetti when you finish something", isOn: $confetti).toggleStyle(.switch)
            StudioLabel("Everything rests while you’re in another app, on Low Power Mode and with Reduce Motion.")
            Divider()
            StudioLabel("Courses without a picture of their own")
            Picker("Without a picture", selection: $style) { Text("Artwork").tag("scenes"); Text("Just their color").tag("lines") }.pickerStyle(.segmented).labelsHidden()
        }
    }
}

private struct StudioBackground: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var query = ""
    private func set(_ change: (inout [String: JSONValue]) -> Void) {
        let now = desk.spec
        model.adjust { d in
            var tw: [String: JSONValue] = [:], b: [String: JSONValue] = [:]
            if case .object(let o)? = d.look.tweaks[now.id] { tw = o }; if case .object(let o)? = tw["background"] { b = o }
            change(&b); tw["background"] = .object(b); d.look.tweaks[now.id] = .object(tw)
        }
    }
    var body: some View {
        let b = desk.spec.background, strong = desk.isDark ? 0.25 : 0.16
        StudioPage(title: "Background") {
            Toggle("A picture behind the pages", isOn: Binding(get: { b.enabled }, set: { on in set { x in x["enabled"] = .bool(on); if on, b.media.isEmpty, x["media"] == nil { x["kind"] = .string("library"); x["media"] = .string(ArtItem.id(Worlds.pictures(Worlds.familyOf(desk.spec)).first ?? "")); x["opacity"] = .number(strong) } } })).toggleStyle(.switch)
            if b.enabled { HStack { StudioLabel("How strong"); Slider(value: Binding(get: { b.opacity }, set: { v in set { $0["opacity"] = .number((v * 50).rounded() / 50) } }), in: 0.05...0.7).accessibilityLabel("How strong") } }
            StudioSearch(text: $query, prompt: "Rain, flowers, city…")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ArtLibrary.search(query)) { a in PictureTile(art: a, on: b.enabled && b.media == a.id) { set { x in x["enabled"] = .bool(true); x["kind"] = .string("library"); x["media"] = .string(a.id); x["opacity"] = .number(b.enabled ? b.opacity : strong) } } }
            }
        }
    }
}

private struct PictureTile: View {
    @Environment(\.desk) private var desk
    var art: ArtItem, on: Bool, tap: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: tap) { ArtPicture(art, plays: hover).frame(height: 62).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? desk.accent : hover ? desk.muted : .clear, lineWidth: on ? 2.5 : 1)).contentShape(Rectangle()) }
            .buttonStyle(.plain).onHover { hover = $0 }.help(art.title).accessibilityLabel(art.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Covers

private struct StudioCovers: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var chosen: UUID?
    @State private var query = ""
    var body: some View {
        let courses = model.sidebarCourses, id = chosen ?? courses.first?.id, course = courses.first { $0.id == id }
        StudioPage(title: "Covers") {
            if let id, let course {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                    ForEach(courses) { c in
                        Button { chosen = c.id } label: {
                            VStack(alignment: .leading, spacing: 3) { CoverView(course: c, still: true).frame(height: 36).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(c.id == id ? desk.accent : .clear, lineWidth: 2)); Text(model.courseLabel(c)).font(.system(size: 11, weight: c.id == id ? .semibold : .regular)).lineLimit(1) }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(c.id == id ? .isSelected : [])
                    }
                }
                Divider()
                let shown = model.dressed(course), own = model.data.hasOwnCover(shown)
                if own, let ref = shown.cover {
                    HStack { StudioLabel("Zoom"); Slider(value: Binding(get: { ArtFocus(shown.coverStyle).zoom }, set: { v in var f = ArtFocus(shown.coverStyle); f.zoom = v; model.adjust { $0.covers[id] = .init(ref: ref, focus: f) } }), in: 1...3).accessibilityLabel("Zoom") }
                    Button("Use the theme’s picture") { model.adjust { $0.covers[id] = .init(ref: "") } }
                }
                StudioSearch(text: $query, prompt: "Rain, flowers, city…")
                let mine = query.isEmpty ? model.data.preferences.pictures ?? [] : []
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(mine) { p in
                        let c: Course = { var x = Course(name: p.name, colorHex: course.colorHex); x.cover = "asset:" + p.id; return x }()
                        Button { model.adjust { $0.covers[id] = .init(ref: "asset:" + p.id) } } label: { CoverView(course: c, still: true).frame(height: 62).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)) }.buttonStyle(.plain).accessibilityLabel(p.name)
                    }
                    ForEach(ArtLibrary.search(query)) { a in PictureTile(art: a, on: shown.cover == "lib:" + a.id) { model.adjust { $0.covers[id] = .init(ref: "lib:" + a.id) } } }
                }
                StudioLabel("Pictures of your own are added in Settings, Appearance.")
            } else { Text("Your courses come first. Sign in to Schoology and they show up here.").font(.system(size: 13)).foregroundStyle(desk.muted) }
        }
    }
}

// MARK: Home

private struct StudioHome: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var body: some View {
        let p = model.homePreferences, order = HomeBlock.deskOrder(p)
        StudioPage(title: "Today") {
            StudioLabel("Switch parts on and off, and drag them where you want them.")
            List {
                ForEach(order) { s in
                    HStack {
                        Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(desk.muted)
                        Text(s.title).font(.system(size: 13)).foregroundStyle(s.isShown(p) ? desk.text : desk.muted); Spacer()
                        if s.section != nil { Toggle(s.title, isOn: Binding(get: { s.isShown(p) }, set: { on in model.home { s.show(on, in: &$0) } })).labelsHidden().toggleStyle(.switch).controlSize(.mini) }
                    }.padding(.vertical, 3).listRowSeparator(.hidden).listRowBackground(Color.clear)
                    .accessibilityAction(named: "Move up") { move(s, -1) }.accessibilityAction(named: "Move down") { move(s, 1) }
                }.onMove { from, to in var l = order; l.move(fromOffsets: from, toOffset: to); model.home { HomeBlock.arrange(l, in: &$0) } }
            }.listStyle(.plain).scrollContentBackground(.hidden).scrollDisabled(true).frame(height: CGFloat(order.count) * 34 + 8).padding(.horizontal, -8)
            StudioLabel("In the to-do list")
            ForEach(TodoPart.allCases) { t in HStack { Text(t.title).font(.system(size: 13)); Spacer(); Toggle(t.title, isOn: Binding(get: { t.isShown(p, desk: true) }, set: { on in model.home { t.show(on, in: &$0) } })).labelsHidden().toggleStyle(.switch).controlSize(.mini) } }
            Toggle("Everything in one column", isOn: Binding(get: { p.dashboardOneColumn ?? false }, set: { on in model.home { $0.dashboardOneColumn = on ? true : nil } })).toggleStyle(.switch)
            HStack { StudioLabel("Progress"); Spacer(); DeskTabs(Binding(get: { ProgressLook.of(p) }, set: { k in model.home { $0.progressKind = k == .rings ? nil : k.rawValue } }), ProgressLook.allCases.map { ($0, $0.title) }) }
            Button("Back to the usual layout") { model.home { DashboardLayout.reset(&$0); $0.progressKind = nil } }
        }
    }
    private func move(_ b: HomeBlock, _ n: Int) { model.home { p in let at = HomeBlock.deskOrder(p).firstIndex(of: b) ?? 0; HomeBlock.move(b, to: at + n, in: &p, desk: true) } }
}
