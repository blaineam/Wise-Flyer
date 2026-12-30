//
//  SuiteGate.swift
//  WiseFlyer
//
//  The rules of the Miller Suite screen, free of StoreKit state so they can be
//  tested. Wise Flyer has no paid features of its own: nothing in the game is
//  ever locked or changed by what is owned here.
//

import Foundation
import MillerSuite

enum SuiteGate {
    static let bundleID = "com.cenode.TechyOwlFlyer"
    /// `<team>.com.blainemiller.suite`: the keychain group every app of the Suite shares.
    static let keychainGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    static let cloudContainer = "iCloud.com.blainemiller.suite"

    /// The five products this app sells: Suite and Ultimate, monthly and
    /// yearly, and Ultimate Lifetime.
    static var productIDs: [String] {
        StoreKitSuiteSource.productIDs(bundleID: bundleID, family: .utility)
    }

    struct Owned: Equatable {
        /// "suite", "playerwon" or "ultimate"; nil when nothing is owned.
        var tier: String?
        var lifetime = false
    }

    /// The best of what was bought here and what another app shared.
    static func owned(productIDs bought: Set<String>, sharedProductID: String?) -> Owned {
        var ids = productIDs.filter(bought.contains)
        if let sharedProductID { ids.append(sharedProductID) }
        let found = ids.compactMap(SuiteProductID.parse)
        return Owned(tier: found.map(\.tier).max()?.rawValue, lifetime: found.contains { $0.isLifetime })
    }

    /// The way in appears only once the App Store lists plans, or for someone who owns one.
    static func showsEntry(planCount: Int, owned: Owned) -> Bool {
        planCount > 0 || owned.tier != nil
    }

    /// Nothing more to sell to someone who has Ultimate Lifetime.
    static func offersPlans(to owned: Owned) -> Bool { !owned.lifetime }

    /// UI tests stay away from the App Store unless a test brings its own store.
    static func usesStore(uiTestMode: Bool, asked: Bool) -> Bool { !uiTestMode || asked }
}
