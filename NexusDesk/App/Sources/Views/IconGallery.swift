import SwiftUI
import UniformTypeIdentifiers
import NexusCore
import NexusArt

/// The Dock icon: the ones there are, or a picture of the student's own.
struct IconGallery: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var query: String
    @State private var crop: Crop?
    @State private var importing = false
    @State private var problem: String?
    private struct Crop: Identifiable { var id: String; var focus = ArtFocus() }

    var body: some View {
        let now = model.deskIcon, matches = model.data.preferences.deskIconMatches == true, own = model.data.preferences.pictures ?? []
        VStack(alignment: .leading, spacing: 24) {
            if query.isEmpty {
                HStack(spacing: 16) {
                    preview(now).frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(now?.asset != nil ? "Your picture" : (now?.icon ?? AppIcons.find(AppIcons.standard)!).name).font(desk.font(17, .semibold))
                        HStack(spacing: 14) {
                            Toggle("Match the theme", isOn: Binding { matches } set: { on in model.edit { $0.preferences.deskIconMatches = on ? true : nil } }).toggleStyle(.checkbox)
                            if now != nil { Button("Reset") { model.wear(icon: nil) } }
                        }
                    }
                    Spacer()
                }
                block("My pictures") {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        Button { importing = true } label: {
                            VStack(spacing: 8) { RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(desk.border, style: StrokeStyle(lineWidth: 1.5, dash: [5])).overlay { Image(systemName: "plus").font(.title2) }.aspectRatio(1, contentMode: .fit).padding(5); Text("Choose…").font(.system(size: 12, weight: .medium)) }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Choose a picture")
                        ForEach(own.filter { !$0.id.isEmpty }) { p in
                            let on = now?.asset == p.id
                            cell(p.name, on, { crop = Crop(id: p.id, focus: on ? now!.focus : ArtFocus()) }) { SquarePicture(id: p.id, focus: on ? now!.focus : ArtFocus()).clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous)) }
                        }
                    }
                    if let problem { Text(problem).font(.callout).foregroundStyle(desk.danger) }
                }
            }
            ForEach(AppIcons.shelves, id: \.self) { s in
                let list = AppIcons.search(query, shelf: s)
                if !list.isEmpty {
                    block(s) { LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(list) { i in cell(i.name, now == nil ? i.id == AppIcons.standard : now?.icon == i, { model.wear(icon: i.id == AppIcons.standard ? nil : DeskIcon(ref: "lib:" + i.id)) }) { IconPicture(i) } }
                    } }
                }
            }
            if AppIcons.search(query).isEmpty { Text("Nothing found. Try another word.").foregroundStyle(desk.muted).frame(maxWidth: .infinity, minHeight: 200) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { r in
            guard case .success(let url) = r else { return }
            problem = nil
            if model.keepPicture(at: url), let p = model.data.preferences.pictures?.first { crop = Crop(id: p.id) } else { problem = "“\(url.lastPathComponent)” could not be used." }
        }
        .sheet(item: $crop) { c in IconCrop(id: c.id, focus: c.focus).modifier(DeskThemed()) }
    }
    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 92, maximum: 116), spacing: 18, alignment: .top)] }
    private func block<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View { VStack(alignment: .leading, spacing: 12) { Text(title).font(desk.font(15, .semibold)); v() }.frame(maxWidth: .infinity, alignment: .leading) }
    @ViewBuilder private func preview(_ i: DeskIcon?) -> some View {
        if let id = i?.asset { SquarePicture(id: id, focus: i!.focus).clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous)) } else { IconPicture(i?.icon ?? AppIcons.find(AppIcons.standard)!) }
    }
    private func cell<V: View>(_ name: String, _ on: Bool, _ tap: @escaping () -> Void, @ViewBuilder _ picture: () -> V) -> some View {
        Button(action: tap) {
            VStack(spacing: 6) {
                picture().padding(5).overlay { if on { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(desk.accent, lineWidth: 3) } }
                    .overlay(alignment: .bottomTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(desk.bg, desk.accent) } }
                Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? desk.text : desk.muted).lineLimit(1)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The square of a picture an icon shows.
private struct SquarePicture: View {
    var id: String, focus: ArtFocus
    var body: some View {
        Color.white.aspectRatio(1, contentMode: .fit).overlay {
            GeometryReader { g in if let i = CoverCache.image(id) { let r = focus.frame(picture: i.size, in: g.size); Image(nsImage: i).resizable().interpolation(.high).frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY) } }
        }.clipped()
    }
}

private struct IconCrop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.dismiss) private var dismiss
    var id: String
    @State var focus: ArtFocus
    @State private var from: ArtFocus?
    var body: some View {
        VStack(spacing: 18) {
            GeometryReader { g in
                SquarePicture(id: id, focus: focus).clipShape(RoundedRectangle(cornerRadius: g.size.width * 0.2237, style: .continuous)).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1).onChanged { v in drag(v.translation, in: g.size) }.onEnded { _ in from = nil })
            }
            .frame(width: 260, height: 260).help("Drag to move it").accessibilityElement(children: .ignore).accessibilityLabel("The part of the picture that is shown")
            HStack(spacing: 10) { Image(systemName: "minus.magnifyingglass"); Slider(value: $focus.zoom, in: 1...3).accessibilityLabel("Zoom"); Image(systemName: "plus.magnifyingglass") }.foregroundStyle(desk.muted).frame(width: 260)
            HStack(alignment: .bottom, spacing: 20) { ForEach([64.0, 40, 24], id: \.self) { s in SquarePicture(id: id, focus: focus).frame(width: s, height: s).clipShape(RoundedRectangle(cornerRadius: s * 0.2237, style: .continuous)) } }.accessibilityHidden(true)
            HStack { Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction); Button("Use as Icon") { model.wear(icon: DeskIcon(ref: "asset:" + id, focus: focus)); dismiss() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 340).background(desk.bg).foregroundStyle(desk.text)
    }
    /// The picture stays under the pointer, however far it is enlarged.
    private func drag(_ by: CGSize, in size: CGSize) {
        guard let i = CoverCache.image(id) else { return }
        let f = from ?? focus; if from == nil { from = f }
        let r = f.frame(picture: i.size, in: size), roomX = Double(r.width - size.width), roomY = Double(r.height - size.height)
        focus = ArtFocus(x: roomX > 1 ? f.x - Double(by.width) * 100 / roomX : f.x, y: roomY > 1 ? f.y - Double(by.height) * 100 / roomY : f.y, zoom: f.zoom)
    }
}
