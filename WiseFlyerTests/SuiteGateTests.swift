//
//  SuiteGateTests.swift
//  WiseFlyerTests
//
//  Miller Suite, Player Won and Ultimate: what is sold, what counts as owned, and what covers this game.
//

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
