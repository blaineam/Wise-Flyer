//
//  FlyerPaywallView.swift
//  WiseFlyer
//
//  Everything Wise Flyer sells, on the shared graphic plans screen of
//  MillerSuite. This file brings the game's own art and words; the layout, the
//  buy panel and the App Review wording are the package's.
//

import MillerSuite
import SwiftUI
import UIKit

struct FlyerPaywallView: View {
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://wemiller.com/privacy/")!

    /// The purchase behind whatever the player tapped; nil selects "Everything".
    var focus: String?
    let onClose: () -> Void

    @State private var store = SuiteCombinedShowcaseStore(
        own: FlyerShop.shared,
        bundles: SuiteModelShowcaseStore(model: SuiteShop.shared.paywall) { id, _ in
            SuiteGate.includes(planID: id, owned: SuiteShop.shared.owned)
        })

    var body: some View {
        SuiteShowcaseView(store: store, content: FlyerPaywall.content(), style: FlyerPaywall.style, focus: focus,
                          onBought: { _ in onClose() }, member: SuiteShop.shared.owned.tier != nil)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("paywall.screen")
    }
}

@MainActor
enum FlyerPaywall {
    static let style = SuiteShowcaseStyle(always: .dark, SuiteTheme(
        background: ["#0A0530", "#140A45"], surface: "#1E1460", surfaceStroke: "#3A2C8C", accent: ["#FF5F8F", "#FF7A4D"],
        textPrimary: "#FFFFFF", textSecondary: "#C2BBF0", onAccent: "#1A0633", cornerRadius: 20, titleDesign: .rounded))

    static func content() -> SuiteShowcaseContent {
        SuiteShowcaseContent(
            appName: "Wise Flyer",
            headline: String(localized: "The sky doesn't end at 25"),
            subheadline: String(localized: "Fly on forever, with the birds, trails and skies you pick."),
            hero: AnyViewBox(FlyerHero()),
            sections: sections,
            featured: [FlyerProduct.endless, FlyerProduct.everything],
            preselected: FlyerProduct.everything,
            bundles: [playerWon, millerSuite, ultimate],
            freeNote: String(localized: "Free for everyone: levels 1 to 25 as often as you like, and every match with friends."),
            supportNote: String(localized: "Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the app keeps working either way."),
            termsURL: FlyerPaywallView.termsURL, privacyURL: FlyerPaywallView.privacyURL)
    }

    private static var sections: [SuiteShowcaseContent.Section] {
        let endless = SuiteShowcaseContent.Card(
            title: String(localized: "Endless levels"),
            detail: String(localized: "Keep going past 25, for gold, platinum and as far as you can stay up."),
            prices: [SuiteShowcaseContent.Price(FlyerProduct.endless)],
            art: AnyViewBox(PixelFill("art_endless", wide: "art_endless_wide")))
        let everything = SuiteShowcaseContent.Card(
            title: String(localized: "Everything"),
            detail: String(localized: "All of this in one payment, and every pack I add later."),
            prices: [SuiteShowcaseContent.Price(FlyerProduct.everything)],
            artHeight: 250,
            art: AnyViewBox(PixelFill("art_everything", wide: "art_everything_wide")))
        return [
            .card(endless),
            .shelf(title: String(localized: "Make it yours"),
                   detail: String(localized: "New birds, colors, pipes, trails and fireworks. Each pack is yours to keep."),
                   packs: LookCatalog.looks.map { pack($0) }),
            .grid(title: String(localized: "New skies"),
                  detail: String(localized: "Pick one, or let the game surprise you every round. Each brings its own pipes."),
                  packs: LookCatalog.maps.map { pack($0) }),
            .card(everything),
        ]
    }

    private static var playerWon: SuiteShowcaseContent.Bundle {
        let colors = [Color(red: 1.0, green: 0.37, blue: 0.62), Color(red: 0.48, green: 0.25, blue: 0.88)]
        return SuiteShowcaseContent.Bundle(
            tier: .playerWon, title: "Player Won",
            detail: String(localized: "Everything in every game I make."),
            art: AnyViewBox(IconWall(families: ["games"], colors: colors)))
    }

    private static var millerSuite: SuiteShowcaseContent.Bundle {
        let colors = [Color(red: 0.06, green: 0.55, blue: 0.70), Color(red: 0.20, green: 0.30, blue: 0.82)]
        return SuiteShowcaseContent.Bundle(
            tier: .suite, title: "Miller Suite",
            detail: String(localized: "Everything in every utility app I make."),
            art: AnyViewBox(IconWall(families: ["utilities"], colors: colors)))
    }

    private static var ultimate: SuiteShowcaseContent.Bundle {
        let colors = [Color(red: 0.20, green: 0.42, blue: 0.96), Color(red: 0.52, green: 0.26, blue: 0.90)]
        return SuiteShowcaseContent.Bundle(
            tier: .ultimate, title: "Ultimate",
            detail: String(localized: "Every game and every app I make."),
            art: AnyViewBox(IconWall(families: ["games", "utilities"], colors: colors)))
    }

    private static func pack(_ pack: LookPack) -> SuiteShowcaseContent.Pack {
        .init(productID: pack.productID, title: FlyerText.of(pack.title), art: AnyViewBox(PackArt(pack: pack)))
    }
}

