//
//  GameCenterMatchmakerView.swift
//  WiseFlyer
//
//  SwiftUI wrapper for GKTurnBasedMatchmakerViewController to properly
//  present GameCenter's matchmaking UI within SwiftUI view hierarchy.
//

import SwiftUI
import GameKit

/// SwiftUI wrapper for presenting GameCenter's turn-based matchmaker
struct GameCenterMatchmakerView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    /// Called when a match is found or created
    var onMatchFound: (GKTurnBasedMatch) -> Void

    /// Called when matchmaking fails
    var onError: ((Error) -> Void)?

    /// Called when user cancels matchmaking
    var onCancel: (() -> Void)?

    func makeUIViewController(context: Context) -> GKTurnBasedMatchmakerViewController {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = String(localized: "Let's play Wise Flyer Attack! Can you beat my score?")

        let matchmakerVC = GKTurnBasedMatchmakerViewController(matchRequest: request)
        matchmakerVC.turnBasedMatchmakerDelegate = context.coordinator
        return matchmakerVC
    }

    func updateUIViewController(_ uiViewController: GKTurnBasedMatchmakerViewController, context: Context) {
        // No updates needed
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, GKTurnBasedMatchmakerViewControllerDelegate {
        let parent: GameCenterMatchmakerView

        init(_ parent: GameCenterMatchmakerView) {
            self.parent = parent
        }

        func turnBasedMatchmakerViewControllerWasCancelled(_ viewController: GKTurnBasedMatchmakerViewController) {
            #if DEBUG
            print("🎮 Matchmaker cancelled by user")
            #endif
            parent.onCancel?()
            parent.dismiss()
        }

        func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFailWithError error: Error) {
            #if DEBUG
            print("❌ Matchmaker error: \(error.localizedDescription)")
            #endif
            parent.onError?(error)
            parent.dismiss()
        }

        func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFind match: GKTurnBasedMatch) {
            #if DEBUG
            print("✅ Match found: \(match.matchID)")
            #endif
            parent.onMatchFound(match)
            parent.dismiss()
        }
    }
}
