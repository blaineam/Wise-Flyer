//
//  LooksView.swift
//  WiseFlyer
//
//  The wardrobe: every map, bird, pipe set, trail and firework, with a live
//  preview on top. What is owned is used with a tap; what is not is shown in
//  action first and bought at the bottom.
//

import SwiftUI

enum LookStyle {
    static let night = LinearGradient(colors: [Color(red: 0.05, green: 0.03, blue: 0.19), Color(red: 0.13, green: 0.07, blue: 0.33)],
                                      startPoint: .top, endPoint: .bottom)
    static let card = Color(red: 0.16, green: 0.11, blue: 0.42)
    static let stroke = Color(red: 0.36, green: 0.29, blue: 0.72)
    static let soft = Color(red: 0.76, green: 0.73, blue: 0.95)
    static let accent = LinearGradient(colors: [Color(red: 1.0, green: 0.37, blue: 0.57), Color(red: 1.0, green: 0.48, blue: 0.30)],
                                       startPoint: .leading, endPoint: .trailing)

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

extension LookKind {
    var title: LocalizedStringKey {
        switch self {
        case .map: "Maps"
        case .bird: "Birds"
        case .pipes: "Pipes"
        case .trail: "Trails"
        case .fireworks: "Fireworks"
        }
    }

    var symbol: String {
        switch self {
        case .map: "map.fill"
        case .bird: "bird.fill"
        case .pipes: "cylinder.split.1x2.fill"
        case .trail: "wind"
        case .fireworks: "sparkles"
        }
    }
}

struct LooksView: View {
    /// Opens the plans: everything at once, Player Won and Ultimate.
    let onSeeAll: () -> Void
    let onClose: () -> Void

    @State private var kind: LookKind
    /// A look the player does not have yet, shown in the preview only.
    @State private var trying: LookItem?

    private let hangar = Hangar.shared
    private let shop = FlyerShop.shared

    init(kind: LookKind = .map, onSeeAll: @escaping () -> Void, onClose: @escaping () -> Void) {
        _kind = State(initialValue: kind)
        self.onSeeAll = onSeeAll
        self.onClose = onClose
    }

    /// The player's own look, with the one being tried on top.
    private var preview: FlightLook {
        var loadout = hangar.loadout.allowed(hangar.access)
        if let trying { loadout[trying.kind] = trying.look }
        return loadout.look()
    }

    private var tryingPack: LookPack? { trying.flatMap(LookCatalog.pack(of:)) }

    var body: some View {
        VStack(spacing: 0) {
            stage
            kindBar
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if kind == .map && Loadout.playableMaps(hangar.access).count > 1 { shuffleRow }
                    original
                    ForEach(LookCatalog.packs(kind)) { pack in
                        if kind != .map { section(pack) }
                    }
                }
                .padding(18)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .id(kind)
        }
        .background(LookStyle.night.ignoresSafeArea())
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .task { await shop.load() }
        .onChange(of: hangar.access) { _, access in
            // Just bought: wear it.
            guard let item = trying, access.canUse(item) else { return }
            hangar.choose(item)
            trying = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("looks.screen")
    }

    // MARK: The stage

