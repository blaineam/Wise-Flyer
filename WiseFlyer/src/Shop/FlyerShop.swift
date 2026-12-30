//
//  FlyerShop.swift
//  WiseFlyer
//
//  StoreKit side of the game's own purchases: endless levels, the packs and
//  everything at once. What it finds out goes to the Hangar, where the game asks.
//  Player Won and Ultimate are sold and read by SuiteShop.
//

import Foundation
import MillerSuite
import Observation
import StoreKit

@MainActor
@Observable
final class FlyerShop {
    static let shared = FlyerShop(hangar: .shared)

    struct Price: Equatable, Sendable {
        let display: String
        let amount: Decimal
    }

    let hangar: Hangar
    /// Prices as the App Store gives them, by product id. Empty until they load.
    private(set) var prices: [String: Price] = [:]
    /// The product being bought right now.
    private(set) var buying: String?
    private(set) var restoring = false
    private(set) var loading = false
    /// One line for the screen that asked: a purchase that waits or did not go through. A key in the string catalog.
    private(set) var message: String?

    @ObservationIgnored private var products: [String: Product] = [:]
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(hangar: Hangar) { self.hangar = hangar }

    var busy: Bool { buying != nil || restoring }

    /// UI tests set who the player is with `-UITestAccess`, or bring their own store with `-UITestSuiteStore YES`.
    private var usesStore: Bool {
        SuiteGate.usesStore(uiTestMode: UITestMode.isActive || ScreenshotMode.isActive,
                            asked: UITestMode.value(for: "-UITestSuiteStore") == "YES")
    }

    /// Called at launch: finishes purchases and finds out what is owned.
    func start() {
        guard updates == nil else { return }
        guard usesStore else {
            updates = Task {}
            hangar.settleEarlierBuyer(.no)
            hangar.update(owned: UITestMode.ownedProducts)
            return
        }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update, FlyerProduct.all.contains(transaction.productID) {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await askWhoBoughtTheApp()
        }
    }

    /// Prices for the shop. Asks again each time while something is missing.
    func load() async {
        start()
        guard usesStore, !loading, prices.count < FlyerProduct.all.count else { return }
        loading = true
        defer { loading = false }
        guard let found = try? await Product.products(for: FlyerProduct.all) else {
            message = "Could not reach the App Store. Try again later."
            return
        }
        for product in found {
            products[product.id] = product
            prices[product.id] = Price(display: product.displayPrice, amount: product.price)
        }
        message = found.isEmpty ? "Purchases are not available right now." : nil
    }

    /// What all of it costs bought one by one, for "Everything"; nil while a price is missing.
    var separately: Decimal? {
        FlyerMath.separately(prices.mapValues(\.amount))
    }

    /// The same as text, in the App Store's currency.
    var separatelyText: String? {
        guard let total = separately, let product = products[FlyerProduct.everything] else { return nil }
        return total.formatted(product.priceFormatStyle)
    }

    func buy(_ id: String) async {
        guard !busy, let product = products[id] else { return }
        buying = id
        message = nil
        defer { buying = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
            case .success(.unverified): message = "The purchase could not be verified."
            case .pending: message = "The purchase is waiting for approval."
            case .userCancelled: break
            @unknown default: break
            }
        } catch { message = "The purchase did not complete." }
    }

    func restore() async {
        guard !busy, usesStore else { return }
        restoring = true
        message = nil
        defer { restoring = false }
        do {
            try await AppStore.sync()
            // Buying the app itself, before it became free, is a purchase to restore too.
            if case .verified? = try? await AppTransaction.shared {} else { _ = try? await AppTransaction.refresh() }
            await refresh()
            await askWhoBoughtTheApp()
            message = "Purchases restored."
        } catch { message = "Could not restore purchases." }
    }

    func clearMessage() { message = nil }

    private func refresh() async {
        var owned: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil,
               FlyerProduct.all.contains(transaction.productID) {
                owned.insert(transaction.productID)
            }
        }
        hangar.update(owned: owned)
        await SuiteShop.shared.refreshOwned()
    }

    /// Apple's signed record of when the app was first bought or downloaded.
    private func askWhoBoughtTheApp() async {
        let cutoff = SuiteGrandfather.Cutoff(firstFreeBuild: EarlierBuyer.firstFreeBuild,
                                             firstFreeMacVersion: EarlierBuyer.firstFreeVersion)
        switch await SuiteGrandfather.answer(cutoff: cutoff) {
        case .yes: hangar.settleEarlierBuyer(.yes)
        case .no: hangar.settleEarlierBuyer(.no)
        case .unknown: hangar.settleEarlierBuyer(.unknown)
        }
    }
}
