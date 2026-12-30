//
//  PlansOffer.swift
//  WiseFlyer
//
//  Shows the shop by itself, once, after the first flight that earned a medal,
//  and then rarely (SuiteOfferPolicy has the rules). It waits at Get Ready, never
//  on the crash and never in flight. Nobody who bought something sees it.
//

import MillerSuite
import SwiftUI

@MainActor
enum PlansOffer {
    /// The first medal, bronze.
    static let goodFlight = 5

    static let center = makeCenter()
    private static var isWaitingToFly = true

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: SuiteGate.bundleID, rules: .game),
            productIDs: [FlyerProduct.everything],
            isBusy: { !isWaitingToFly },
            ownership: {
                await FlyerShop.shared.load()
                let access = Hangar.shared.access
                guard access.settled else { return .unknown }
                return await .check(alreadyPaid: access.hasEverything || !access.owned.isEmpty)
            })
        center.isEnabled = !UITestMode.isActive && !ScreenshotMode.isActive
        return center
    }

    /// The classic round moved on.
    static func round(_ phase: GameViewModel.Phase, score: Int) {
        isWaitingToFly = phase == .ready
        switch phase {
        case .ready: center.calmMoment()
        case .playing, .held: center.startedSomething()
        case .gameOver: if score >= goodFlight { center.finishedSomething() }
        }
    }
}
