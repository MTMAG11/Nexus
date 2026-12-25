import AppKit
import SwiftUI
import NexusCore
import NexusArt

/// The icon in the Dock and the app switcher while Nexus Desk is open. The app itself is never written to: its signature covers its icon,
/// so when Desk is closed the Mac shows the one it came with.
@MainActor enum DockIcon {
    private static var shown: Key?
    private static var watch: NSKeyValueObservation?
    private struct Key: Equatable { var icon: DeskIcon?, dark: Bool }
    /// The Mac's own setting. A theme changes the windows and not the app, so this is not the look of any one window.
    static var dark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    static func wear(_ model: AppModel) {
        if watch == nil { watch = NSApp.observe(\.effectiveAppearance) { [weak model] _, _ in Task { @MainActor in if let model { wear(model) } } } }
        let key = Key(icon: model.deskIcon, dark: dark)
        guard key != shown else { return }
        shown = key
        guard let icon = key.icon else { NSApp.applicationIconImage = nil; return }
        Task {
            let image = await draw(icon, dark: key.dark)
            if shown == key { NSApp.applicationIconImage = image }        // nil, the app's own, when its picture is gone
        }
    }

    /// The square of a picture that is shown, in the shape and with the margin the Mac's icons have.
    static func draw(_ icon: DeskIcon, dark: Bool) async -> NSImage? {
        let side = 512.0, body = side * 824 / 1024, box = CGRect(x: (side - body) / 2, y: (side - body) / 2, width: body, height: body)
        guard let c = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        if let i = icon.icon {
            guard let art = await ArtStills.load(i.id, dark ? .darkIcon : .icon) else { return nil }
            c.setShadow(offset: CGSize(width: 0, height: -5), blur: 10, color: CGColor(gray: 0, alpha: 0.3)); c.draw(art, in: box)
        } else {
            guard let id = icon.asset, let picture = CoverCache.image(id), let image = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            let shape = Path(roundedRect: box, cornerRadius: body * 0.2237, style: .continuous).cgPath
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -5), blur: 10, color: CGColor(gray: 0, alpha: 0.3)); c.setFillColor(CGColor(gray: 1, alpha: 1)); c.addPath(shape); c.fillPath(); c.restoreGState()
            c.addPath(shape); c.clip()
            let r = icon.focus.frame(picture: CGSize(width: image.width, height: image.height), in: box.size)
            c.draw(image, in: CGRect(x: box.minX + r.minX, y: box.maxY - r.maxY, width: r.width, height: r.height))        // up is up here
        }
        return c.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side / 2, height: side / 2)) }
    }
}

extension AppModel {
    /// The icon to show: the one that goes with the theme, the one that was picked, or nil for the app's own.
    var deskIcon: DeskIcon? {
        guard data.preferences.deskIconMatches == true else { return data.preferences.deskIcon }
        let i = AppIcons.matching(Themes.resolve(look: data.preferences.look, presets: data.presets, systemIsDark: DockIcon.dark))
        return i.id == AppIcons.standard ? nil : DeskIcon(ref: "lib:" + i.id)
    }
    func wear(icon: DeskIcon?) { edit { $0.preferences.deskIcon = icon; $0.preferences.deskIconMatches = nil } }
}
