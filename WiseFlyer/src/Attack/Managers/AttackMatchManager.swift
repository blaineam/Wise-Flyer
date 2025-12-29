//
//  AttackMatchManager.swift
//  WiseFlyer
//
//  Manages Wise Flyer Attack multiplayer matches using GameCenter's
//  GKTurnBasedMatch API for asynchronous turn-based gameplay.
//

import Foundation
import GameKit
import UIKit

// MARK: - Delegate Protocol

/// Delegate for Attack match events
protocol AttackMatchManagerDelegate: AnyObject {
    /// Called when a match is received (new or loaded)
    func matchManager(_ manager: AttackMatchManager, didReceiveMatch match: AttackMatch)

    /// Called when an error occurs
    func matchManager(_ manager: AttackMatchManager, didFailWithError error: Error)

    /// Called when a player wants to quit a match
    func matchManager(_ manager: AttackMatchManager, playerWantsToQuit match: GKTurnBasedMatch)

    /// Called when it becomes the local player's turn
    func matchManager(_ manager: AttackMatchManager, isNowPlayerTurn match: AttackMatch)
}

// MARK: - Attack Match Manager

/// Singleton manager for Wise Flyer Attack multiplayer matches.
class AttackMatchManager: NSObject {

    // MARK: - Singleton

    static let shared = AttackMatchManager()

    // MARK: - Properties

    /// Delegate for match events
    weak var delegate: AttackMatchManagerDelegate?

    /// Currently active GameKit match
    private(set) var currentGKMatch: GKTurnBasedMatch?

    /// Currently active decoded match
    private(set) var currentMatch: AttackMatch?

    /// Whether the manager is ready (player authenticated)
    var isReady: Bool {
        return GKLocalPlayer.local.isAuthenticated
    }

    // MARK: - Initialization

    private override init() {
        super.init()
    }

    /// Register for turn-based match notifications
    func registerForEvents() {
        GKLocalPlayer.local.register(self)
        print("🎮 AttackMatchManager registered for events")
    }

    // MARK: - Find/Create Match

    /// Show the turn-based matchmaker UI
    func findMatch() {
        guard isReady else {
            delegate?.matchManager(self, didFailWithError: AttackMatchError.notAuthenticated)
            return
        }

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = "Let's play Wise Flyer Attack! Can you beat my score?"

        let viewController = GKTurnBasedMatchmakerViewController(matchRequest: request)
        viewController.turnBasedMatchmakerDelegate = self

        presentViewController(viewController)
    }

    /// Create a match and get the match ID (for iMessage integration)
    /// - Parameter completion: Called with match ID on success
    func createMatch(completion: @escaping (String?) -> Void) {
        guard isReady else {
            completion(nil)
            return
        }

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2

        GKTurnBasedMatch.find(for: request) { [weak self] match, error in
            if let match = match {
                self?.handleNewMatch(match)
                completion(match.matchID)
            } else {
                completion(nil)
            }
        }
    }

    /// Load a specific match by ID (for deep linking)
    /// - Parameters:
    ///   - matchID: The match ID to load
    ///   - completion: Called with the decoded match or nil
    func loadMatch(id matchID: String, completion: @escaping (AttackMatch?) -> Void) {
        GKTurnBasedMatch.load(withID: matchID) { [weak self] match, error in
            guard let match = match, let self = self else {
                completion(nil)
                return
            }

            self.currentGKMatch = match

            if let data = match.matchData, !data.isEmpty {
                do {
                    let attackMatch = try AttackMatchCoder.decode(data)
                    self.currentMatch = attackMatch
                    completion(attackMatch)
                } catch {
                    completion(nil)
                }
            } else {
                completion(nil)
            }
        }
    }

    /// Load all active matches for the current player
    func loadActiveMatches(completion: @escaping ([AttackMatch]) -> Void) {
        GKTurnBasedMatch.loadMatches { matches, error in
            guard let matches = matches else {
                completion([])
                return
            }

            var attackMatches: [AttackMatch] = []

            for match in matches {
                if let data = match.matchData, !data.isEmpty {
                    if let attackMatch = try? AttackMatchCoder.decode(data) {
                        attackMatches.append(attackMatch)
                    }
                }
            }

            completion(attackMatches)
        }
    }

