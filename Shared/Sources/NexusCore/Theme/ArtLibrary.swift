// Made by Artwork/pack.py from Artwork/catalog.json. Change that, not this.

/// One picture of the library: `lib:art-<name>` on a course.
public struct ArtItem: Identifiable, Hashable, Sendable { public var name: String, title: String, collection: String, tags: String; public var id: String { "art-" + name }; public var isPixel: Bool { collection == "pixel" } }

public enum ArtLibrary {
    public static let collections: [(id: String, name: String)] = [("cyberpunk", "Cyberpunk"), ("pixel", "Pixel Worlds"), ("cosmic", "Cosmic"), ("botanical", "Botanical"), ("retro", "Retro Computing"), ("cozy", "Cozy"), ("atmospheric", "Atmospheric"), ("minimal", "Minimal Studio")]
    public static let all: [ArtItem] = [
        ArtItem(name: "neon-alley", title: "Neon alley", collection: "cyberpunk", tags: "city rain night street signs pink reflections"),
        ArtItem(name: "sky-lanes", title: "Sky lanes", collection: "cyberpunk", tags: "city skyline traffic flying cars moon purple towers"),
        ArtItem(name: "hologram", title: "Hologram", collection: "cyberpunk", tags: "projector rings globe blue sci-fi light"),
        ArtItem(name: "data-core", title: "Data core", collection: "cyberpunk", tags: "servers tunnel computer lights blue teal"),
        ArtItem(name: "wet-glass", title: "Wet glass", collection: "cyberpunk", tags: "rain window bokeh night drops purple"),
        ArtItem(name: "signal-tower", title: "Signal tower", collection: "cyberpunk", tags: "radio antenna city fog teal waves"),
        ArtItem(name: "sky-islands", title: "Sky islands", collection: "pixel", tags: "floating house trees clouds waterfall pink game"),
        ArtItem(name: "crystal-cave", title: "Crystal cave", collection: "pixel", tags: "gems underground glow blue purple game"),
        ArtItem(name: "galleon", title: "Galleon", collection: "pixel", tags: "ship pirate sunset sea sails boat"),
        ArtItem(name: "moon-village", title: "Moon village", collection: "pixel", tags: "night houses cat stars lamps town"),
        ArtItem(name: "side-scroller", title: "Side-scroller", collection: "pixel", tags: "game run jump fox hills gems day"),
        ArtItem(name: "dungeon", title: "Dungeon door", collection: "pixel", tags: "torch slime chest castle game bricks"),
        ArtItem(name: "event-horizon", title: "Event horizon", collection: "cosmic", tags: "black hole space disc orange physics"),
        ArtItem(name: "ringed-giant", title: "Ringed giant", collection: "cosmic", tags: "planet saturn rings space purple"),
        ArtItem(name: "spiral", title: "Spiral galaxy", collection: "cosmic", tags: "stars milky way space blue"),
        ArtItem(name: "star-nursery", title: "Star nursery", collection: "cosmic", tags: "nebula clouds gas space orange blue"),
        ArtItem(name: "totality", title: "Totality", collection: "cosmic", tags: "eclipse sun moon corona space"),
        ArtItem(name: "ice-moon", title: "Ice moon", collection: "cosmic", tags: "planet mountains snow space blue"),
        ArtItem(name: "understory", title: "Understory", collection: "botanical", tags: "leaves jungle ferns palm green sun plants biology"),
        ArtItem(name: "lily-pond", title: "Lily pond", collection: "botanical", tags: "water lotus flowers pads green"),
        ArtItem(name: "hanami", title: "Hanami", collection: "botanical", tags: "cherry blossom spring pink sky petals"),
        ArtItem(name: "cathedral-wood", title: "Cathedral wood", collection: "botanical", tags: "forest trees light green rays"),
        ArtItem(name: "dahlia", title: "Dahlia", collection: "botanical", tags: "flower petals pink golden ratio math"),
        ArtItem(name: "meadow", title: "Poppy meadow", collection: "botanical", tags: "flowers grass wind field red spring"),
        ArtItem(name: "chrome", title: "Chrome", collection: "retro", tags: "spheres checkerboard raytraced 80s pink vaporwave"),
        ArtItem(name: "vector-hills", title: "Vector hills", collection: "retro", tags: "wireframe green grid terrain sun arcade"),
        ArtItem(name: "desktop-95", title: "Beige Box", collection: "retro", tags: "computer desktop 95 teal plasma cursor 90s"),
        ArtItem(name: "home-row", title: "Home row", collection: "retro", tags: "keyboard keys mechanical typing rgb"),
        ArtItem(name: "mixtape", title: "Mixtape", collection: "retro", tags: "cassette music tape stripes 80s orange"),
        ArtItem(name: "bulb-wall", title: "Bulb wall", collection: "retro", tags: "heart love lights marquee dots amber display"),
        ArtItem(name: "rainy-sill", title: "Rainy sill", collection: "cozy", tags: "cat lamp mug books window rain"),
        ArtItem(name: "knit", title: "Winter knit", collection: "cozy", tags: "sweater wool lights holiday red"),
        ArtItem(name: "hearth", title: "Hearth", collection: "cozy", tags: "fireplace fire warm logs brick"),
        ArtItem(name: "snow-globe", title: "Snow globe", collection: "cozy", tags: "winter village holiday snow glass"),
        ArtItem(name: "lanterns", title: "Lanterns", collection: "cozy", tags: "lake night festival lights water"),
        ArtItem(name: "tea-time", title: "Tea time", collection: "cozy", tags: "cup book table reading leaves english"),
        ArtItem(name: "cloud-sea", title: "Cloud sea", collection: "atmospheric", tags: "sunset sky above clouds flight orange"),
        ArtItem(name: "ridgelines", title: "Ridgelines", collection: "atmospheric", tags: "mountains mist fog blue forest"),
        ArtItem(name: "northern-lake", title: "Northern lake", collection: "atmospheric", tags: "aurora lights night reflection green"),
        ArtItem(name: "open-sea", title: "Open sea", collection: "atmospheric", tags: "ocean waves sunrise water"),
        ArtItem(name: "thunderhead", title: "Thunderhead", collection: "atmospheric", tags: "storm lightning cloud rain night weather"),
        ArtItem(name: "last-dune", title: "Last dune", collection: "atmospheric", tags: "desert sand sunset moon orange"),
        ArtItem(name: "still-life", title: "Still life", collection: "minimal", tags: "shapes sphere torus pastel studio geometry art"),
        ArtItem(name: "cut-paper", title: "Cut paper", collection: "minimal", tags: "layers craft hills trees sun clouds orange purple art"),
        ArtItem(name: "arcade", title: "Arcade", collection: "minimal", tags: "arches stairs architecture shadow pink blue"),
        ArtItem(name: "silk", title: "Silk", collection: "minimal", tags: "fabric purple waves soft abstract"),
        ArtItem(name: "zen-garden", title: "Zen garden", collection: "minimal", tags: "sand stones calm rake leaf"),
        ArtItem(name: "pendulums", title: "Pendulums", collection: "minimal", tags: "balls physics rainbow wave motion")
    ]
}
