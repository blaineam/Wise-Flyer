//
//  iMessageMatchProvider.swift
//  WiseFlyerMessages
//
//  iMessage-specific implementation of match management.
//  Uses WiseFlyerCore types for cross-platform consistency.
//

import Foundation
import Messages
import UIKit

// MARK: - iMessage Match Provider

/// Manages Attack match state for iMessage turn-based gameplay.
/// Uses PortableAttackMatch from WiseFlyerCore for consistent match representation.
class iMessageMatchProvider {
    private weak var conversation: MSConversation?
    private weak var extensionContext: NSExtensionContext?

    private(set) var match: PortableAttackMatch

    var onTurnComplete: ((PortableAttackMatch) -> Void)?
    var onMatchComplete: ((PortableAttackMatch, String) -> Void)?

    var localPlayerID: String { _localPlayerID }
    var localPlayerDisplayName: String { _localPlayerDisplayName }

    private var _localPlayerID: String
    private var _localPlayerDisplayName: String

    init(conversation: MSConversation?,
         extensionContext: NSExtensionContext?,
         existingMatch: PortableAttackMatch?,
         playerID: String,
         playerName: String) {

        self.conversation = conversation
        self.extensionContext = extensionContext
        self._localPlayerID = playerID
        self._localPlayerDisplayName = playerName

        if let existing = existingMatch {
            self.match = existing
        } else {
            self.match = Self.createNewMatch(player1ID: playerID, player1Name: playerName)
        }
    }

    private static func createNewMatch(player1ID: String, player1Name: String) -> PortableAttackMatch {
        let player1 = PortablePlayer(
            playerID: player1ID,
            displayName: player1Name,
            letters: []
        )

        let firstRound = PortableRound(
            roundNumber: 1,
            seed: SeededRandom.generateSeed(),
            attempts: [],
            scoreToBeat: nil
        )

        return PortableAttackMatch(
            matchID: UUID().uuidString,
            createdAt: Date(),
            currentRoundNumber: 1,
            player1: player1,
            player2: nil,
            rounds: [firstRound],
            status: .active,
            currentTurnPlayerID: player1ID
        )
    }

    func joinMatch(playerID: String, playerName: String) {
        _localPlayerID = playerID
        _localPlayerDisplayName = playerName

        if match.player2 == nil {
            match.player2 = PortablePlayer(
                playerID: playerID,
                displayName: playerName,
                letters: []
            )
        }
    }

    /// Records an attempt locally without sending a message.
    /// Call this immediately when player finishes a round.
    func recordAttemptLocally(score: Int, ghostData: GhostReplayData?) {
        guard let roundIndex = match.rounds.firstIndex(where: { $0.roundNumber == match.currentRoundNumber }) else {
            return
        }

        var currentRound = match.rounds[roundIndex]

        // Don't add duplicate attempts
        if currentRound.attempts.contains(where: { $0.playerID == localPlayerID }) {
            return
        }

        let attempt = PortableAttempt(
            playerID: localPlayerID,
            score: score,
            ghostData: ghostData,
            timestamp: Date(),
            isComplete: true
        )

        currentRound.attempts.append(attempt)

        if currentRound.attempts.count == 1 {
            currentRound.scoreToBeat = score
            match.rounds[roundIndex] = currentRound

            if localPlayerID == match.player1.playerID {
                match.currentTurnPlayerID = match.player2?.playerID ?? match.player1.playerID
            } else {
                match.currentTurnPlayerID = match.player1.playerID
            }

        } else if currentRound.attempts.count == 2 {
            match.rounds[roundIndex] = currentRound
            processRoundEnd(roundIndex: roundIndex)
        }
    }

    /// Sends the current match state as an iMessage.
    /// Call this only when player is done with all their consecutive turns.
    func sendTurn() {
        print("📱 [Provider] sendTurn called - status: \(match.status), onTurnComplete set: \(onTurnComplete != nil)")
        if match.status == .completed {
            let winnerID = match.player1.hasLost ? (match.player2?.playerID ?? "") : match.player1.playerID
            print("📱 [Provider] Match completed, calling onMatchComplete")
            onMatchComplete?(match, winnerID)
        } else {
            print("📱 [Provider] Match active, calling onTurnComplete")
            onTurnComplete?(match)
        }
    }

