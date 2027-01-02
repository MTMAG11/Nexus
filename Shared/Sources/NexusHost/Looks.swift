import Foundation
import NexusCore

// Themes and artwork. A look is sent as numbers and colours that are already safe to read; the program only draws them.
extension Engine {
    /// What a theme id means now, with the student's own themes and settings. Nil: the one that is on.
    func theme(_ id: String?) -> ThemeSpec {
        var l = worn.look ?? LookState()
        if let id { l.theme = id == "system" ? nil : id; if Themes.builtin.first(where: { $0.id == id })?.art != nil { l.accent = nil } }
        return Themes.resolve(look: l, presets: data.presets, systemIsDark: dark)
    }
    var ground: String { theme(nil).color("bg") }
    /// A thing of the calendar: a to-do of no course and no project wears the accent.
    func itemInk(_ i: AgendaItem) -> String { i.colorHex == AgendaItem.plain ? theme(nil).color("accent") : ink(i.colorHex) }
    /// A course's colour, moved only as far as small text or a thin line needs to be seen on this theme.
    func ink(_ hex: String) -> String { ThemeInk.readable(hex, on: [ground], ratio: 2.2) }

    func lookView(_ t: ThemeSpec) -> Answer {
        let s = ThemeStyle(t), bg = t.color("bg"), top = t.color("surface"), side = t.color("sidebar")
        func ink(_ k: String, _ r: Double) -> String { ThemeInk.readable(t.color(k), on: [bg, top], ratio: r) }
        let accent = ink("accent", 4.5), wanted = worn.look?.theme ?? "system"
        var back: Answer?
        if t.background.enabled {
            let b = t.background; back = answer(["kind": b.kind, "opacity": b.opacity, "blur": b.blur, "angle": b.angle, "color": b.color, "color2": b.color2, "moves": b.animate])
            if b.kind == "library" { back!["art"] = art(b.media) } else if b.kind == "picture", let p = worn.look?.backgroundArt, p.hasPrefix("asset:") { back!["art"] = ["kind": "picture", "id": String(p.dropFirst(6))] }
        }
        return answer(["id": t.id, "name": t.name, "chosen": wanted, "dark": t.base == .dark, "ground": bg, "panel": top, "raised": t.color("surface2"), "ink": ink("text", 7), "quiet": ink("textMuted", 4.5), "line": t.color("border"),
                       "accent": accent, "onAccent": ThemeInk.contrast(accent, "#ffffff") >= ThemeInk.contrast(accent, "#111111") ? "#ffffff" : "#111111", "danger": ink("danger", 4.5), "warning": ink("warning", 4.5), "positive": ink("positive", 4.5),
                       "side": side, "sideInk": ThemeInk.readable(t.color("sidebarText"), on: [side], ratio: 4.5), "corner": s.panelCorner, "control": s.controlCorner, "border": s.line, "shadow": s.softShadow, "hardShadow": s.hardShadow, "panels": s.panel.rawValue,
                       "titles": s.title.rawValue, "selection": s.selection.rawValue, "texture": s.texture, "font": t.font, "headingFont": t.headingFont, "heading": t.headingWeight, "body": t.bodyWeight, "scale": t.fontScale, "space": t.space, "back": back, "art": t.art.flatMap { art($0.id) },
                       "ownAccent": worn.look?.accent, "density": worn.look?.density])
    }