    private var stage: some View {
        LookPreview(look: preview, fireworks: kind == .fireworks)
            .frame(height: 280)
            .overlay(alignment: .topLeading) {
                Text("Looks")
                    .font(LookStyle.title(28))
                    .shadow(color: .black.opacity(0.5), radius: 6)
                    .padding(18)
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.45), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("looks.close")
            }
            .overlay(alignment: .bottomLeading) {
                if let trying {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.fill")
                        Text("Preview")
                        Text(LocalizedStringKey(trying.name)).fontWeight(.bold)
                    }
                    .font(.footnote)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(14)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("looks.trying")
                }
            }
            .clipped()
    }

    private var kindBar: some View {
        HStack(spacing: 6) {
            ForEach(LookKind.allCases, id: \.self) { k in
                Button {
                    withAnimation(.snappy) { kind = k; trying = nil }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: k.symbol).font(.system(size: 17, weight: .bold))
                        Text(k.title).font(.system(size: 11, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(k == kind ? AnyShapeStyle(LookStyle.accent) : AnyShapeStyle(LookStyle.card), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(k == kind ? .isSelected : [])
                .accessibilityIdentifier("looks.kind.\(k.rawValue)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .frame(maxWidth: 760)
    }

    // MARK: Lists

    private var shuffleRow: some View {
        Toggle(isOn: Binding(get: { hangar.loadout.shuffleMaps }, set: { hangar.shuffleMaps($0); trying = nil })) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Shuffle my maps").font(.headline)
                    Text("A different map every round.").font(.footnote).foregroundStyle(LookStyle.soft)
                }
            } icon: {
                Image(systemName: "shuffle").font(.headline)
            }
        }
        .tint(Color(red: 1.0, green: 0.37, blue: 0.57))
        .padding(14)
        .background(LookStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityIdentifier("looks.shuffle")
    }

    /// Maps are one per pack, so they share one grid with the free one first.
    @ViewBuilder private var original: some View {
        if kind == .map {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 16) {
                ForEach([LookCatalog.original(.map)] + LookCatalog.maps.flatMap(\.items)) { tile($0) }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Included").font(LookStyle.title(19))
                LazyVGrid(columns: columns, spacing: 12) { tile(LookCatalog.original(kind)) }
            }
        }
    }

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 100, maximum: 170), spacing: 12)] }

    private func section(_ pack: LookPack) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(LocalizedStringKey(pack.title)).font(LookStyle.title(19))
                Spacer(minLength: 10)
                if hangar.access.owns(pack) {
                    Label("Yours", systemImage: "checkmark.circle.fill").font(.footnote.weight(.bold)).foregroundStyle(LookStyle.soft)
                } else if let price = shop.prices[pack.productID] {
                    Text(price.display).font(.footnote.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.white.opacity(0.16), in: Capsule())
                }
            }
            Text(LocalizedStringKey(pack.pitch)).font(.subheadline).foregroundStyle(LookStyle.soft)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(pack.items) { tile($0) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("looks.pack.\(pack.id)")
    }

    private func tile(_ item: LookItem) -> some View {
        let mine = hangar.access.canUse(item)
        let shown = trying == item || (trying == nil && hangar.isChosen(item))
        return Button {
            withAnimation(.snappy) {
                if mine {
                    hangar.choose(item)
                    trying = nil
                } else {
                    trying = item
                }
            }
        } label: {
            VStack(spacing: 7) {
                LookTile(item: item)
                    .frame(maxWidth: .infinity)
                    .frame(height: item.kind == .map ? 190 : 96)
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(shown ? AnyShapeStyle(LookStyle.accent) : AnyShapeStyle(LookStyle.stroke.opacity(0.7)), lineWidth: shown ? 3 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: mine ? "checkmark" : "lock.fill")
                            .font(.system(size: 11, weight: .black))
                            .frame(width: 24, height: 24)
                            .background(mine ? AnyShapeStyle(LookStyle.accent) : AnyShapeStyle(Color.black.opacity(0.5)), in: Circle())
                            .opacity(!mine || shown ? 1 : 0)
                            .padding(7)
                    }
                Text(LocalizedStringKey(item.name))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizedStringKey(item.name)))
        .accessibilityValue(mine ? Text("Yours") : Text("Locked"))
        .accessibilityAddTraits(shown ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("looks.item.\(item.id)")
    }

    // MARK: The dock

    @ViewBuilder private var dock: some View {
        if hangar.access.hasMoreToBuy {
            VStack(spacing: 8) {
                if let message = shop.message {
                    Text(verbatim: message).font(.footnote).foregroundStyle(LookStyle.soft)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("looks.message")
                }
                if let pack = tryingPack {
                    BuyButton(productID: pack.productID, title: pack.title)
                        .accessibilityIdentifier("looks.buyPack")
                    Text("One payment, yours to keep.").font(.caption).foregroundStyle(LookStyle.soft)
                }
                Button(action: onSeeAll) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        if let price = shop.prices[FlyerProduct.everything] {
                            Text("Everything, now and later: \(price.display)")
                        } else {
                            Text("See everything you can unlock")
                        }
                        Image(systemName: "chevron.right").font(.caption.weight(.heavy))
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(LookStyle.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(LookStyle.stroke) }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("looks.seeAll")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
        }
    }
}

/// The picture of one look.
struct LookTile: View {
    let item: LookItem

