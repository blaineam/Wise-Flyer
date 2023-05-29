//
//  Score.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import Foundation

struct Score {
    static func registerScore(_ score: Int) {
        Score.bestScore { (bestScore) in
            if(score > bestScore) {
                setBestScore(bestScore: score)
            }
        }
       
    }
    
    static func setBestScore(bestScore: Int) {
        GameCenter().reportScore(score:bestScore);
        let userDefaults = UserDefaults.standard
        userDefaults.set(bestScore, forKey: "bestScore")
        userDefaults.synchronize()
    }
    
    static func bestScore(done: @escaping (Int) -> Void) {
//        return UserDefaults.standard.integer(forKey: "bestScore")
        GameCenter().getBestScore { (score) in
            let userDefaults = UserDefaults.standard
            userDefaults.set(score, forKey: "bestScore")
            userDefaults.synchronize()
            done(Int(score));
        }
    }
    
    
    static func bestScoreCache() -> Int {
        return UserDefaults.standard.integer(forKey: "bestScore")
    }
}
