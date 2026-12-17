import SwiftUI
import NexusCore

/// Choose how Nexus Desk looks. The choices are the shared theme data, so while Nexus Extension is linked they apply there too.
struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk

    private var look: LookState { model.data.preferences.look ?? LookState() }
    private func edit(_ change: @escaping (inout LookState) -> Void) {
        model.edit { var l = $0.preferences.look ?? LookState(); change(&l); $0.preferences.look = l }
    }

    var body: some View {
        let presets = model.data.presets.filter { $0.deletedAt == nil }
        let chosen = look.theme ?? "system"
        Group {
            SwiftUI.Section("Theme") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 160), spacing: 12)], spacing: 12) {
                    ThemeTile(name: "Match the Mac", spec: nil, selected: chosen == "system") { edit { $0.theme = nil } }
                    ForEach(Themes.builtin) { t in
                        ThemeTile(name: t.name, spec: t, selected: chosen == t.id) { edit { $0.theme = t.id } }
                    }
                    ForEach(presets) { p in
                        let spec = Themes.resolve(look: { var l = LookState(); l.theme = p.presetID; return l }(), presets: [p], systemIsDark: false)
                        ThemeTile(name: p.name, spec: spec, selected: chosen == p.presetID) { edit { $0.theme = p.presetID } }
                    }
                }
                .padding(.vertical, 4)
                if model.data.syncLink != nil {
                    Label("Your theme is shared with Nexus Extension.", systemImage: "arrow.triangle.2.circlepath").font(.callout).foregroundStyle(.secondary)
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
                LabeledContent("Text size") {
                    Slider(value: Binding(get: { look.fontScale ?? 1 }, set: { v in edit { $0.fontScale = abs(v - 1) < 0.02 ? nil : v } }), in: 0.85...1.3, step: 0.05).frame(width: 180)
                }
            }
        }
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
                Text(name).font(.system(size: 12, weight: selected ? .semibold : .regular, design: t.design)).lineLimit(1)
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
