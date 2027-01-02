//
//  SuiteGateTests.swift
//  WiseFlyerTests
//
//  Miller Suite, Player Won and Ultimate: what is sold, what counts as owned, and what covers this game.
//

import CryptoKit
import StoreKit
import StoreKitTest
import MillerSuite
import XCTest
@testable import WiseFlyer

final class SuiteGateTests: XCTestCase {
    private let base = "com.cenode.TechyOwlFlyer.suite."

    func testSellsExactlyTheSevenProducts() {
        XCTAssertEqual(Set(SuiteGate.productIDs), Set([
            "suite.monthly", "suite.yearly", "playerwon.monthly", "playerwon.yearly",
            "ultimate.monthly", "ultimate.yearly", "ultimate.lifetime",
        ].map { base + $0 }))
        XCTAssertEqual(SuiteGate.productIDs.count, 7)
    }

    func testEntryHiddenWithoutProductsOrPurchase() {
        XCTAssertFalse(SuiteGate.showsEntry(planCount: 0, owned: SuiteGate.Owned()))
    }

    func testEntryShownWhenProductsLoadOrSomethingIsOwned() {
        XCTAssertTrue(SuiteGate.showsEntry(planCount: 7, owned: SuiteGate.Owned()))
        XCTAssertTrue(SuiteGate.showsEntry(planCount: 0, owned: SuiteGate.Owned(tier: "playerwon")))
    }

    func testEveryPlanCoversTheGame() {
        XCTAssertTrue(SuiteGate.coversGame(SuiteGate.Owned(tier: "playerwon")))
        XCTAssertTrue(SuiteGate.coversGame(SuiteGate.Owned(tier: "ultimate", lifetime: true)))
        XCTAssertTrue(SuiteGate.coversGame(SuiteGate.Owned(tier: "suite")))
        XCTAssertFalse(SuiteGate.coversGame(SuiteGate.Owned()))
    }

    func testNothingOwned() {
        XCTAssertEqual(SuiteGate.owned(productIDs: ["com.example.other"], sharedProductID: nil), SuiteGate.Owned())
    }

    func testHighestTierOwnedWins() {
        let owned = SuiteGate.owned(productIDs: [base + "playerwon.monthly", base + "ultimate.yearly"], sharedProductID: nil)
        XCTAssertEqual(owned, SuiteGate.Owned(tier: "ultimate", lifetime: false))
        XCTAssertTrue(SuiteGate.offersPlans(to: owned))
    }

    func testLifetimeStopsTheSale() {
        let owned = SuiteGate.owned(productIDs: [base + "ultimate.lifetime"], sharedProductID: nil)
        XCTAssertEqual(owned, SuiteGate.Owned(tier: "ultimate", lifetime: true))
        XCTAssertFalse(SuiteGate.offersPlans(to: owned))
    }

    func testAPlanTheyHaveIsNotSoldToThemAgain() {
        let member = SuiteGate.Owned(tier: "playerwon")
        XCTAssertTrue(SuiteGate.includes(planID: base + "playerwon.monthly", owned: member))
        XCTAssertTrue(SuiteGate.includes(planID: base + "playerwon.yearly", owned: member))
        XCTAssertFalse(SuiteGate.includes(planID: base + "ultimate.yearly", owned: member))
        XCTAssertFalse(SuiteGate.includes(planID: base + "ultimate.lifetime", owned: member))
        let ultimate = SuiteGate.Owned(tier: "ultimate")
        XCTAssertTrue(SuiteGate.includes(planID: base + "playerwon.yearly", owned: ultimate))
        XCTAssertTrue(SuiteGate.includes(planID: base + "ultimate.monthly", owned: ultimate))
        XCTAssertFalse(SuiteGate.includes(planID: base + "ultimate.lifetime", owned: ultimate))
        XCTAssertTrue(SuiteGate.includes(planID: base + "ultimate.lifetime", owned: SuiteGate.Owned(tier: "ultimate", lifetime: true)))
        XCTAssertFalse(SuiteGate.includes(planID: base + "playerwon.monthly", owned: SuiteGate.Owned(tier: "suite")))
        XCTAssertFalse(SuiteGate.includes(planID: base + "playerwon.monthly", owned: SuiteGate.Owned()))
    }

    func testMembershipFromAnotherAppCounts() {
        let owned = SuiteGate.owned(productIDs: [], sharedProductID: "com.blainemiller.zap.suite.playerwon.yearly")
        XCTAssertEqual(owned.tier, "playerwon")
    }

    func testUITestsStayOffTheStoreUnlessAsked() {
        XCTAssertTrue(SuiteGate.usesStore(uiTestMode: false, asked: false))
        XCTAssertFalse(SuiteGate.usesStore(uiTestMode: true, asked: false))
        XCTAssertTrue(SuiteGate.usesStore(uiTestMode: true, asked: true))
    }

