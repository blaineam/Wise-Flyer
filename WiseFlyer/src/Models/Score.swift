//
//  Score.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import Foundation

struct Score {
    /// Source of the Game Center best score. Production always asks the real
    /// leaderboard; tests substitute a closure (testability seam only).
    static var gameCenterBestScore: (@escaping (Int64) -> Void) -> Void = { completion in
        GameCenter().getBestScore(completionHandler: completion)
    }

    static func registerScore(_ score: Int, onNewBest: ((Int) -> Void)? = nil) {
        #if DEBUG
        print("📝 Registering score: \(score)")
        #endif
        Score.bestScore { (bestScore) in
            #if DEBUG
            print("📊 Current best score: \(bestScore), New score: \(score)")
            #endif
            if(score > bestScore) {
                #if DEBUG
                print("✨ New best score detected! Old: \(bestScore), New: \(score)")
                #endif
                setBestScore(bestScore: score)

                // Track new best score for app store rating
                AppStoreRatingManager.shared.incrementSignificantActionCount()
                // Never within a week of the shop.
                Task { @MainActor in
                    if PlansOffer.center.mayAskForReview { AppStoreRatingManager.shared.requestReviewIfAppropriate() }
                }

                // Notify caller of new best score
                #if DEBUG
                print("🔔 Calling onNewBest callback")
                #endif
                onNewBest?(score)
            } else {
                #if DEBUG
                print("❌ Not a new best score. Best: \(bestScore), Current: \(score)")
                #endif
            }
        }

    }

    /// Records a new best without asking for an App Store review.
    static func keepBest(_ score: Int) {
        if score > bestScoreCache() { setBestScore(bestScore: score) }
    }

    static func setBestScore(bestScore: Int) {
        if !UITestMode.isActive {
            GameCenter().reportScore(score: bestScore)
        }
        AppDefaults.store.set(bestScore, forKey: "bestScore")
    }

    static func bestScore(done: @escaping (Int) -> Void) {
        gameCenterBestScore { (score) in
            // Game Center returns 0 when disabled/unauthenticated — never
            // let that clobber a higher local best (it reset the local
            // best to 0 every game for players with Game Center off).
            let local = AppDefaults.store.integer(forKey: "bestScore")
            let best = max(Int(score), local)
            AppDefaults.store.set(best, forKey: "bestScore")
            done(best)
        }
    }


    static func bestScoreCache() -> Int {
        return AppDefaults.store.integer(forKey: "bestScore")
    }
}
