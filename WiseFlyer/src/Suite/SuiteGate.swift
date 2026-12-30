//
//  SuiteGate.swift
//  WiseFlyer
//
//  The rules of the Miller Suite, Player Won and Ultimate plans, free of StoreKit state so
//  they can be tested. Both cover all of Wise Flyer: endless levels and every
//  pack. The game's own purchases are in FlyerShop.
//

import Foundation
import MillerSuite

enum SuiteGate {
    static let bundleID = "com.cenode.TechyOwlFlyer"
    /// As much a game as a utility: Miller Suite, Player Won and Ultimate each
    /// cover it, and it sells all three.
    static let family = AppFamily.both
    /// `<team>.com.blainemiller.suite`: the keychain group every app of the Suite shares.
    static let keychainGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    static let cloudContainer = "iCloud.com.blainemiller.suite"

    /// The seven memberships this app sells: Miller Suite, Player Won and
    /// Ultimate, monthly and yearly, and Ultimate Lifetime.
    static var productIDs: [String] {
        StoreKitSuiteSource.productIDs(bundleID: bundleID, family: family)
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

    /// Every plan includes this game.
    static func coversGame(_ owned: Owned) -> Bool {
        owned.tier.flatMap(SuiteTier.init(rawValue:))?.covers(family) ?? false
    }

    /// The way in appears only once the App Store lists plans, or for someone who owns one.
    static func showsEntry(planCount: Int, owned: Owned) -> Bool {
        planCount > 0 || owned.tier != nil
    }

    /// Whether what they have already includes this plan, so it isn't sold to
    /// them again. Someone with a running plan can still get the lifetime one.
    static func includes(planID: String, owned: Owned) -> Bool {
        guard let mine = owned.tier.flatMap(SuiteTier.init(rawValue:)), let plan = SuiteProductID.parse(planID) else { return false }
        if owned.lifetime { return true }
        return !plan.isLifetime && plan.tier <= mine
    }

    /// Nothing more to sell to someone who has Ultimate Lifetime.
    static func offersPlans(to owned: Owned) -> Bool { !owned.lifetime }

    /// UI tests stay away from the App Store unless a test brings its own store.
    static func usesStore(uiTestMode: Bool, asked: Bool) -> Bool { !uiTestMode || asked }
}