/// Fills its frame with the game's pixel art.
struct PixelFill: View {
    let name: String
    /// A second drawing for iPad widths. Both are wider than their card, so only scenery is trimmed.
    let wide: String?
    init(_ name: String, wide: String? = nil) { self.name = name; self.wide = wide }
    var body: some View {
        GeometryReader { g in
            Color.clear.overlay { PixelImage(g.size.width >= 520 ? wide ?? name : name).scaledToFill() }.clipped()
        }
    }
}

/// The owl in front of a full moon, stardust behind it and fireworks over the town.
private struct FlyerHero: View {
    var body: some View {
        SuiteScene(background: AnyViewBox(PixelFill("art_moonrise")), layers: [
            .init(AnyViewBox(burst("stars").aspectRatio(1, contentMode: .fit)), at: UnitPoint(x: 0.16, y: 0.24), size: 0.34),
            .init(AnyViewBox(burst("hearts").aspectRatio(1, contentMode: .fit)), at: UnitPoint(x: 0.87, y: 0.60), size: 0.28),
            .init(AnyViewBox(PixelImage("art_startrail").aspectRatio(120.0 / 64.0, contentMode: .fit)), at: UnitPoint(x: 0.20, y: 0.50), size: 0.52, move: .bob(0.012, seconds: 3.4), phase: 0.06),
            .init(AnyViewBox(SuiteFlipbook(FlightLook.birdFrames(FlightLook.original).map { Image($0) }, fps: 5, pixelated: true)), at: UnitPoint(x: 0.56, y: 0.46), size: 0.62, move: .bob(0.02, seconds: 3.4)),
        ])
    }

    private func burst(_ id: String) -> SuiteFirework {
        SuiteFirework(colors: FireworkStyle.named(id).colors.flatMap { [Color(uiColor: $0.inner), Color(uiColor: $0.outer)] }, delay: id == "stars" ? 0 : 2)
    }
}

/// What is inside a pack, as one picture.
struct PackArt: View {
    let pack: LookPack

    private var sky: LinearGradient {
        LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.42), Color(red: 0.36, green: 0.27, blue: 0.80)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        switch pack.kind {
        case .map: PixelFill("card_\(pack.items[0].look)")
        case .bird: birds
        case .pipes: pipes
        case .trail, .fireworks: rows
        }
    }

    private var birds: some View {
        GeometryReader { geo in
            let spots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [(0.66, 0.20, 0.50), (0.28, 0.36, 0.44), (0.70, 0.56, 0.46), (0.28, 0.72, 0.42), (0.74, 0.86, 0.38)]
            ZStack {
                sky
                ForEach(Array(zip(pack.items, spots).enumerated()), id: \.offset) { _, pair in
                    PixelImage(FlightLook.birdFrames(pair.0.look)[2])
                        .aspectRatio(FlightLook.birdSize.width / FlightLook.birdSize.height, contentMode: .fit)
                        .frame(width: geo.size.width * pair.1.size)
                        .position(x: geo.size.width * pair.1.x, y: geo.size.height * pair.1.y)
                }
            }
        }
        .clipped()
    }

    private var pipes: some View {
        GeometryReader { geo in
            let side = geo.size.width / 3.6, scale = side / FlightLook.pipeSize.width
            ZStack(alignment: .topLeading) {
                sky
                ForEach(Array(pack.items.prefix(3).enumerated()), id: \.offset) { i, item in
                    PixelImage(FlightLook.pipeBottom(item.look))
                        .frame(width: side, height: FlightLook.pipeSize.height * scale)
                        .offset(x: geo.size.width * (0.06 + 0.305 * CGFloat(i)), y: geo.size.height * [0.42, 0.24, 0.52][i])
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .clipped()
    }

    /// Three of the pack's trails or fireworks, one above the other.
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(pack.items.dropFirst().prefix(3)) { LookTile(item: $0).frame(maxHeight: .infinity) }
        }
        .clipped()
    }
}

/// The icons of the apps a bundle covers. The pictures are in the asset
/// catalog as "suiteicon_<bundle id>"; an app without one is left out.
private struct IconWall: View {
    let families: [String]
    let colors: [Color]

    private static let icons: [String: [SuiteAppIcon]] = {
        guard let url = Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json"),
              let list = try? JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: url)) else { return [:] }
        return list.mapValues { ids in
            ids.compactMap { id in UIImage(named: "suiteicon_\(id)").map { SuiteAppIcon(id: id, image: Image(uiImage: $0)) } }
        }
    }()

    var body: some View {
        let all = families.flatMap { Self.icons[$0] ?? [] }
        SuiteIconWall(own: all.first { $0.id == SuiteGate.bundleID }, others: all, colors: colors)
    }
}

/// The row in the About sheet: the way to the plans from a menu, or a thank you.
struct FlyerPlansSection: View {
    private let hangar = Hangar.shared
    @State private var showsPlans = false

    var body: some View {
        Section {
            if hangar.access.hasEverything {
                Label {
                    if hangar.access.earlierBuyer {
                        Text("You bought Wise Flyer before it became free, so everything is yours. Thank you.")
                    } else {
                        Text("Everything is yours. Thank you.")
                    }
                } icon: {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
                .accessibilityIdentifier("about.everythingIsYours")
            }
            // Members can still look at the plans, and Restore lives there.
            Button { showsPlans = true } label: {
                Label("Endless levels, packs and plans", systemImage: "sparkles")
            }
            .accessibilityIdentifier("about.plansRow")
        }
        .sheet(isPresented: $showsPlans) { FlyerPaywallView(onClose: { showsPlans = false }) }
    }
}
