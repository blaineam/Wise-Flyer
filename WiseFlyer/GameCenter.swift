//
//  GameCenter.swift
//  FlappySwift
//
//  Created by Giordano Scalzo on 07/03/2015.
//  Copyright (c) 2015 Effective Code. All rights reserved.
//
import GameKit

/// Maximum plausible score for a single game session.
/// Used to reject obviously tampered score submissions.
private let maxPlausibleScore = 9999

class GameCenter: NSObject {
    /// True when a leaderboard score is inside the plausible 0...9999 range.
    static func isPlausibleScore(_ score: Int) -> Bool {
        score >= 0 && score <= maxPlausibleScore
    }

    var leaderboardIdentifier = "Rankings"
    var gcDefaultLeaderBoard = ""

    // MARK: - AUTHENTICATE LOCAL PLAYER
    func authenticateLocalPlayer() {
        let localPlayer: GKLocalPlayer = GKLocalPlayer.local

        localPlayer.authenticateHandler = {(ViewController, error) -> Void in
            if((ViewController) != nil) {
                // 1. Show login if player is not logged in
                guard let topViewController = self.getTopViewController() else {
                    #if DEBUG
                    print("Could not find top view controller for Game Center authentication")
                    #endif
                    return
                }
                topViewController.present(ViewController!, animated: true, completion: nil)
            } else if (localPlayer.isAuthenticated) {
                // 2. Player is already authenticated & logged in, load game center
                SecureStorage.migrateFromUserDefaults(key: "gcEnabled")
                _ = SecureStorage.setBool(true, forKey: "gcEnabled")
                // Get the default leaderboard ID
                localPlayer.loadDefaultLeaderboardIdentifier(completionHandler: { (leaderboardIdentifer, error) in
                    if error != nil {
                        #if DEBUG
                        print(error ?? "Error Authenticating Game Center")
                        #endif
                    } else { self.gcDefaultLeaderBoard = leaderboardIdentifer! }
                })

            } else {
                // 3. Game center is not enabled on the users device
                _ = SecureStorage.setBool(false, forKey: "gcEnabled")
                #if DEBUG
                print("Local player could not be authenticated!")
                print(error ?? "Error Authenticating Game Center")
                #endif
            }
        }
    }

    func gcEnabled() -> Bool {
        // Check Keychain first, fall back to UserDefaults for migration
        if let _ = SecureStorage.getString(forKey: "gcEnabled") {
            return SecureStorage.getBool(forKey: "gcEnabled")
        }
        return UserDefaults.standard.bool(forKey: "gcEnabled")
    }

    @objc func reportScore(score: Int){
        if !self.gcEnabled() {
            return
        }

        // Validate score is within plausible range
        guard Self.isPlausibleScore(score) else {
            #if DEBUG
            print("🔴 Rejected implausible score: \(score)")
            #endif
            return
        }

        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardIdentifier]) { error in
            #if DEBUG
            if let error = error {
                print("Error reporting score: \(error)")
            }
            #endif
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


    /// Shows the system leaderboard sheet via `GKAccessPoint.trigger`, the
    /// iOS 26 replacement for the deprecated `GKGameCenterViewController`.
    /// The system owns presentation and dismissal — no delegate needed.
    @objc func showLeaderboard() {
        if !self.gcEnabled() {
            return
        }
        GKAccessPoint.shared.trigger(
            leaderboardID: leaderboardIdentifier,
            playerScope: .global,
            timeScope: .allTime
        ) {}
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
