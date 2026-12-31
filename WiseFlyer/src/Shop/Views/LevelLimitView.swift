//
//  LevelLimitView.swift
//  WiseFlyer
//
//  Level 25 is flown and the round waits in mid-air. The player lands here with
//  a finished flight, or gets endless levels and flies on from the same spot.
//

import SwiftUI

struct LevelLimitView: View {
    let level: Int
    let onLand: () -> Void
    let onSeeAll: () -> Void

    private let shop = FlyerShop.shared
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.02, blue: 0.14).opacity(0.55).ignoresSafeArea()
            GeometryReader { geo in
                ScrollView {
                    card
                        .frame(maxWidth: 400)
                        .padding(20)
                        // In the middle when it fits, scrolling when it does not (small phones, large type).
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        .foregroundStyle(.white)
        .task { await shop.load() }
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.3)) { shown = true } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("limit.screen")
    }

    private var card: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 190)
                .overlay { PixelImage("art_endless").scaledToFill() }
                .clipped()
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, Color(red: 0.12, green: 0.08, blue: 0.33)], startPoint: .top, endPoint: .bottom).frame(height: 60)
                }
                .accessibilityHidden(true)

            VStack(spacing: 14) {
                Text("Level \(level)!")
                    .font(LookStyle.title(34))
                    .accessibilityIdentifier("limit.title")
                Text("That's as high as the free sky goes. Fly on from right here, as far as you can.")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(LookStyle.soft)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    medal("medal_gold", from: 30)
                    medal("medal_platinum", from: 50)
                    VStack(spacing: 4) {
                        Image(systemName: "infinity").font(.system(size: 26, weight: .black)).frame(height: 40)
                        Text("No limit").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
                .padding(.vertical, 12)
                .background(LookStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                BuyButton(productID: FlyerProduct.endless, title: "Endless levels")
                    .accessibilityIdentifier("limit.buyEndless")

                Button(action: onSeeAll) {
                    Group {
                        if let price = shop.prices[FlyerProduct.everything] {
                            Text("Or everything, with every map and bird, for \(price.display)")
                        } else {
                            Text("See everything you can unlock")
                        }
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    // Wraps rather than cutting the price off.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 10)
                    .background(LookStyle.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(LookStyle.stroke) }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("limit.seeAll")

                if let message = shop.message {
                    Text(verbatim: message).font(.footnote).foregroundStyle(LookStyle.soft).multilineTextAlignment(.center)
                        .accessibilityIdentifier("limit.message")
                }

                HStack(spacing: 22) {
                    Button("Land here", action: onLand)
                        .fontWeight(.bold)
                        .accessibilityIdentifier("limit.land")
                    Button("Restore purchases") { Task { await shop.restore() } }
                        .foregroundStyle(LookStyle.soft)
                        .disabled(shop.busy)
                        .accessibilityIdentifier("limit.restore")
                }
                .font(.system(size: 15, design: .rounded))
                .buttonStyle(.plain)
                .padding(.top, 2)

                Text("One payment, no subscription.").font(.caption).foregroundStyle(LookStyle.soft)
            }
            .padding(20)
        }
        .background(Color(red: 0.12, green: 0.08, blue: 0.33))
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LookStyle.stroke.opacity(0.8)) }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
        .scaleEffect(shown ? 1 : 0.9)
        .opacity(shown ? 1 : 0)
    }

    private func medal(_ image: String, from level: Int) -> some View {
        VStack(spacing: 4) {
            Image(image).resizable().scaledToFit().frame(width: 40, height: 40)
            Text("Level \(level)").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