    var body: some View {
        switch item.kind {
        case .map: map
        case .bird: FlappingBird(look: item.look).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).background(sky)
        case .pipes: pipes
        case .trail: trail
        case .fireworks: fireworks
        }
    }

    private var sky: LinearGradient {
        LinearGradient(colors: [Color(red: 0.14, green: 0.18, blue: 0.52), Color(red: 0.32, green: 0.26, blue: 0.74)], startPoint: .top, endPoint: .bottom)
    }

    @ViewBuilder private var map: some View {
        if item.look == FlightLook.original {
            // The classic town, cropped to its skyline.
            Color.clear.overlay(alignment: .bottom) {
                Image("back").resizable().scaledToFill().frame(height: 420).offset(y: 40)
            }
            .overlay { FlappingBird(look: FlightLook.original).frame(width: 52, height: 52).offset(x: -26, y: -34) }
            .clipped()
        } else {
            Color.clear.overlay { PixelImage("card_\(item.look)").scaledToFill() }.clipped()
        }
    }

    @ViewBuilder private var pipes: some View {
        if item.look == Loadout.matchMap {
            HStack(spacing: 5) {
                ForEach(["neon", "coral", "aurora"], id: \.self) { PipeStub(look: $0, scale: 0.55) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 20).background(sky)
        } else {
            PipeStub(look: item.look, scale: 1.05)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 18).background(sky)
        }
    }

    @ViewBuilder private var trail: some View {
        if let symbol = TrailArt.texture[item.look] {
            HStack(spacing: 2) {
                ZStack {
                    ForEach(0..<9, id: \.self) { i in
                        let t = Double(i) / 8
                        PixelImage(symbol, tinted: true).foregroundStyle(TrailArt.color(item.look, t))
                            .frame(width: 8 + 9 * t, height: 8 + 9 * t)
                            .rotationEffect(.degrees(Double(i * 47)))
                            .opacity(0.35 + 0.65 * t)
                            .offset(x: -26 + 52 * t, y: CGFloat([5, -7, 3, 8, -5, 6, -8, 2, -2][i]))
                    }
                }
                .frame(width: 58)
                FlappingBird(look: FlightLook.original).frame(width: 42, height: 42)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(sky)
        } else {
            FlappingBird(look: FlightLook.original).frame(width: 46, height: 46).frame(maxWidth: .infinity, maxHeight: .infinity).background(sky)
        }
    }

    private var fireworks: some View {
        let style = FireworkStyle.named(item.look)
        return ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.22)
            ForEach(0..<3, id: \.self) { ring in
                ForEach(0..<(ring * 5 + 5), id: \.self) { i in
                    let angle = Double(i) / Double(ring * 5 + 5) * 2 * .pi + Double(ring) * 0.3
                    let radius = CGFloat(ring) * 13 + 9
                    let color = style.colors[(i + ring) % style.colors.count]
                    PixelImage(style.texture ?? "fx_dot", tinted: true)
                        .foregroundStyle(Color(uiColor: ring == 0 ? color.inner : color.outer))
                        .frame(width: 11, height: 11)
                        .rotationEffect(.radians(style.spin > 0 ? angle : 0))
                        .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius)
                        .opacity(1 - Double(ring) * 0.18)
                }
            }
        }
    }
}

/// The open end of a pipe.
private struct PipeStub: View {
    let look: String
    let scale: CGFloat
    var body: some View {
        PixelImage(FlightLook.pipeBottom(look))
            .frame(width: FlightLook.pipeSize.width * scale, height: FlightLook.pipeSize.height * scale)
            .frame(width: FlightLook.pipeSize.width * scale, height: 90, alignment: .top)
            .clipped()
    }
}

enum TrailArt {
    static let texture = ["feathers": "fx_feather", "stardust": "fx_star", "petals": "fx_petal",
                          "bubbles": "fx_ring", "comet": "fx_glow", "snow": "fx_flake"]

    /// From the end of the trail (0) to the bird (1).
    static func color(_ id: String, _ t: Double) -> Color {
        switch id {
        case "stardust": Color(red: 0.72 + 0.28 * t, green: 0.55 + 0.4 * t, blue: 1)
        case "petals": Color(red: 1, green: 0.45 + 0.4 * t, blue: 0.65 + 0.25 * t)
        case "bubbles": Color(red: 0.4 + 0.5 * t, green: 0.8 + 0.2 * t, blue: 1)
        case "comet": Color(red: 0.55 + 0.45 * t, green: 0.12 + 0.42 * t, blue: 0.66 - 0.26 * t)
        case "snow": Color(red: 0.65 + 0.35 * t, green: 0.85 + 0.15 * t, blue: 1)
        default: Color(red: 0.75 + 0.25 * t, green: 0.82 + 0.18 * t, blue: 1)
        }
    }
}

/// One purchase, with the App Store's own price on it.
struct BuyButton: View {
    let productID: String
    /// A key in the string catalog.
    let title: String

    private let shop = FlyerShop.shared

    var body: some View {
        Button { Task { await shop.buy(productID) } } label: {
            Group {
                if shop.buying == productID {
                    ProgressView().tint(.white)
                } else if let price = shop.prices[productID] {
                    Text("Get \(Text(LocalizedStringKey(title))) for \(price.display)")
                } else {
                    Text(LocalizedStringKey(title))
                }
            }
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .background(LookStyle.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(shop.busy || shop.prices[productID] == nil)
        .opacity(shop.prices[productID] == nil ? 0.5 : 1)
    }
}