    /// Where a picture comes from: a piece of the library by its file name, one of the small pixel scenes, or a picture that was added.
    func art(_ ref: String, _ focus: ArtFocus = ArtFocus()) -> Answer? {
        let bare = ref.hasPrefix("lib:") ? String(ref.dropFirst(4)) : ref; var o: Answer
        if let a = ArtLibrary.find(ref) ?? ArtLibrary.find("lib:" + bare) { o = ["kind": "art", "file": a.name, "title": a.title, "pixel": a.isPixel] }
        else if bare.hasPrefix("px-") { o = ["kind": "scene", "file": String(bare.dropFirst(3)), "pixel": true] }
        else if ref.hasPrefix("asset:") { o = ["kind": "picture", "id": String(ref.dropFirst(6))] } else { return nil }
        if focus != ArtFocus() { o["x"] = focus.x; o["y"] = focus.y; o["zoom"] = focus.zoom }
        return o
    }
    /// A course's picture: its own, or the one its world gives it, the same in every product.
    /// The picture the student gave this course, or is trying on it; none when it wears the theme's.
    func ownCover(_ c: Course) -> String? { let d = studio?.shown.dressed(c) ?? c, tried = studio?.shown.covers[c.id].map { !$0.ref.isEmpty }; return tried ?? data.hasOwnCover(c) ? d.cover ?? d.coverArt : nil }
    func cover(_ c: Course) -> Answer {
        var o: Answer?; let own = data.hasOwnCover(c), c = studio?.shown.dressed(c) ?? c, tried = studio?.shown.covers[c.id].map { !$0.ref.isEmpty }
        if tried ?? own { let f = ArtFocus(c.coverStyle); o = c.cover.flatMap { art($0, f) } ?? c.coverArt.flatMap { art($0, f) } }
        if o == nil { o = art(data.scene(for: c, in: theme(nil))) }
        var out = o ?? ["kind": "drawn"]; out["color"] = c.colorHex; return out
    }
    func themesView(_ q: Ask) -> Answer {
        let l = worn.look, own = data.presets.filter { $0.deletedAt == nil }.map { theme($0.presetID) }
        let list = ArtLibrary.themes(q.text("text") ?? "", collection: q.text("collection"), dark: q.flag("darkOnly"))
        func small(_ t: ThemeSpec) -> Answer { var o = lookView(t); o["starred"] = l?.isStarred("theme:" + t.id) == true; return o }
        return ["chosen": l?.theme ?? "system", "own": own.map(small), "themes": list.map(small), "collections": [["id": "nexus", "name": "Nexus"]] + ArtLibrary.collections.map { ["id": $0.id, "name": $0.name] }]
    }
    func artView(_ q: Ask) -> Answer {
        let l = data.preferences.look, t = q.text("text") ?? "", c = q.text("collection")
        func piece(_ ref: String, _ title: String, _ key: String) -> Answer { var o = art(ref) ?? [:]; o["ref"] = ref; o["title"] = title; o["key"] = key; o["starred"] = l?.isStarred(key) == true; return o }
        let made = c == "scenes" || c == "mine" ? [] : ArtLibrary.search(t, collection: c).map { piece("lib:" + $0.id, $0.title, $0.id) }
        let small = c == nil || c == "scenes" ? CourseScenes.search(t).map { piece($0.ref, $0.title, String($0.ref.dropFirst(4))) } : []
        let own = c == nil || c == "mine" ? (data.preferences.pictures ?? []).filter { ArtLibrary.matches($0.name, t) }.map { piece("asset:" + $0.id, $0.name, "") } : []
        return ["art": own + made + small, "collections": ArtLibrary.collections.map { ["id": $0.id, "name": $0.name] } + [["id": "scenes", "name": "Pixel scenes"], ["id": "mine", "name": "Mine"]]]
    }
    /// Puts a theme on. Courses without a picture of their own wear its family from then on.
    func wear(_ q: Ask) throws {
        let id = q.text("theme") ?? "system", t = theme(id)
        try dress(id == "system" ? "Theme: Automatic" : "Theme: \(t.name)") { d in
            if id == "system" { d.wear(nil) } else if Themes.builtin.contains(where: { $0.id == id }) { d.wear(t) } else { var l = d.preferences.look ?? LookState(); l.theme = id; d.preferences.look = l }
        }
    }
    func place(_ q: Ask) throws {
        let ref = q.text("art") ?? ""; guard art(ref) != nil || ref.isEmpty && studio != nil else { throw StoreError("That picture is not here.") }
        let ids = Set(q.texts("courses").compactMap(UUID.init(uuidString:))), f = ArtFocus(x: q.number("x") ?? 50, y: q.number("y") ?? 50, zoom: q.number("zoom") ?? 1)
        if studio != nil {
            let d = data, behind = q.flag("behind") == true, dark = dark
            studio?.adjust { s in
                for i in ids { s.covers[i] = .init(ref: ref, focus: f) }
                if behind, !ref.isEmpty { var x = d; x.preferences.look = s.look; x.place(ref, on: [], behindPages: true, systemIsDark: dark); s.look = x.preferences.look ?? s.look }
            }
            revision += 1; return
        }
        try change("Picture changed") { $0.place(ref, on: ids, focus: f, behindPages: q.flag("behind") ?? false, systemIsDark: dark) }
    }
    /// The finer settings of the theme that is on.
    func tune(_ q: Ask) throws {
        let worn = theme(nil)
        try dress { d in
            var l = d.preferences.look ?? LookState()
            if q.has("accent") { l.accent = q.text("accent").flatMap { ThemeTokens.isHex($0) ? $0 : nil } }
            if let s = q.text("density"), ThemeTokens.density.contains(s) { l.density = s }
            if let s = q.number("scale") { l.fontScale = min(1.5, max(0.8, s)) }
            if q.has("behind") || q.has("opacity") {
                let now = worn; var tw: [String: JSONValue] = [:], b: [String: JSONValue] = [:]
                if case .object(let o)? = l.tweaks[now.id] { tw = o }; if case .object(let o)? = tw["background"] { b = o }
                if let on = q.flag("behind") { b["enabled"] = .bool(on) }; if let o = q.number("opacity") { b["opacity"] = .number(min(1, max(0, o))) }
                tw["background"] = .object(b); l.tweaks[now.id] = .object(tw)
            }
            if q.flag("reset") == true { l.accent = nil; l.density = nil; l.fontScale = nil; l.tweaks[worn.id] = nil }
            d.preferences.look = l
        }
    }
    /// The program has made the picture small and taken out what the camera noted.
    func keepPicture(_ q: Ask) throws -> Answer {
        guard let home, let d = q.text("data").flatMap({ Data(base64Encoded: $0) }) else { throw StoreError("That is not a picture.") }
        let used = Set(data.courses.flatMap { [$0.cover, $0.coverArt] }.compactMap { $0 }.filter { $0.hasPrefix("asset:") }.map { String($0.dropFirst(6)) } + (data.preferences.pictures ?? []).map(\.id))
        do { let id = try PictureIntake.keep(d, in: home.appendingPathComponent("Assets"), inUse: used); let n = String((q.text("name") ?? "My picture").prefix(80)), at = now; try change { $0.keepPicture(OwnPicture(id: id, name: n, at: at)) }; return ["ref": "asset:" + id] }
        catch PictureIntake.Refused.full { throw StoreError("There is no room for another picture. Delete one you no longer use.") } catch PictureIntake.Refused.notAPicture { throw StoreError("That picture cannot be used. Choose a JPEG, PNG or GIF.") }
    }
}
