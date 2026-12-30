//
//  FlyerAccess.swift
//  WiseFlyer
//
//  Who may use what. Pure rules: StoreKit lives in FlyerShop.
//

import Foundation

struct FlyerAccess: Equatable, Sendable {
    /// The classic game is free up to this level. Attack, races and iMessage have
    /// no limit, so two players always fly under the same rules.
    static let freeLevels = 25

    /// Product ids bought in this app and not refunded.
    var owned: Set<String> = []
    /// Bought the app when it cost money: keeps everything, also what comes later.
    var earlierBuyer = false
    /// Miller Suite, Player Won or Ultimate, from this app or another one.
    var member = false
    /// Whether the App Store has said who this player is, now or on an earlier
    /// launch. Until then nobody is stopped: they may well have paid.
    var settled = false

    var hasEverything: Bool { earlierBuyer || member || owned.contains(FlyerProduct.everything) }
    var hasEndless: Bool { hasEverything || owned.contains(FlyerProduct.endless) }

    /// The level a classic round is held at; nil: none.
    var levelLimit: Int? { hasEndless || !settled ? nil : Self.freeLevels }

    func owns(_ pack: LookPack) -> Bool { hasEverything || owned.contains(pack.productID) }

    func canUse(_ item: LookItem) -> Bool {
        guard item != LookCatalog.original(item.kind) else { return true }
        guard let pack = LookCatalog.pack(of: item) else { return false }
        return owns(pack)
    }

    /// Whether a set of pipes may be used: a style from the pipe pack, or the pipes of an owned map.
    func canUsePipes(_ look: String) -> Bool {
        if look == Loadout.matchMap || look == FlightLook.original { return true }
        return LookCatalog.packs.contains { owns($0) && $0.items.contains { $0.look == look && ($0.kind == .pipes || $0.kind == .map) } }
    }

    /// Something is still for sale here.
    var hasMoreToBuy: Bool { !hasEverything }
}

/// The rule for people who paid for Wise Flyer before it became free: they keep everything.
enum EarlierBuyer {
    /// The first build that is free to download. Every build sold before it has a lower number.
    static let firstFreeBuild = 51
    /// Builds up to 2026 were numbered "1.0.8", "1.0.42" and so on, which the
    /// App Store reports as they are; those compare against this version.
    static let firstFreeVersion = "1.11.0"

    enum StoreAnswer: Equatable, Sendable { case yes, no, unknown }

    /// - Parameters:
    ///   - remembered: the last clear answer on this device.
    ///   - hadGameBefore: this device played a version from before the free one.
    static func decide(_ answer: StoreAnswer, remembered: Bool?, hadGameBefore: Bool) -> (paid: Bool, settled: Bool) {
        switch answer {
        case .yes: return (true, true)
        case .no: return (false, true)
        case .unknown:
            // The App Store could not be asked. Keep the last answer; without one, never lock out a player who was here before.
            if let remembered { return (remembered, true) }
            return (hadGameBefore, false)
        }
    }
}

enum FlyerMath {
    /// Endless levels and every pack bought one by one; nil while a price is missing.
    static func separately(_ prices: [String: Decimal]) -> Decimal? {
        var total: Decimal = 0
        for id in FlyerProduct.all where id != FlyerProduct.everything {
            guard let price = prices[id] else { return nil }
            total += price
        }
        guard let everything = prices[FlyerProduct.everything], total > everything else { return nil }
        return total
    }
}