    /// The certificate and the app list ship in the bundle, and list this app as both.
    func testBundledTrustAndRegistry() throws {
        XCTAssertNotNil(SuiteShop.makeAccess())
        let url = try XCTUnwrap(Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json"))
        let list = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: url))
        XCTAssertTrue(try XCTUnwrap(list["games"]).contains(SuiteGate.bundleID))
        XCTAssertTrue(try XCTUnwrap(list["utilities"]).contains(SuiteGate.bundleID))
        // Revela is in both lists, so both walls show it and every plan opens it there.
        XCTAssertTrue(try XCTUnwrap(list["games"]).contains("com.blaineam.revela"))
        XCTAssertTrue(try XCTUnwrap(list["utilities"]).contains("com.blaineam.revela"))
    }

    /// The words on the buy button have to be readable over both ends of its color.
    @MainActor
    func testBuyButtonTextPassesContrast() throws {
        func luminance(_ hex: String) throws -> Double {
            let value = try XCTUnwrap(UInt32(hex.dropFirst(), radix: 16))
            let channels = [16, 8, 0].map { shift -> Double in
                let c = Double((value >> UInt32(shift)) & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let theme = FlyerPaywall.style.dark
        let text = try luminance(theme.onAccent)
        for accent in theme.accent {
            let ground = try luminance(accent)
            XCTAssertGreaterThanOrEqual((max(text, ground) + 0.05) / (min(text, ground) + 0.05), 4.5, accent)
        }
    }
}

// MARK: - Plan sharing

import XCTest

/// What one app of the Suite keeps in the keychain, the others read, whichever of the two places they first
/// shipped with. Needs a build signed with the app's entitlements.
@MainActor
final class PlanSharingTests: XCTestCase {
    private let places = [
        KeychainEntitlementStore(accessGroup: "8ZVSPZYSVF.com.blainemiller.suite",
                                 service: "com.blainemiller.suite.entitlement"),
        KeychainEntitlementStore(accessGroup: "8ZVSPZYSVF.com.blainemiller.suite.entitlement", service: "suite"),
    ]
    /// Not signed by Apple, so no app ever trusts it.
    private let plan = SuiteEntitlement(tier: .suite, productID: "test", sourceBundleID: "test",
                                        originalTransactionID: "plan-sharing-test",
                                        expiresAt: Date(timeIntervalSince1970: 4_000_000_000), willAutoRenew: false,
                                        environment: .xcode, transactionJWS: "unsigned-test")

    private func empty() async throws {
        for place in places { try await place.clear() }
    }

    func testReadsAPlanKeptInEitherPlace() async throws {
        let mine = SuiteShop.stores
        for (index, place) in places.enumerated() {
            try await empty()
            try await place.save(plan)
            var found = false
            for store in mine where try await store.load() == plan { found = true }
            XCTAssertTrue(found, "a plan kept only in place \(index) was not read")
        }
        try await empty()
    }

    func testKeepsAPlanInBothPlaces() async throws {
        try await empty()
        for store in SuiteShop.stores { try await store.save(plan) }
        for (index, place) in places.enumerated() {
            let kept = try await place.load()
            XCTAssertEqual(kept, plan, "nothing was kept in place \(index)")
        }
        try await empty()
    }
}

// MARK: - Every purchase, in Apple's local test store

/// Reads the certificate a StoreKit test session signs with, which the app itself refuses.
private struct StoreKitTestTrust: SuiteTrust {
    func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey {
        let leaf = try XCTUnwrap(chain.first)
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, leaf as CFData))
        let key = try XCTUnwrap(SecCertificateCopyKey(certificate))
        let raw = try XCTUnwrap(SecKeyCopyExternalRepresentation(key, nil)) as Data
        return try P256.Signing.PublicKey(x963Representation: raw)
    }
}

@MainActor
final class EveryPurchaseTests: XCTestCase {
    private func store() throws -> SKTestSession {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../WiseFlyerUITests/Suite.storekit").standardized
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
    }

