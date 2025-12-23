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
                guard let topViewController = self.getTopViewController() else {
                    print("Could not find top view controller for Game Center authentication")
                    return
                }
                topViewController.present(ViewController!, animated: true, completion: nil)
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

        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardIdentifier]) { error in
            if let error = error {
                print("Error reporting score: \(error)")
            }
        }
    }
    
    @objc func getBestScore(completionHandler: @escaping (Int64) -> Void){
        if !self.gcEnabled() {
            completionHandler( 0 )
            return
        }

        GKLeaderboard.loadLeaderboards(IDs: [leaderboardIdentifier]) { leaderboards, error in
            guard let leaderboard = leaderboards?.first else {
                completionHandler(0)
                return
            }

            leaderboard.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)) { local, entries, totalPlayerCount, error in
                if let localEntry = local {
                    completionHandler(Int64(localEntry.score))
                } else {
                    completionHandler(0)
                }
            }
        }
    }
    
    
    @available(iOS, deprecated: 26.0, message: "Using legacy Game Center UI")
    @objc func showLeaderboard(delegate: GKGameCenterControllerDelegate) {
        if !self.gcEnabled() {
            // TODO: inform user they are not signed into game center
            return
        }

        guard let topViewController = getTopViewController() else {
            print("Could not find top view controller")
            return
        }

        let gcVC = GKGameCenterViewController(leaderboardID: leaderboardIdentifier, playerScope: .global, timeScope: .allTime)
        gcVC.gameCenterDelegate = delegate
        topViewController.present(gcVC, animated: true, completion: nil)
    }

    private func getTopViewController() -> UIViewController? {
        // Try to get window from active window scene (iOS 13+)
        if let windowScene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
           let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first {
            return window.rootViewController
        }

        // Fallback to app delegate window for older iOS versions
        if let window = UIApplication.shared.delegate?.window as? UIWindow {
            return window.rootViewController
        }

        return nil
    }
}