    // MARK: - Match Handling

    private func handleNewMatch(_ gkMatch: GKTurnBasedMatch) {
        currentGKMatch = gkMatch

        if let existingData = gkMatch.matchData, !existingData.isEmpty {
            // Existing match - decode state
            do {
                let attackMatch = try AttackMatchCoder.decode(existingData)
                currentMatch = attackMatch
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            } catch {
                delegate?.matchManager(self, didFailWithError: error)
            }
        } else {
            // New match - create initial state
            let attackMatch = createNewMatch(gkMatch: gkMatch)
            currentMatch = attackMatch
            saveAndAdvanceTurn(match: attackMatch)
            delegate?.matchManager(self, didReceiveMatch: attackMatch)
        }
    }

    private func createNewMatch(gkMatch: GKTurnBasedMatch) -> AttackMatch {
        let localPlayer = GKLocalPlayer.local

        let players = gkMatch.participants.compactMap { participant -> AttackPlayer? in
            guard let player = participant.player else { return nil }
            return AttackPlayer(
                playerID: player.gamePlayerID,
                displayName: player.displayName,
                letters: [],
                isCurrentTurn: player.gamePlayerID == localPlayer.gamePlayerID
            )
        }

        // First player generates seed for round 1
        let firstRound = AttackRound(
            roundNumber: 1,
            seed: SeededRandom.generateSeed(),
            attempts: [],
            scoreToBeat: nil
        )

        return AttackMatch(
            matchID: gkMatch.matchID,
            createdAt: Date(),
            currentRoundNumber: 1,
            players: players,
            rounds: [firstRound],
            status: .active
        )
    }

    // MARK: - Turn Management

    /// Submit the current player's round attempt
    /// - Parameters:
    ///   - score: Score achieved
    ///   - ghostData: Ghost replay data for this attempt
    func submitRoundAttempt(score: Int, ghostData: GhostReplayData) {
        guard var currentMatch = currentMatch,
              let gkMatch = currentGKMatch else {
            print("❌ Cannot submit: no active match")
            return
        }

        let localPlayerID = GKLocalPlayer.local.gamePlayerID

        // Find current round
        guard var currentRound = currentMatch.rounds.last else {
            print("❌ Cannot submit: no current round")
            return
        }

        // Create attempt
        let attempt = RoundAttempt(
            playerID: localPlayerID,
            score: score,
            ghostData: ghostData,
            timestamp: Date(),
            isComplete: true
        )

        currentRound.attempts.append(attempt)

        // Process based on attempt count
        if currentRound.attempts.count == 1 {
            // First attempt - set score to beat
            currentRound.scoreToBeat = score
            print("📊 First attempt complete - Score to beat: \(score)")
        } else {
            // Second attempt - determine letter assignment
            processRoundEnd(&currentMatch, round: &currentRound)
        }

        // Update round in match
        currentMatch.rounds[currentMatch.rounds.count - 1] = currentRound

        // Save the match state
        self.currentMatch = currentMatch

        // Advance turn
        saveAndAdvanceTurn(match: currentMatch)
    }

    private func processRoundEnd(_ match: inout AttackMatch, round: inout AttackRound) {
        guard round.attempts.count == 2 else { return }

        let firstAttempt = round.attempts[0]
        let secondAttempt = round.attempts[1]

        // Determine who gets a letter
        let loserID: String?
        if secondAttempt.score < firstAttempt.score {
            loserID = secondAttempt.playerID
            print("📉 Second player failed to beat score")
        } else if secondAttempt.score > firstAttempt.score {
            loserID = firstAttempt.playerID
            print("📈 Second player beat the score!")
        } else {
            loserID = nil
            print("🤝 Tie - no letter assigned")
        }

        // Assign letter if there's a loser
        if let loserID = loserID {
            match.assignLetter(to: loserID)
        }

        // Check for match completion
        match.checkForMatchEnd()

        // If match continues, start new round
        if match.status == .active {
            // Loser of this round goes first next round
            let firstPlayerNextRound = loserID ?? firstAttempt.playerID
            match.startNewRound(firstPlayerID: firstPlayerNextRound)
        }
    }

