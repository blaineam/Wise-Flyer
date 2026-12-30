//
//  FlyerShop.swift
//  WiseFlyer
//
//  StoreKit side of the game's own purchases: endless levels, the packs and
//  everything at once. What it finds out goes to the Hangar, where the game asks.
//  Miller Suite, Player Won and Ultimate are sold and read by SuiteShop.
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
    /// One line for the screen that asked: a purchase that waits or did not go through, in the player's language.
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

    /// Prices for the shop, and a fresh look at what is owned.
    func load() async {
        start()
        guard usesStore, !loading else { return }
        loading = true
        defer { loading = false }
        if prices.count < FlyerProduct.all.count { await loadPrices() }
        await refresh()
        await askWhoBoughtTheApp()
    }

    private func loadPrices() async {
        guard let found = try? await Product.products(for: FlyerProduct.all) else {
            message = FlyerText.of("Could not reach the App Store. Try again later.")
            return
        }
        for product in found {
            products[product.id] = product
            prices[product.id] = Price(display: product.displayPrice, amount: product.price)
        }
        message = found.isEmpty ? FlyerText.of("Purchases are not available right now.") : nil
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

    @discardableResult
    func buy(_ id: String) async -> SuiteShowcaseOutcome {
        guard !busy, let product = products[id] else { return .failed }
        buying = id
        message = nil
        defer { buying = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return .bought
            case .success(.unverified):
                message = FlyerText.of("The purchase could not be verified.")
                return .failed
            case .pending:
                message = FlyerText.of("The purchase is waiting for approval.")
                return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch {
            message = FlyerText.of("The purchase did not complete.")
            return .failed
        }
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
            message = FlyerText.of("Purchases restored.")
        } catch { message = FlyerText.of("Could not restore purchases.") }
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

// MARK: - The plans screen

extension FlyerShop: SuiteShowcaseStore {
    /// Everything first, then endless levels and the packs, with the App Store's prices.
    var offers: [SuiteShowcaseOffer] {
        FlyerProduct.all.compactMap { id -> SuiteShowcaseOffer? in
            guard let price = prices[id] else { return nil }
            let everything = id == FlyerProduct.everything
            return SuiteShowcaseOffer(
                id: id, name: FlyerText.name(of: id),
                detail: everything ? String(localized: "Every pack, now and later") : nil,
                displayPrice: price.display, price: price.amount, term: .once, owned: owns(id),
                terms: everything ? String(localized: "One payment, no subscription. Packs added later are included.") : nil)
        }
    }

    private func owns(_ id: String) -> Bool {
        let access = hangar.access
        if access.hasEverything { return true }
        return access.owned.contains(id)
    }
}
