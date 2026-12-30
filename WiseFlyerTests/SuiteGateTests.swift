//
//  SuiteGateTests.swift
//  WiseFlyerTests
//
//  When the Miller Suite screen is offered, and what counts as owned.
//

import XCTest
@testable import WiseFlyer

final class SuiteGateTests: XCTestCase {
    private let base = "com.cenode.TechyOwlFlyer.suite."

    func testSellsExactlyTheFiveProducts() {
        XCTAssertEqual(Set(SuiteGate.productIDs), Set([
            "suite.monthly", "suite.yearly", "ultimate.monthly", "ultimate.yearly", "ultimate.lifetime",
        ].map { base + $0 }))
        XCTAssertEqual(SuiteGate.productIDs.count, 5)
    }

    func testEntryHiddenWithoutProductsOrPurchase() {
        XCTAssertFalse(SuiteGate.showsEntry(planCount: 0, owned: SuiteGate.Owned()))
    }

    func testEntryShownWhenProductsLoadOrSomethingIsOwned() {
        XCTAssertTrue(SuiteGate.showsEntry(planCount: 5, owned: SuiteGate.Owned()))
        XCTAssertTrue(SuiteGate.showsEntry(planCount: 0, owned: SuiteGate.Owned(tier: "suite")))
    }

    func testNothingOwned() {
        XCTAssertEqual(SuiteGate.owned(productIDs: ["com.example.other"], sharedProductID: nil), SuiteGate.Owned())
    }

    func testHighestTierOwnedWins() {
        let owned = SuiteGate.owned(productIDs: [base + "suite.monthly", base + "ultimate.yearly"], sharedProductID: nil)
        XCTAssertEqual(owned, SuiteGate.Owned(tier: "ultimate", lifetime: false))
        XCTAssertTrue(SuiteGate.offersPlans(to: owned))
    }

    func testLifetimeStopsTheSale() {
        let owned = SuiteGate.owned(productIDs: [base + "ultimate.lifetime"], sharedProductID: nil)
        XCTAssertEqual(owned, SuiteGate.Owned(tier: "ultimate", lifetime: true))
        XCTAssertFalse(SuiteGate.offersPlans(to: owned))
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

    /// The certificate and the app list ship in the bundle, and list this app as a utility.
    func testBundledTrustAndRegistry() throws {
        XCTAssertNotNil(SuiteShop.makeAccess())
        let url = try XCTUnwrap(Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json"))
        let list = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: url))
        XCTAssertTrue(try XCTUnwrap(list["utilities"]).contains(SuiteGate.bundleID))
    }
}
