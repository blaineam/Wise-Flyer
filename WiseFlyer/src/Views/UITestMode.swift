//
//  UITestMode.swift
//  WiseFlyer
//
//  Deterministic launch mode for the WiseFlyerUITests XCUITest suite.
//
//  DEBUG builds only: in Release `isActive` is the constant `false` and every
//  flag reads as absent, so production behaviour is unchanged. The launch
//  argument `-UITestMode YES` turns it on. In that mode the app:
//    - reads and writes an isolated UserDefaults suite, wiped at every launch
//      (best score, attack submission tracking, rating-prompt counters), so
//      a run never touches the player's real data;
//    - never authenticates or talks to Game Center (no sign-in sheet, no
//      leaderboard, no turn-based match calls), plays no music and runs with
//      UIKit/SwiftUI animations off;
//    - seeds fictional attack matches (the screenshot rig's Riley and Casey
//      plus the extra fixtures below) and opens them locally;
//    - shows a stub in place of the Game Center matchmaker.
//
//  Optional flags (each followed by a value):
//    -UITestBestScore <n>             seeded local best score (default 0)
//    -UITestGameCenter signedIn|signedOut   attack menu sign-in state
//    -UITestAttackFixtures standard|empty   seeded attack matches
//    -UITestRoundScore <n>            replaces the score of the next attack
//                                     round (a crash scores 0; this reaches
//                                     the win and tie results)
//    -UITestRoute about|attack|attackError|matchEnd-win|matchEnd-loss|looks|paywall|levelLimit
//    -UITestAccess free|endless|everything|<pack>,<pack>   what the player owns (default free)
//

import Foundation
import UIKit
import SwiftUI
import GameKit

enum UITestMode {
    static let launchFlag = "-UITestMode"

    #if DEBUG
    static let isActive = ProcessInfo.processInfo.arguments.contains(launchFlag)

    /// The argument that follows `flag`, only while UI-test mode is on.
    static func value(for flag: String) -> String? {
        guard isActive else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
    #else
    static let isActive = false
    static func value(for flag: String) -> String? { nil }
    #endif

    static var bestScoreSeed: Int { value(for: "-UITestBestScore").flatMap(Int.init) ?? 0 }
    static var isGameCenterSignedIn: Bool { value(for: "-UITestGameCenter") != "signedOut" }
    static var seedsAttackFixtures: Bool { value(for: "-UITestAttackFixtures") != "empty" }
    static var forcedRoundScore: Int? { value(for: "-UITestRoundScore").flatMap(Int.init) }
    static var route: String? { value(for: "-UITestRoute") }

    /// What the player owns when a UI test runs without a store. Screenshots show the full game.
    static var ownedProducts: Set<String> {
        if ScreenshotMode.isActive { return [FlyerProduct.everything] }
        switch value(for: "-UITestAccess") {
        case nil, "free": return []
        case "endless": return [FlyerProduct.endless]
        case "everything": return [FlyerProduct.everything]
        case let packs?: return Set(packs.split(separator: ",").map { FlyerProduct.pack(String($0)) })
        }
    }

    /// The isolated defaults suite. Never the app's own domain.
    static let defaultsSuiteName = "com.cenode.TechyOwlFlyer.uitest"

    /// Called first thing at launch. No-op unless UI-test mode is on.
    static func configureAtLaunch() {
        guard isActive else { return }
        // The isolated store is wiped as it is created (see AppDefaults).
        AppDefaults.store.set(bestScoreSeed, forKey: "bestScore")
        // A test that brings its own store plays a new player. The seeded best score must not make them someone
        // who was here before the game was free, which is what counts when the store can't say who bought the app.
        if value(for: "-UITestSuiteStore") == "YES" { Hangar.markNewPlayer(defaults: AppDefaults.store) }
        AttackMatchManager.shared.submissionDefaults = AppDefaults.store
        // Game Center is never asked for a best score.
        Score.gameCenterBestScore = { completion in completion(0) }
        UIView.setAnimationsEnabled(false)
    }
}

/// The UserDefaults the app keeps its own state in: `.standard`, except in
/// UI-test mode, where it is an isolated suite wiped at launch.
enum AppDefaults {
    static let store: UserDefaults = {
        #if DEBUG
        if UITestMode.isActive, let suite = UserDefaults(suiteName: UITestMode.defaultsSuiteName) {
            suite.removePersistentDomain(forName: UITestMode.defaultsSuiteName)
            return suite
        }
        #endif
        return .standard
    }()
}

#if DEBUG
/// Fictional attack matches for the UI tests, on top of the screenshot rig's
/// Riley (pending) and Casey (waiting).
enum UITestAttackFixtures {
    /// Pending, match point against you: you already hold A-T-T-A-C, so
    /// failing to beat 9 spells ATTACK.
    static func jordan(youID: String) -> AttackMatch {
        let you = AttackPlayer(playerID: youID, displayName: "You", letters: [.A1, .T1, .T2, .A2, .C], isCurrentTurn: true)
        let jordan = AttackPlayer(playerID: "demo.jordan", displayName: "Jordan", letters: [.A1, .T1], isCurrentTurn: false)
        let round = AttackRound(roundNumber: 8, seed: 99, attempts: [
            RoundAttempt(playerID: "demo.jordan", score: 9, ghostData: nil, timestamp: Date(), isComplete: true)
        ], scoreToBeat: 9)
        return AttackMatch(matchID: "demo.jordan", createdAt: Date(), currentRoundNumber: 8,
                           players: [jordan, you], rounds: [round], status: .active)
    }

