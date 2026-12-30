import SwiftUI
import NexusCore
import NexusArt

/// Choose how Nexus Desk looks. The choices are the shared theme data, so while Nexus Extension is linked they apply there too.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk

    @AppStorage("coverStyle") private var coverStyle = "scenes"
    @State private var joining: LookSync.Part?
    private func together(_ p: LookSync.Part, _ name: String, _ off: String) -> some View {
        Toggle(isOn: Binding(get: { !model.data.preferences.isApart(p) }, set: { on in if !on { model.edit { $0.lookApart(p) } } else if model.data.looksDiffer(p) { joining = p } else { model.edit { $0.lookTogether(p, taking: true) } } })) {
            Text(name); if model.data.preferences.isApart(p) { Text(off).foregroundStyle(.secondary) }
        }
    }
    @State private var naming: Naming?
    @State private var nameText = ""
    @State private var confirmDelete: ThemePreset?
    @State private var publishing: ThemePreset?
    private enum Naming: Identifiable { case save, rename(String), duplicate(String)
        var id: String { switch self { case .save: return "save"; case .rename(let i): return "r" + i; case .duplicate(let i): return "d" + i } } }
    private var look: LookState { model.data.preferences.look ?? LookState() }
    private func edit(_ change: @escaping (inout LookState) -> Void) {
        model.edit { var l = $0.preferences.look ?? LookState(); change(&l); $0.preferences.look = l }
    }

    private var namingTitle: String {
        switch naming { case .save?: return "Name this theme"; case .rename?: return "Rename theme"; case .duplicate?: return "Name the copy"; case nil: return "" }
    }
    private var namingButton: String { if case .save? = naming { return "Save" }; if case .rename? = naming { return "Rename" }; return "Duplicate" }
    private func commitNaming() {
        switch naming {
        case .save?: model.savePreset(named: nameText, from: desk.spec)
        case .rename(let id)?: model.renamePreset(id, to: nameText)
        case .duplicate(let id)?: model.duplicatePreset(id, as: nameText)
        case nil: break
        }
        naming = nil
    }

    var body: some View {
        let presets = model.data.presets.filter { $0.deletedAt == nil }
        let chosen = look.theme ?? "system"
        Group {
            SwiftUI.Section("My themes") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 160), spacing: 12)], spacing: 12) {
                    ForEach(presets) { p in
                        let spec = Themes.resolve(look: { var l = LookState(); l.theme = p.presetID; return l }(), presets: [p], systemIsDark: false)
                        ThemeTile(name: p.name, spec: spec, selected: chosen == p.presetID) { edit { $0.theme = p.presetID } }
                            .contextMenu {
                                Button("Rename…") { nameText = p.name; naming = .rename(p.presetID) }
                                Button("Duplicate") { nameText = p.name; naming = .duplicate(p.presetID) }
                                Button("Export…") { model.exportPreset(p) }
                                if ServicePlace.service != nil { Button("Publish…") { publishing = p } }
                                Divider()
                                Button("Delete…", role: .destructive) { confirmDelete = p }
                            }
                    }
                }
                .padding(.vertical, 4).sheet(item: $publishing) { ShareThemeForm($0, account: model.devices.account) }
                HStack {
                    Button("Save Current Look as Theme…") { nameText = ""; naming = .save }
                    Button("Import Theme…") { model.importPreset() }
                    Spacer()
                }
                if presets.isEmpty { Hint("Right-click a theme to rename, duplicate, export or delete it.") }
                if LookSync.presetsWaiting(model.data) > 0 {
                    Hint("\(LookSync.presetsWaiting(model.data)) saved theme\(LookSync.presetsWaiting(model.data) == 1 ? " is" : "s are") waiting in Chrome: Nexus Desk keeps at most \(ThemeTokens.presetLimit). Delete one here to make room.")
                }
            }
            if model.data.syncLink != nil {
                SwiftUI.Section("Across your devices") {
                    together(.theme, "Same theme everywhere", "This Mac keeps its own theme.")
                    together(.art, "Same course pictures everywhere", "This Mac keeps its own pictures.")
                }
                .confirmationDialog("They look different now. Which should all your devices use?", isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } }), presenting: joining) { p in
                    Button("This Mac’s") { model.edit { $0.lookTogether(p, taking: false) } }
                    Button("My other devices’") { model.edit { $0.lookTogether(p, taking: true) } }
                }
            }
            SwiftUI.Section("Adjust") {
                HStack {
                    ColorPicker("Accent colour", selection: Binding(
                        get: { Color(hex: look.accent ?? desk.spec.color("accent")) },
                        set: { c in edit { $0.accent = c.hexString } }), supportsOpacity: false)
                    if look.accent != nil { Button("Use the theme’s") { edit { $0.accent = nil } }.buttonStyle(.link) }
                }
                Picker("Spacing", selection: Binding(get: { look.density ?? "comfortable" }, set: { v in edit { $0.density = v == "comfortable" ? nil : v } })) {
                    Text("Compact").tag("compact"); Text("Comfortable").tag("comfortable"); Text("Spacious").tag("spacious")
                }.pickerStyle(.segmented)
                Picker("Courses without a picture", selection: $coverStyle) { Text("Artwork").tag("scenes"); Text("Color").tag("lines") }
                LabeledContent("Text size") {
                    Slider(value: Binding(get: { look.fontScale ?? 1 }, set: { v in edit { $0.fontScale = abs(v - 1) < 0.02 ? nil : v } }), in: 0.85...1.3, step: 0.05).frame(width: 180)
                }
            }
        }
        .alert(namingTitle, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $nameText)
            Button("Cancel", role: .cancel) { naming = nil }
            Button(namingButton) { commitNaming() }
        }
        .confirmationDialog("Delete this theme?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), presenting: confirmDelete) { p in
            Button("Delete “\(p.name)”", role: .destructive) { model.deletePreset(p) }
        } message: { _ in Text("It is removed here and in Nexus Extension when they sync. Courses, grades and work are not touched.") }
    }
}

/// A small picture of a theme: its ground, a panel and its accent, in its own type.
private struct ThemeTile: View {
    @Environment(\.desk) private var desk
    var name: String
    var spec: ThemeSpec?
    var selected: Bool
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = spec ?? Themes.builtin.first { $0.id == (scheme == .dark ? "nexus-dark" : "nexus-light") }!
        let t = DeskTheme(s, following: spec == nil)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(t.bg)
                    HStack(spacing: 0) {
                        Rectangle().fill(t.sidebar).frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: min(t.cardRadius, 5), style: .continuous).fill(t.surface)
                                .overlay(alignment: .leading) { Capsule().fill(t.accent).frame(width: 18, height: 4).padding(.leading, 6) }
                                .frame(height: 16)
                            HStack(spacing: 3) { ForEach(["#3E8EDE", "#D9547A", "#E8912D", "#5FA05A"], id: \.self) { Capsule().fill(Color(hex: $0)).frame(height: 5) } }
                            RoundedRectangle(cornerRadius: min(t.cardRadius, 5), style: .continuous).fill(t.surface).frame(height: 12)
                        }.padding(6)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .frame(height: 66)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? desk.accent : Color.primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
                Text(name).font(t.make(12, selected ? .semibold : .regular, heading: false, boosted: false)).fontDesign(nil).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name + (selected ? ", selected" : ""))
    }
}

extension Color {
    /// `#rrggbb` in sRGB.
    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return String(format: "#%02x%02x%02x", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}
