//
//  Score.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import Foundation

struct Score {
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
                AppStoreRatingManager.shared.requestReviewIfAppropriate()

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

    static func setBestScore(bestScore: Int) {
        GameCenter().reportScore(score: bestScore)
        UserDefaults.standard.set(bestScore, forKey: "bestScore")
    }

    static func bestScore(done: @escaping (Int) -> Void) {
        GameCenter().getBestScore { (score) in
            UserDefaults.standard.set(score, forKey: "bestScore")
            done(Int(score))
        }
    }


    static func bestScoreCache() -> Int {
        return UserDefaults.standard.integer(forKey: "bestScore")
    }
}