    /// Pending, the opponent's match point: they hold A-T-T-A-C, so beating 3
    /// wins the match.
    static func morgan(youID: String) -> AttackMatch {
        let you = AttackPlayer(playerID: youID, displayName: "You", letters: [.A1], isCurrentTurn: true)
        let morgan = AttackPlayer(playerID: "demo.morgan", displayName: "Morgan", letters: [.A1, .T1, .T2, .A2, .C], isCurrentTurn: false)
        let round = AttackRound(roundNumber: 7, seed: 5, attempts: [
            RoundAttempt(playerID: "demo.morgan", score: 3, ghostData: nil, timestamp: Date(), isComplete: true)
        ], scoreToBeat: 3)
        return AttackMatch(matchID: "demo.morgan", createdAt: Date(), currentRoundNumber: 7,
                           players: [morgan, you], rounds: [round], status: .active)
    }

    /// A fresh match where you go first (no attempts, nothing to beat).
    static func firstPlayer(id: String, opponent: String, youID: String) -> AttackMatch {
        let you = AttackPlayer(playerID: youID, displayName: "You", letters: [], isCurrentTurn: true)
        let them = AttackPlayer(playerID: "demo.\(opponent.lowercased())", displayName: opponent, letters: [], isCurrentTurn: false)
        let round = AttackRound(roundNumber: 1, seed: 11, attempts: [], scoreToBeat: nil)
        return AttackMatch(matchID: id, createdAt: Date(), currentRoundNumber: 1,
                           players: [you, them], rounds: [round], status: .active)
    }
}

/// Stands in for GKTurnBasedMatchmakerViewController in UI-test mode: the
/// real one needs a signed-in Game Center account.
struct UITestMatchmakerStub: View {
    let onCreateDemoMatch: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Text(verbatim: "Matchmaker (UI test stub)")
                    .accessibilityIdentifier("attack.matchmaker.title")
                Button(action: onCreateDemoMatch) {
                    Text(verbatim: "Create demo match")
                }
                .accessibilityIdentifier("attack.matchmaker.createDemo")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("attack.matchmaker.stub")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) { Text(verbatim: "Cancel") }
                        .accessibilityIdentifier("attack.matchmaker.cancel")
                }
            }
        }
    }
}
#endif