    private func saveAndAdvanceTurn(match: AttackMatch) {
        guard let gkMatch = currentGKMatch else { return }

        do {
            let data = try AttackMatchCoder.encode(match)

            if match.status == .completed {
                // End the match
                gkMatch.endMatchInTurn(
                    withMatch: data,
                    completionHandler: { [weak self] error in
                        if let error = error {
                            self?.delegate?.matchManager(self!, didFailWithError: error)
                        } else {
                            print("🏆 Match ended successfully")
                        }
                    }
                )
            } else {
                // Find next participant
                let nextParticipants = gkMatch.participants.filter {
                    $0.player?.gamePlayerID != GKLocalPlayer.local.gamePlayerID
                }

                gkMatch.endTurn(
                    withNextParticipants: nextParticipants,
                    turnTimeout: GKTurnTimeoutDefault,
                    match: data,
                    completionHandler: { [weak self] error in
                        if let error = error {
                            self?.delegate?.matchManager(self!, didFailWithError: error)
                        } else {
                            print("➡️ Turn ended, passed to opponent")
                        }
                    }
                )
            }
        } catch {
            delegate?.matchManager(self, didFailWithError: error)
        }
    }

    // MARK: - Match Actions

    /// Quit the current match
    func quitCurrentMatch() {
        guard let gkMatch = currentGKMatch else { return }

        // If it's our turn, end match. Otherwise, just quit.
        if gkMatch.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID {
            gkMatch.participantQuitInTurn(
                with: .quit,
                nextParticipants: gkMatch.participants.filter {
                    $0.player?.gamePlayerID != GKLocalPlayer.local.gamePlayerID
                },
                turnTimeout: GKTurnTimeoutDefault,
                match: gkMatch.matchData ?? Data(),
                completionHandler: nil
            )
        } else {
            gkMatch.participantQuitOutOfTurn(with: .quit, completionHandler: nil)
        }

        currentGKMatch = nil
        currentMatch = nil
    }

    // MARK: - Helpers

    private func presentViewController(_ viewController: UIViewController) {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootVC = windowScene.windows.first?.rootViewController else {
            return
        }
        rootVC.present(viewController, animated: true)
    }
}

// MARK: - GKTurnBasedMatchmakerViewControllerDelegate

extension AttackMatchManager: GKTurnBasedMatchmakerViewControllerDelegate {

    func turnBasedMatchmakerViewControllerWasCancelled(_ viewController: GKTurnBasedMatchmakerViewController) {
        viewController.dismiss(animated: true)
    }

    func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        delegate?.matchManager(self, didFailWithError: error)
    }

    func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFind match: GKTurnBasedMatch) {
        viewController.dismiss(animated: true)
        handleNewMatch(match)
    }
}

// MARK: - GKLocalPlayerListener

extension AttackMatchManager: GKLocalPlayerListener {

    func player(_ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool) {
        print("📬 Received turn event for match: \(match.matchID)")
        currentGKMatch = match

        if let data = match.matchData, !data.isEmpty {
            do {
                let attackMatch = try AttackMatchCoder.decode(data)
                currentMatch = attackMatch

                if didBecomeActive {
                    delegate?.matchManager(self, isNowPlayerTurn: attackMatch)
                } else {
                    delegate?.matchManager(self, didReceiveMatch: attackMatch)
                }
            } catch {
                delegate?.matchManager(self, didFailWithError: error)
            }
        }
    }

    func player(_ player: GKPlayer, wantsToQuitMatch match: GKTurnBasedMatch) {
        delegate?.matchManager(self, playerWantsToQuit: match)
    }

    func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        print("🏁 Match ended: \(match.matchID)")
        if match.matchID == currentGKMatch?.matchID {
            // Refresh the match data
            if let data = match.matchData, let attackMatch = try? AttackMatchCoder.decode(data) {
                currentMatch = attackMatch
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            }
        }
    }
}

// MARK: - Error Types

enum AttackMatchError: LocalizedError {
    case notAuthenticated
    case noMatchData
    case encodingFailed
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Please sign in to Game Center to play Attack mode."
        case .noMatchData:
            return "Could not load match data."
        case .encodingFailed:
            return "Failed to save match state."
        case .decodingFailed:
            return "Failed to load match state."
        }
    }
}
