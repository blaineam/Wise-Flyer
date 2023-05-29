//
//  GameCenter.swift
//  FlappySwift
//
//  Created by Giordano Scalzo on 07/03/2015.
//  Copyright (c) 2015 Effective Code. All rights reserved.
//
import GameKit

class GameCenter: NSObject {
    var leaderboardIdentifier = "Rankings"
    var gcDefaultLeaderBoard = ""
    
    // MARK: - AUTHENTICATE LOCAL PLAYER
    func authenticateLocalPlayer() {
        let localPlayer: GKLocalPlayer = GKLocalPlayer.local
        
        localPlayer.authenticateHandler = {(ViewController, error) -> Void in
            if((ViewController) != nil) {
                // 1. Show login if player is not logged in
                let topViewController = UIApplication.shared.delegate!.window!!.rootViewController
                topViewController?.present(ViewController!, animated: true, completion: nil)
            } else if (localPlayer.isAuthenticated) {
                // 2. Player is already authenticated & logged in, load game center
                UserDefaults.standard.set(true, forKey: "gcEnabled")
                UserDefaults.standard.synchronize()
                // Get the default leaderboard ID
                localPlayer.loadDefaultLeaderboardIdentifier(completionHandler: { (leaderboardIdentifer, error) in
                    if error != nil { print(error ?? "Error Authenticating Game Center")
                    } else { self.gcDefaultLeaderBoard = leaderboardIdentifer! }
                })
                
            } else {
                // 3. Game center is not enabled on the users device
                UserDefaults.standard.set(false, forKey: "gcEnabled")
                UserDefaults.standard.synchronize()
                print("Local player could not be authenticated!")
                print(error ?? "Error Authenticating Game Center")
            }
        }
    }
    
    func gcEnabled() -> Bool {
        return UserDefaults.standard.bool(forKey: "gcEnabled");
    }
    
    @objc func reportScore(score: Int){
        if !self.gcEnabled() {
            return
        }
        let gkScore = GKScore(leaderboardIdentifier: leaderboardIdentifier)
        gkScore.value = Int64(score)
        
        GKScore.report([gkScore], withCompletionHandler: nil)
    }
    
    @objc func getBestScore(completionHandler: @escaping (Int64) -> Void){
        if !self.gcEnabled() {
            completionHandler( 0 )
        }
        GKLeaderboard.loadLeaderboards { (leaderboards, error) in
            if leaderboards != nil {
                for leaderboard in leaderboards ?? [] {
                if(leaderboard.identifier == self.leaderboardIdentifier){
                    leaderboard.loadScores(completionHandler: { (scores, err) in
                        if leaderboard.localPlayerScore?.value != nil {
                            completionHandler(leaderboard.localPlayerScore?.value ?? 0);
                        } else{
                            completionHandler(0)
                        }
                    })
                }
            }
            }else{
                completionHandler(0)
            }
        }
    }
    
    
    @objc func showLeaderboard(delegate: GKGameCenterControllerDelegate) {
        if !self.gcEnabled() {
            // TODO: inform user they are not signed into game center
            return
        }
        
        let topViewController = UIApplication.shared.delegate!.window!!.rootViewController
        let gcVC = GKGameCenterViewController()
        gcVC.gameCenterDelegate = delegate
        gcVC.viewState = .leaderboards
        gcVC.leaderboardIdentifier = leaderboardIdentifier
        topViewController?.present(gcVC, animated: true, completion: nil)
    }
}
