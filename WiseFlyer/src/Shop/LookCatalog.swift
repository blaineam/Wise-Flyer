//
//  LookCatalog.swift
//  WiseFlyer
//
//  Everything the game sells, as plain data: endless levels, the packs with
//  their looks, and the one purchase that covers all of it, now and later.
//
//  Adding a pack: draw it (Tools/art), add a LookPack here, add its names to
//  Localizable.xcstrings and create the product in App Store Connect. The shop,
//  the preview and the ownership rules pick it up from this list, and owners of
//  everything, Player Won and Ultimate have it at once.
//

import Foundation

enum FlyerProduct {
    static let prefix = "com.cenode.TechyOwlFlyer."
    /// Levels past the free limit.
    static let endless = prefix + "endless"
    /// Endless levels and every pack, including packs added later.
    static let everything = prefix + "everything"

    static func pack(_ id: String) -> String { prefix + "pack." + id }

    /// One-time purchases, in the order the shop shows them.
    static var all: [String] { [everything, endless] + LookCatalog.packs.map(\.productID) }
}

enum LookKind: String, CaseIterable, Codable, Sendable {
    case map, bird, pipes, trail, fireworks
}

/// One choice in the shop. `name` is a key in the string catalog.
struct LookItem: Identifiable, Hashable, Sendable {
    let kind: LookKind
    let look: String
    let name: String
    var id: String { kind.rawValue + "." + look }
}

/// What is bought together. `title` and `pitch` are keys in the string catalog.
struct LookPack: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let pitch: String
    let items: [LookItem]
    var productID: String { FlyerProduct.pack(id) }
    var kind: LookKind { items[0].kind }

    init(_ id: String, _ kind: LookKind, title: String, pitch: String, _ looks: [(String, String)]) {
        self.id = id; self.title = title; self.pitch = pitch
        items = looks.map { LookItem(kind: kind, look: $0.0, name: $0.1) }
    }
}

enum LookCatalog {
    /// A map brings its own pipes, which can be used on any map.
    static let maps: [LookPack] = [
        LookPack("aurora", .map, title: "Aurora Peaks", pitch: "Northern lights over snowy mountains, with pillars of ice.", [("aurora", "Aurora Peaks")]),
        LookPack("coral", .map, title: "Coral Kingdom", pitch: "A sunken temple, glowing reefs and columns wrapped in coral.", [("coral", "Coral Kingdom")]),
        LookPack("neon", .map, title: "Neon City", pitch: "A rainy skyline under a giant pink sun, with pipes of light.", [("neon", "Neon City")]),
        LookPack("mesa", .map, title: "Sunset Mesa", pitch: "Red rock and blooming cactus at dusk, with carved totems.", [("mesa", "Sunset Mesa")]),
        LookPack("cloud", .map, title: "Cloud Castle", pitch: "A castle in the sky, hot air balloons and marble columns in bloom.", [("cloud", "Cloud Castle")]),
        LookPack("space", .map, title: "Star Harbor", pitch: "A moon base below a ringed planet, with humming reactors.", [("space", "Star Harbor")]),
    ]

    static let looks: [LookPack] = [
        LookPack("owlcolors", .bird, title: "Owl Colors", pitch: "The owl you know in eight new coats.", [
            ("owl_midnight", "Midnight"), ("owl_rose", "Rose"), ("owl_mint", "Mint"), ("owl_violet", "Violet"),
            ("owl_ember", "Ember"), ("owl_ice", "Ice"), ("owl_shadow", "Shadow"), ("owl_candy", "Candy")]),
        LookPack("flock", .bird, title: "Feathered Friends", pitch: "Six real birds, each with its own wingbeat.", [
            ("toucan", "Toucan"), ("cardinal", "Cardinal"), ("bluejay", "Blue Jay"),
            ("macaw", "Macaw"), ("snowy", "Snowy Owl"), ("puffin", "Puffin")]),
        LookPack("mythic", .bird, title: "Mythic Flock", pitch: "Six flyers no birdwatcher has ever logged.", [
            ("phoenix", "Phoenix"), ("dragon", "Little Dragon"), ("crane", "Paper Crane"),
            ("robo", "Robo Owl"), ("bat", "Night Bat"), ("galaxy", "Galaxy Owl")]),
        LookPack("pipes", .pipes, title: "Pipe Styles", pitch: "Six sets of pipes that go with any map.", [
            ("candy", "Candy Cane"), ("bamboo", "Bamboo"), ("castle", "Castle"),
            ("crystal", "Crystal"), ("gift", "Gift Wrap"), ("circuit", "Circuit")]),
        LookPack("trails", .trail, title: "Trails", pitch: "Leave something beautiful behind you.", [
            ("feathers", "Feathers"), ("stardust", "Stardust"), ("petals", "Petals"),
            ("bubbles", "Bubbles"), ("comet", "Comet"), ("snow", "Snowflakes")]),
        LookPack("fireworks", .fireworks, title: "Fireworks", pitch: "Six new ways to celebrate a medal.", [
            ("hearts", "Hearts"), ("stars", "Stars"), ("snowfall", "Snowfall"),
            ("blossom", "Blossom"), ("bubblepop", "Bubble Pop"), ("confetti", "Confetti")]),
    ]

    static let packs = maps + looks

    /// The free choice in each group, which is how the game has always looked.
    static func original(_ kind: LookKind) -> LookItem {
        switch kind {
        case .map: LookItem(kind: .map, look: FlightLook.original, name: "Night Town")
        case .bird: LookItem(kind: .bird, look: FlightLook.original, name: "Barn Owl")
        case .pipes: LookItem(kind: .pipes, look: Loadout.matchMap, name: "Match the map")
        case .trail: LookItem(kind: .trail, look: Loadout.noTrail, name: "No trail")
        case .fireworks: LookItem(kind: .fireworks, look: FlightLook.original, name: "Classic")
        }
    }

    static func packs(_ kind: LookKind) -> [LookPack] { packs.filter { $0.kind == kind } }

    /// The pack a look comes in; nil for the free ones.
    static func pack(of item: LookItem) -> LookPack? { packs.first { $0.items.contains(item) } }
}

/// Names and sentences that are looked up by key, because the catalog above is plain data.
enum FlyerText {
    static func of(_ key: String) -> String { NSLocalizedString(key, comment: "") }

    /// What a purchase is called on a button.
    static func name(of productID: String) -> String {
        switch productID {
        case FlyerProduct.everything: of("Everything")
        case FlyerProduct.endless: of("Endless levels")
        default: of(LookCatalog.packs.first { $0.productID == productID }?.title ?? "")
        }
    }
}