    private func entitlements() async -> Set<String> {
        var ids: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result { ids.insert(transaction.productID) }
        }
        return ids
    }

    /// The store takes a moment to list, and to drop, a purchase.
    private func wait(for condition: () async -> Bool) async throws {
        for _ in 0..<100 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Miller Suite, Player Won and Ultimate: bought, read back by the shared package and counted by the game.
    func testEveryPlanBoughtOpensTheGame() async throws {
        let session = try store()
        defer { session.clearTransactions() }
        let list = try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json")))
        let catalog = try SuiteCatalog(registryJSON: list)
        XCTAssertEqual(SuiteGate.productIDs.count, 7)
        for plan in SuiteGate.productIDs {
            session.clearTransactions()
            try await wait { await self.entitlements().isEmpty }
            _ = try await session.buyProduct(identifier: plan)
            try await wait { await self.entitlements().contains(plan) }
            let access = SuiteAccess(verifier: SuiteVerifier(trust: StoreKitTestTrust(), allowedBundleIDs: catalog.sellingBundleIDs,
                                                             acceptedEnvironments: [.xcode]),
                                     stores: [], own: StoreKitSuiteSource(bundleID: SuiteGate.bundleID), catalog: catalog,
                                     family: SuiteGate.family)
            let shared = await access.refresh()
            XCTAssertEqual(shared?.productID, plan, "\(await access.lastErrors)")
            XCTAssertTrue(SuiteGate.coversGame(SuiteGate.owned(productIDs: [], sharedProductID: shared?.productID)), plan)
            XCTAssertTrue(SuiteGate.coversGame(SuiteGate.owned(productIDs: await entitlements(), sharedProductID: nil)), plan)
        }
    }

    /// Each of the game's own purchases.
    func testEveryOwnPurchaseBoughtUnlocksIt() async throws {
        let session = try store()
        defer { session.clearTransactions() }
        XCTAssertEqual(FlyerProduct.all.count, 14)
        for id in FlyerProduct.all {
            session.clearTransactions()
            try await wait { await self.entitlements().isEmpty }
            _ = try await session.buyProduct(identifier: id)
            try await wait { await self.entitlements().contains(id) }
            var access = FlyerAccess()
            access.owned = await entitlements()
            if id == FlyerProduct.everything {
                XCTAssertTrue(access.hasEverything)
            } else if id == FlyerProduct.endless {
                XCTAssertTrue(access.hasEndless)
                XCTAssertFalse(access.hasEverything)
            } else {
                let pack = try XCTUnwrap(LookCatalog.packs.first { $0.productID == id }, id)
                XCTAssertTrue(access.owns(pack), id)
            }
        }
    }
}

// MARK: - A plan kept in only one of the two keychain groups, with iCloud off

/// Another app saved the plan in one group only (an older build knows only the older one). The plan must still open this
/// app. The stores are the ones the app really uses; simulators have no iCloud in them.
@MainActor
final class PlanInOneGroupTests: XCTestCase {
    /// Stands in for Apple's certificate chain: trusts one test key.
    private struct OneKeyTrust: SuiteTrust {
        let key: P256.Signing.PublicKey
        func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey { key }
    }

    private let signer = P256.Signing.PrivateKey()
    private let suiteGroup = KeychainEntitlementStore(accessGroup: "8ZVSPZYSVF.com.blainemiller.suite",
                                                      service: "com.blainemiller.suite.entitlement")
    private let olderGroup = KeychainEntitlementStore(accessGroup: "8ZVSPZYSVF.com.blainemiller.suite.entitlement",
                                                      service: "suite")

    private func encode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// A plan bought in Blip.
    private func bought(_ plan: String) throws -> String {
        var payload: [String: Any] = ["bundleId": "com.blainemiller.Blip", "productId": "com.blainemiller.Blip.suite.\(plan)",
                                      "originalTransactionId": "one-group-\(plan)", "environment": "Production"]
        if !plan.hasSuffix("lifetime") { payload["expiresDate"] = Date().addingTimeInterval(86_400).timeIntervalSince1970 * 1000 }
        let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "x5c": ["AAAA", "BBBB"]])
        let input = encode(header) + "." + encode(try JSONSerialization.data(withJSONObject: payload))
        return input + "." + encode(try signer.signature(for: Data(input.utf8)).rawRepresentation)
    }

    private func empty() async throws {
        for place in [suiteGroup, olderGroup] {
            try await place.clear()
            try await place.clear(family: .utility)
            try await place.clear(family: .game)
        }
    }

    private func check(onlyIn place: KeychainEntitlementStore) async throws {
        let catalog = try XCTUnwrap(try? SuiteCatalog(registryJSON: Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json")))))
        let verifier = SuiteVerifier(trust: OneKeyTrust(key: signer.publicKey), allowedBundleIDs: catalog.sellingBundleIDs)
        for plan in ["suite.monthly", "suite.yearly", "playerwon.monthly", "playerwon.yearly",
                     "ultimate.monthly", "ultimate.yearly", "ultimate.lifetime"] {
            try await empty()
            try await place.save(verifier.verify(transactionJWS: bought(plan), renewalJWS: nil))
            let access = SuiteAccess(verifier: verifier, stores: SuiteShop.stores, catalog: catalog)
            let shared = await access.refresh()
            let defaults = try XCTUnwrap(UserDefaults(suiteName: "PlanInOneGroupTests"))
            defaults.removePersistentDomain(forName: "PlanInOneGroupTests")
            let hangar = Hangar(defaults: defaults)
            hangar.update(member: SuiteGate.coversGame(SuiteGate.owned(productIDs: [], sharedProductID: shared?.productID)))
            let opened = hangar.access.hasEverything && hangar.access.hasEndless && LookCatalog.packs.allSatisfy(hangar.access.owns)
            XCTAssertEqual(opened, true, "\(plan): \(await access.lastErrors)")
        }
        try await empty()
    }

    func testPlanOnlyInTheSuiteGroupOpens() async throws { try await check(onlyIn: suiteGroup) }

    func testPlanOnlyInTheOlderGroupOpens() async throws { try await check(onlyIn: olderGroup) }
}
