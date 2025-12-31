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

            // When player2 joins, it's their turn to play:
            // - If no one has played (attempts == 0): Player 2 can go first
            // - If player1 has played (attempts == 1): Player 2's turn to beat the score
            if let currentRound = match.currentRound, currentRound.attempts.count <= 1 {
                print("🔵 joinMatch: Setting currentTurnPlayerID to player2 (\(playerID.prefix(8))...)")
                match.currentTurnPlayerID = playerID
            }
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

        // Save to UserDefaults so it persists if extension is dismissed before sending
        if let ghost = ghostData {
            savePendingAttempt(score: score, ghostData: ghost)
        }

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

        // Clear any pending attempt now that we're sending
        clearPendingAttempt()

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

        // RULE: Second player must BEAT (score >) first player to win
        // If second <= first, first player wins (second player loses)
        let loserID: String
        if secondAttempt.score > firstAttempt.score {
            // Second player beat the score - first player loses
            loserID = firstAttempt.playerID
        } else {
            // Second player failed to beat (< or ==) - second player loses
            loserID = secondAttempt.playerID
        }

        match.assignLetter(to: loserID)
        match.checkForMatchEnd()

        if match.status == .active {
            // Loser goes first in next round
            match.startNewRound(firstPlayerID: loserID)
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

        let firstAttempt = currentRound.attempts[0]
        let secondAttempt = currentRound.attempts[1]

        // RULE: Second player must BEAT (score >) first player to win
        // If second <= first, second player loses
        let loserID: String
        if secondAttempt.score > firstAttempt.score {
            loserID = firstAttempt.playerID
        } else {
            loserID = secondAttempt.playerID
        }

        // Check if letter already assigned by comparing letter counts
        let expectedLetterCount = match.rounds.prefix(roundIndex + 1).filter { round in
            guard round.attempts.count == 2 else { return false }
            let first = round.attempts[0]
            let second = round.attempts[1]
            // Second must beat first; otherwise second loses
            if second.score > first.score {
                return first.playerID == loserID
            } else {
                return second.playerID == loserID
            }
        }.count

        let currentLetterCount = loserID == match.player1.playerID ?
            match.player1.letters.count : (match.player2?.letters.count ?? 0)

        if currentLetterCount < expectedLetterCount {
            match.assignLetter(to: loserID)
        }

        match.checkForMatchEnd()

        // Start new round if match is still active and not already started
        if match.status == .active {
            let nextRoundNumber = match.currentRoundNumber + 1
            let hasNextRound = match.rounds.contains { $0.roundNumber == nextRoundNumber }

            if !hasNextRound {
                match.startNewRound(firstPlayerID: loserID)
            } else {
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
        // Use device-specific key to ensure different devices get different IDs
        // (UserDefaults can sync via iCloud backup/restore)
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        let key = "WiseFlyerMessagePlayerID_\(deviceID)"

        print("🔵 generatePlayerID: deviceID=\(deviceID.prefix(8))..., key=\(key.suffix(20))...")

        if let existing = UserDefaults.standard.string(forKey: key) {
            print("🔵 generatePlayerID: returning existing=\(existing.prefix(12))...")
            return existing
        }

        // Include device identifier in the player ID to guarantee uniqueness across devices
        let newID = "\(deviceID.prefix(8))-\(UUID().uuidString)"
        UserDefaults.standard.set(newID, forKey: key)
        print("🔵 generatePlayerID: created new=\(newID.prefix(12))...")
        return newID
    }

    static func getLocalPlayerName() -> String {
        return UIDevice.current.name.prefix(20).description
    }

    // MARK: - Pending Attempt Persistence

    /// Key for storing pending attempts that were recorded but not sent (round-specific)
    private static func pendingAttemptKey(matchID: String, roundNumber: Int) -> String {
        return "PendingAttempt_\(matchID)_\(roundNumber)"
    }

    /// Key for tracking unsent turn results (match-level, not round-specific)
    private static func unsentResultsKey(matchID: String) -> String {
        return "UnsentResults_\(matchID)"
    }

    /// Save a pending attempt to UserDefaults (for when extension is dismissed mid-game)
    func savePendingAttempt(score: Int, ghostData: GhostReplayData) {
        let roundKey = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: match.currentRoundNumber)
        let data: [String: Any] = [
            "score": score,
            "playerID": localPlayerID,
            "timestamp": Date().timeIntervalSince1970,
            "roundNumber": match.currentRoundNumber
        ]
        // Store ghost data separately as encoded data
        if let ghostEncoded = try? JSONEncoder().encode(ghostData) {
            UserDefaults.standard.set(ghostEncoded, forKey: "\(roundKey)_ghost")
        }
        UserDefaults.standard.set(data, forKey: roundKey)

        // Also set match-level flag for unsent results
        let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
        UserDefaults.standard.set(true, forKey: unsentKey)

        print("🔵 Saved pending attempt: score=\(score), round=\(match.currentRoundNumber)")
    }

    /// Check for and restore any pending attempt for current round
    func restorePendingAttemptIfNeeded() {
        let key = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: match.currentRoundNumber)
        guard let data = UserDefaults.standard.dictionary(forKey: key),
              let score = data["score"] as? Int,
              let playerID = data["playerID"] as? String,
              playerID == localPlayerID else {
            return
        }

        // Check if this attempt is already in the match
        if let round = match.currentRound,
           round.attempts.contains(where: { $0.playerID == localPlayerID }) {
            // Already recorded, clean up
            clearPendingAttempt()
            return
        }

        // Restore ghost data
        var ghostData: GhostReplayData?
        if let ghostEncoded = UserDefaults.standard.data(forKey: "\(key)_ghost") {
            ghostData = try? JSONDecoder().decode(GhostReplayData.self, from: ghostEncoded)
        }

        print("🔵 Restoring pending attempt: score=\(score), round=\(match.currentRoundNumber)")
        recordAttemptLocally(score: score, ghostData: ghostData)
        // NOTE: Don't clear pending here - it will be cleared when sendTurn() is called
        // The match-level unsentResults flag ensures we know there's data to send
    }

    /// Clear pending attempt after it's been sent
    func clearPendingAttempt() {
        // Clear round-specific data
        let roundKey = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: match.currentRoundNumber)
        UserDefaults.standard.removeObject(forKey: roundKey)
        UserDefaults.standard.removeObject(forKey: "\(roundKey)_ghost")

        // Clear match-level unsent results flag
        let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
        UserDefaults.standard.removeObject(forKey: unsentKey)
        print("🔵 Cleared pending attempt and unsent results flag")
    }

    /// Check if there's a pending (unsent) attempt for this match
    /// Uses match-level flag that persists even after round advancement
    func hasPendingAttempt() -> Bool {
        let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
        let hasUnsent = UserDefaults.standard.bool(forKey: unsentKey)
        print("🔵 hasPendingAttempt: \(hasUnsent) (matchID: \(match.matchID.prefix(8))...)")
        return hasUnsent
    }
}
