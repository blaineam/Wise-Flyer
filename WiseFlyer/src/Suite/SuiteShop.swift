//
//  SuiteShop.swift
//  WiseFlyer
//
//  StoreKit side of Miller Suite, Player Won and Ultimate. A purchase made here is shared
//  with the other apps through the keychain group and iCloud.
//

import Foundation
import MillerSuite
import Observation
import StoreKit

@MainActor
@Observable
final class SuiteShop {
    static let shared = SuiteShop()

    let paywall = SuitePaywallModel(bundleID: SuiteGate.bundleID, family: SuiteGate.family)
    private(set) var owned = SuiteGate.Owned()

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let access = SuiteShop.makeAccess()

    var showsEntry: Bool { SuiteGate.showsEntry(planCount: paywall.plans.count, owned: owned) }

    private var usesStore: Bool {
        SuiteGate.usesStore(uiTestMode: UITestMode.isActive,
                            asked: UITestMode.value(for: "-UITestSuiteStore") == "YES")
    }

    /// Called at launch: finishes transactions and shares what is owned.
    func start() {
        guard usesStore, updates == nil else { return }
        paywall.onPurchased = { [weak self] in await self?.refreshOwned() }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update,
                   SuiteGate.productIDs.contains(transaction.productID) {
                    await transaction.finish()
                }
                await self?.refreshOwned()
            }
        }
        Task { await refreshOwned() }
    }

    /// Asks the App Store for the plans and prices.
    func load() async {
        guard usesStore else { return }
        start()
        await paywall.load()
        await refreshOwned()
    }

    func refreshOwned() async {
        guard usesStore else { return }
        var bought: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil {
                bought.insert(transaction.productID)
            }
        }
        let shared = await access?.refresh()
        owned = SuiteGate.owned(productIDs: bought, sharedProductID: shared?.productID)
        Hangar.shared.update(member: SuiteGate.coversGame(owned))
    }

    /// nil only if the bundled certificate or app list is missing.
    nonisolated static func makeAccess() -> SuiteAccess? {
        guard let root = resource("AppleRootCA-G3", "cer"),
              let list = resource("miller-suite-registry", "json"),
              let catalog = try? SuiteCatalog(registryJSON: list) else { return nil }
        let verifier = SuiteVerifier.forThisBuild(trust: AppleChainTrust(rootCertificateDER: root),
                                                  allowedBundleIDs: catalog.sellingBundleIDs)
        let keychain = KeychainEntitlementStore(accessGroup: SuiteGate.keychainGroup,
                                                service: SuiteGate.keychainService)
        // CKContainer traps without the iCloud entitlement, which simulator builds may lack.
        #if targetEnvironment(simulator)
        let stores: [any SuiteEntitlementStore] = [keychain]
        #else
        let stores: [any SuiteEntitlementStore] = [keychain, CloudKitEntitlementStore(containerID: SuiteGate.cloudContainer)]
        #endif
        // A UI test starts with nothing owned: a membership one test bought must not stay in the keychain for the next.
        return SuiteAccess(verifier: verifier, stores: UITestMode.isActive ? [] : stores,
                           own: StoreKitSuiteSource(bundleID: SuiteGate.bundleID), catalog: catalog)
    }

    nonisolated private static func resource(_ name: String, _ type: String) -> Data? {
        Bundle.main.url(forResource: name, withExtension: type).flatMap { try? Data(contentsOf: $0) }
    }
}