    /// Legacy method - records attempt AND sends message (for backwards compatibility)
    func submitAttempt(score: Int, ghostData: GhostReplayData?, completion: @escaping (Bool) -> Void) {
        recordAttemptLocally(score: score, ghostData: ghostData)
        sendTurn()
        completion(true)
    }

    private func processRoundEnd(roundIndex: Int) {
        let currentRound = match.rounds[roundIndex]
        guard currentRound.attempts.count == 2 else { return }

        let firstAttempt = currentRound.attempts[0]
        let secondAttempt = currentRound.attempts[1]

        let loserID: String?
        if secondAttempt.score < firstAttempt.score {
            loserID = secondAttempt.playerID
        } else if secondAttempt.score > firstAttempt.score {
            loserID = firstAttempt.playerID
        } else {
            loserID = nil
        }

        if let loserID = loserID {
            match.assignLetter(to: loserID)
        }

        match.checkForMatchEnd()

        if match.status == .active {
            let firstPlayerNextRound: String
            if let loserID = loserID {
                firstPlayerNextRound = loserID
            } else {
                firstPlayerNextRound = firstAttempt.playerID
            }
            match.startNewRound(firstPlayerID: firstPlayerNextRound)
        }
    }

    func quitMatch() {
        match.status = .abandoned
    }

    /// Update the current round number
    func setCurrentRound(_ roundNumber: Int) {
        match.currentRoundNumber = roundNumber
    }

    /// Advance to next round after viewing a completed round's result
    /// Called when the player lost and needs to play the next round
    func advanceToNextRound() {
        guard let roundIndex = match.rounds.firstIndex(where: { $0.roundNumber == match.currentRoundNumber }) else {
            return
        }

        let currentRound = match.rounds[roundIndex]

        // Only advance if round is complete
        guard currentRound.attempts.count >= 2 else { return }

        // Process round end if not already done
        let firstAttempt = currentRound.attempts[0]
        let secondAttempt = currentRound.attempts[1]

        let loserID: String?
        if secondAttempt.score < firstAttempt.score {
            loserID = secondAttempt.playerID
        } else if secondAttempt.score > firstAttempt.score {
            loserID = firstAttempt.playerID
        } else {
            loserID = nil
        }

        // Assign letter if not already done
        if let loserID = loserID {
            // Check if letter already assigned by comparing letter counts
            let expectedLetterCount = match.rounds.prefix(roundIndex + 1).filter { round in
                guard round.attempts.count == 2 else { return false }
                let first = round.attempts[0]
                let second = round.attempts[1]
                if second.score < first.score {
                    return second.playerID == loserID
                } else if second.score > first.score {
                    return first.playerID == loserID
                }
                return false
            }.count

            let currentLetterCount = loserID == match.player1.playerID ?
                match.player1.letters.count : (match.player2?.letters.count ?? 0)

            if currentLetterCount < expectedLetterCount {
                match.assignLetter(to: loserID)
            }
        }

        match.checkForMatchEnd()

        // Start new round if match is still active and not already started
        if match.status == .active {
            let nextRoundNumber = match.currentRoundNumber + 1
            let hasNextRound = match.rounds.contains { $0.roundNumber == nextRoundNumber }

            if !hasNextRound {
                let firstPlayerNextRound: String
                if let loserID = loserID {
                    firstPlayerNextRound = loserID
                } else {
                    firstPlayerNextRound = firstAttempt.playerID
                }
                match.startNewRound(firstPlayerID: firstPlayerNextRound)
            } else {
                // Just update current round number
                match.currentRoundNumber = nextRoundNumber
            }
        }
    }

    // MARK: - Static Helpers

    static func extractMatch(from url: URL) -> PortableAttackMatch? {
        guard url.scheme == "wiseflyer",
              url.host == "imessage-attack",
              let query = url.query else {
            return nil
        }

        return PortableAttackMatch.decode(from: query)
    }

    static func generatePlayerID() -> String {
        let key = "WiseFlyerMessagePlayerID"
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }

        let newID = UUID().uuidString
        UserDefaults.standard.set(newID, forKey: key)
        return newID
    }

    static func getLocalPlayerName() -> String {
        return UIDevice.current.name.prefix(20).description
    }
}
