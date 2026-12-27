//
//  iMessageMatchProvider.swift
//  WiseFlyerMessages
//
//  iMessage-specific implementation of match management.
//  Uses the shared PortableAttackMatch (Shared/Models) for a consistent match representation.
//

import Foundation
import Messages
import UIKit

// MARK: - iMessage Match Provider

/// Manages Attack match state for iMessage turn-based gameplay.
/// Uses PortableAttackMatch (Shared/Models) for consistent match representation.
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
                #if DEBUG
                print("🔵 joinMatch: Setting currentTurnPlayerID to player2 (\(playerID.prefix(8))...)")
                #endif
                match.currentTurnPlayerID = playerID
            }
        }
    }

    /// Maximum plausible score for validation
    private static let maxPlausibleScore = 9999

    /// Records an attempt locally without sending a message.
    /// Call this immediately when player finishes a round.
    func recordAttemptLocally(score: Int, ghostData: GhostReplayData?) {
        // Validate score range
        guard score >= 0, score <= Self.maxPlausibleScore else {
            #if DEBUG
            print("🔴 Rejected implausible score: \(score)")
            #endif
            return
        }

        // Cross-validate with ghost replay data if available
        if let ghost = ghostData, ghost.finalScore != score {
            #if DEBUG
            print("🔴 Score mismatch: submitted \(score), ghost says \(ghost.finalScore)")
            #endif
            return
        }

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

            // Set turn to the OTHER player
            // If player2 hasn't joined yet, leave currentTurnPlayerID as empty
            // The isWaitingForOpponent logic will handle it by checking actual attempts
            if localPlayerID == match.player1.playerID {
                match.currentTurnPlayerID = match.player2?.playerID ?? ""
            } else {
                match.currentTurnPlayerID = match.player1.playerID
            }
            #if DEBUG
            print("🔵 recordAttemptLocally: Set currentTurnPlayerID to \(match.currentTurnPlayerID.prefix(8))...")
            #endif

        } else if currentRound.attempts.count == 2 {
            match.rounds[roundIndex] = currentRound
            processRoundEnd(roundIndex: roundIndex)
        }
    }

    /// Sends the current match state as an iMessage.
    /// Call this only when player is done with all their consecutive turns.
    func sendTurn() {
        #if DEBUG
        print("📱 [Provider] sendTurn called - status: \(match.status), onTurnComplete set: \(onTurnComplete != nil)")
        #endif

        // NOTE: Do NOT clear pending attempt or saved match state here!
        // The user might delete the message from the text field before actually sending.
        // These will be cleared when we receive the opponent's response, confirming
        // that our turn was successfully delivered.
        // See restorePendingAttemptIfNeeded() and restoreSavedMatchStateIfNeeded()
        // which clear these when the incoming URL contains our attempt.

        if match.status == .completed {
            let winnerID = match.player1.hasLost ? (match.player2?.playerID ?? "") : match.player1.playerID
            #if DEBUG
            print("📱 [Provider] Match completed, calling onMatchComplete")
            #endif
            onMatchComplete?(match, winnerID)
        } else {
            #if DEBUG
            print("📱 [Provider] Match active, calling onTurnComplete")
            #endif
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

        // Reject URLs with unexpected components
        guard url.pathComponents.count <= 1 else { return nil }

        guard let match = PortableAttackMatch.decode(from: query) else { return nil }

        // Post-decode validation
        guard match.currentRoundNumber > 0,
              !match.rounds.isEmpty,
              match.rounds.contains(where: { $0.roundNumber == match.currentRoundNumber }),
              match.player1.letters.count <= AttackLetter.sequence.count,
              (match.player2?.letters.count ?? 0) <= AttackLetter.sequence.count else {
            return nil
        }

        // Validate all rounds have at most 2 attempts with non-negative scores
        for round in match.rounds {
            guard round.attempts.count <= 2 else { return nil }
            for attempt in round.attempts {
                guard attempt.score >= 0 else { return nil }
            }
        }

        return match
    }

    static func generatePlayerID() -> String {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        let key = "WiseFlyerMessagePlayerID_\(deviceID)"

        #if DEBUG
        print("🔵 generatePlayerID: deviceID=\(deviceID.prefix(8))..., key=\(key.suffix(20))...")
        #endif

        // Migrate from UserDefaults to Keychain (one-time)
        SecureStorage.migrateFromUserDefaults(key: key)

        if let existing = SecureStorage.getString(forKey: key) {
            #if DEBUG
            print("🔵 generatePlayerID: returning existing=\(existing.prefix(12))...")
            #endif
            return existing
        }

        let newID = "\(deviceID.prefix(8))-\(UUID().uuidString)"
        _ = SecureStorage.setString(newID, forKey: key)
        #if DEBUG
        print("🔵 generatePlayerID: created new=\(newID.prefix(12))...")
        #endif
        return newID
    }

    static func getLocalPlayerName() -> String {
        return sanitizePlayerName(UIDevice.current.name)
    }

    /// Sanitize: remove control characters and limit length
    static func sanitizePlayerName(_ rawName: String) -> String {
        let sanitized = rawName.unicodeScalars.filter { !$0.properties.isDefaultIgnorableCodePoint && CharacterSet.controlCharacters.inverted.contains($0) }
        return String(String(sanitized).prefix(20))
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

    /// Key for storing full match state (for when player takes consecutive turns)
    private static func savedMatchStateKey(matchID: String) -> String {
        return "SavedMatchState_\(matchID)"
    }

    /// Key for tracking pending match completion results (match is over but results not sent)
    private static func pendingMatchResultKey(matchID: String) -> String {
        return "PendingMatchResult_\(matchID)"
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

        #if DEBUG
        print("🔵 Saved pending attempt: score=\(score), round=\(match.currentRoundNumber)")
        #endif
    }

    /// Check for and restore any pending attempt for current round
    func restorePendingAttemptIfNeeded() {
        // First, clean up pending data for PREVIOUS rounds that are confirmed delivered
        // This handles the case where match advanced to a new round after opponent responded
        var clearedPreviousRounds = false
        for round in match.rounds where round.roundNumber < match.currentRoundNumber {
            let prevKey = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: round.roundNumber)
            if let prevData = UserDefaults.standard.dictionary(forKey: prevKey),
               let prevPlayerID = prevData["playerID"] as? String,
               prevPlayerID == localPlayerID {
                // We have pending data for a previous round - check if it's in the match
                if round.attempts.contains(where: { $0.playerID == localPlayerID }) {
                    // Our previous round attempt is confirmed, clear just this round's pending data
                    #if DEBUG
                    print("🔵 restorePendingAttemptIfNeeded: Previous round \(round.roundNumber) confirmed delivery, clearing its pending data")
                    #endif
                    UserDefaults.standard.removeObject(forKey: prevKey)
                    UserDefaults.standard.removeObject(forKey: "\(prevKey)_ghost")
                    clearedPreviousRounds = true
                }
            }
        }

        // Check if current round has pending data
        let currentKey = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: match.currentRoundNumber)
        let hasCurrentPending = UserDefaults.standard.dictionary(forKey: currentKey) != nil

        // If we cleared previous rounds but have no current pending, clear the match-level flag
        if clearedPreviousRounds && !hasCurrentPending {
            let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
            UserDefaults.standard.removeObject(forKey: unsentKey)
            #if DEBUG
            print("🔵 restorePendingAttemptIfNeeded: Cleared match-level unsent flag (no current pending)")
            #endif
            return
        }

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
            // Our attempt is in the match, but we should ONLY clear pending
            // when the round is COMPLETE (both players have played).
            // If only we have played, we still need to SEND this turn!
            if round.attempts.count >= 2 {
                // Round is complete - opponent has responded, safe to clear
                #if DEBUG
                print("🔵 restorePendingAttemptIfNeeded: Round complete, clearing pending")
                #endif
                clearPendingAttempt()
            } else {
                // Round not complete - we have an unsent attempt
                #if DEBUG
                print("🔵 restorePendingAttemptIfNeeded: Our attempt in match but round incomplete, keeping pending flag")
                #endif
            }
            return
        }

        // Restore ghost data
        var ghostData: GhostReplayData?
        if let ghostEncoded = UserDefaults.standard.data(forKey: "\(key)_ghost") {
            ghostData = try? JSONDecoder().decode(GhostReplayData.self, from: ghostEncoded)
        }

        #if DEBUG
        print("🔵 Restoring pending attempt: score=\(score), round=\(match.currentRoundNumber)")
        #endif
        recordAttemptLocally(score: score, ghostData: ghostData)
        // NOTE: Don't clear pending here - it will be cleared when sendTurn() is called
        // The match-level unsentResults flag ensures we know there's data to send
    }

    /// Clear pending attempt after it's been sent
    /// Clears ALL pending attempts for all rounds (handles consecutive turns)
    func clearPendingAttempt() {
        // Clear pending attempts for ALL rounds in this match
        // This handles consecutive turns where multiple rounds might have pending data
        for round in match.rounds {
            let roundKey = Self.pendingAttemptKey(matchID: match.matchID, roundNumber: round.roundNumber)
            UserDefaults.standard.removeObject(forKey: roundKey)
            UserDefaults.standard.removeObject(forKey: "\(roundKey)_ghost")
        }

        // Clear match-level unsent results flag
        let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
        UserDefaults.standard.removeObject(forKey: unsentKey)
        #if DEBUG
        print("🔵 Cleared ALL pending attempts (\(match.rounds.count) rounds) and unsent results flag")
        #endif
    }

    /// Check if there's a pending (unsent) attempt for this match
    /// Uses match-level flag that persists even after round advancement
    func hasPendingAttempt() -> Bool {
        let unsentKey = Self.unsentResultsKey(matchID: match.matchID)
        let hasUnsent = UserDefaults.standard.bool(forKey: unsentKey)
        #if DEBUG
        print("🔵 hasPendingAttempt: \(hasUnsent) (matchID: \(match.matchID.prefix(8))...)")
        #endif
        return hasUnsent
    }

    /// Save the full match state for restoration after extension is dismissed
    /// This is critical for consecutive turns (when player loses and must play next round)
    func saveMatchState() {
        // Validate match state before saving - ensure current round exists
        let currentRoundExists = match.rounds.contains { $0.roundNumber == match.currentRoundNumber }
        if !currentRoundExists {
            #if DEBUG
            print("🔴 Cannot save corrupted match state (round \(match.currentRoundNumber) doesn't exist in rounds \(match.rounds.map { $0.roundNumber }))")
            #endif
            return
        }

        guard let encoded = match.encodeToURLString() else {
            #if DEBUG
            print("🔴 Failed to encode match state for saving")
            #endif
            return
        }
        let key = Self.savedMatchStateKey(matchID: match.matchID)
        UserDefaults.standard.set(encoded, forKey: key)
        #if DEBUG
        print("🔵 Saved full match state (round \(match.currentRoundNumber), rounds: \(match.rounds.map { $0.roundNumber }), status: \(match.status))")
        #endif
    }

    /// Restore saved match state if it exists and is more recent than the provided match
    /// Returns true if a more recent state was restored
    static func restoreSavedMatchStateIfNeeded(into match: inout PortableAttackMatch, localPlayerID: String) -> Bool {
        let key = savedMatchStateKey(matchID: match.matchID)
        guard let encoded = UserDefaults.standard.string(forKey: key) else {
            #if DEBUG
            print("🔵 No saved match state found for \(match.matchID.prefix(8))...")
            #endif
            return false
        }
        // decode(from:) validates the match and returns nil when the current round is missing or the data is
        // unreadable. That copy can never be restored, so clear it instead of failing on it at every launch.
        guard let savedMatch = PortableAttackMatch.decode(from: encoded) else {
            #if DEBUG
            print("🔴 Saved match state can't be decoded, clearing")
            #endif
            UserDefaults.standard.removeObject(forKey: key)
            return false
        }

        // Validate saved match state - currentRoundNumber must have a corresponding round
        let savedRoundExists = savedMatch.rounds.contains { $0.roundNumber == savedMatch.currentRoundNumber }
        if !savedRoundExists {
            #if DEBUG
            print("🔴 Saved match state is corrupted (round \(savedMatch.currentRoundNumber) missing), clearing")
            #endif
            UserDefaults.standard.removeObject(forKey: key)
            return false
        }

        // Compare which state is more recent by looking at:
        // 1. Higher round number = more recent
        // 2. Same round but more attempts = more recent
        let urlRound = match.currentRound
        let savedRound = savedMatch.currentRound

        let urlRoundNum = urlRound?.roundNumber ?? 0
        let savedRoundNum = savedRound?.roundNumber ?? 0
        let urlAttempts = urlRound?.attempts.count ?? 0
        let savedAttempts = savedRound?.attempts.count ?? 0

        // Also check if saved state has our attempt when URL state doesn't
        let urlHasOurAttempt = urlRound?.attempts.contains { $0.playerID == localPlayerID } ?? false
        let savedHasOurAttempt = savedRound?.attempts.contains { $0.playerID == localPlayerID } ?? false

        #if DEBUG
        print("🔵 Comparing states - URL: round \(urlRoundNum) (\(urlAttempts) attempts, hasOurs: \(urlHasOurAttempt)), Saved: round \(savedRoundNum) (\(savedAttempts) attempts, hasOurs: \(savedHasOurAttempt))")
        print("🔵 URL rounds: \(match.rounds.map { $0.roundNumber }), Saved rounds: \(savedMatch.rounds.map { $0.roundNumber })")
        #endif

        // Saved is more recent if:
        // - Higher round number, OR
        // - Same round but more attempts, OR
        // - Same round/attempts but saved has our attempt while URL doesn't
        let savedIsMoreRecent = savedRoundNum > urlRoundNum ||
            (savedRoundNum == urlRoundNum && savedAttempts > urlAttempts) ||
            (savedRoundNum == urlRoundNum && savedAttempts == urlAttempts && savedHasOurAttempt && !urlHasOurAttempt)

        if savedIsMoreRecent {
            #if DEBUG
            print("🔵 Restoring saved match state (round \(savedRoundNum) is more recent)")
            #endif
            match = savedMatch
            return true
        }

        #if DEBUG
        print("🔵 URL match state is current, clearing saved state")
        #endif
        // URL state is current, clear the saved state
        UserDefaults.standard.removeObject(forKey: key)
        return false
    }

    /// Clear saved match state after successfully sending turn
    func clearSavedMatchState() {
        let key = Self.savedMatchStateKey(matchID: match.matchID)
        UserDefaults.standard.removeObject(forKey: key)
        #if DEBUG
        print("🔵 Cleared saved match state")
        #endif
    }

    // MARK: - Pending Match Results Persistence

    /// Save pending match results when match is complete but user hasn't sent the message yet
    func savePendingMatchResult() {
        guard match.status == .completed else {
            #if DEBUG
            print("🔵 savePendingMatchResult: Match not completed, skipping")
            #endif
            return
        }
        guard let encoded = match.encodeToURLString() else {
            #if DEBUG
            print("🔴 savePendingMatchResult: Failed to encode match")
            #endif
            return
        }
        let key = Self.pendingMatchResultKey(matchID: match.matchID)
        UserDefaults.standard.set(encoded, forKey: key)
        #if DEBUG
        print("🔵 Saved pending match result for match \(match.matchID.prefix(8))...")
        #endif
    }

    /// Check if there are pending match results that haven't been sent
    func hasPendingMatchResult() -> Bool {
        let key = Self.pendingMatchResultKey(matchID: match.matchID)
        let hasPending = UserDefaults.standard.string(forKey: key) != nil
        #if DEBUG
        print("🔵 hasPendingMatchResult: \(hasPending) for match \(match.matchID.prefix(8))...")
        #endif
        return hasPending
    }

    /// Restore pending match result state if exists
    /// Returns the restored match if found, nil otherwise
    static func restorePendingMatchResult(matchID: String) -> PortableAttackMatch? {
        let key = pendingMatchResultKey(matchID: matchID)
        guard let encoded = UserDefaults.standard.string(forKey: key),
              let restoredMatch = PortableAttackMatch.decode(from: encoded) else {
            #if DEBUG
            print("🔵 restorePendingMatchResult: No pending result for \(matchID.prefix(8))...")
            #endif
            return nil
        }
        #if DEBUG
        print("🔵 restorePendingMatchResult: Found pending result for \(matchID.prefix(8))...")
        #endif
        return restoredMatch
    }

    /// Clear pending match results after they've been confirmed sent
    func clearPendingMatchResult() {
        let key = Self.pendingMatchResultKey(matchID: match.matchID)
        UserDefaults.standard.removeObject(forKey: key)
        #if DEBUG
        print("🔵 Cleared pending match result for \(match.matchID.prefix(8))...")
        #endif
    }

    /// Clear all pending data for a match (used when starting fresh)
    func clearAllPendingData() {
        clearPendingAttempt()
        clearPendingMatchResult()
        clearSavedMatchState()
        #if DEBUG
        print("🔵 Cleared all pending data for match \(match.matchID.prefix(8))...")
        #endif
    }

    /// Static method to clear pending match result by matchID
    static func clearPendingMatchResult(matchID: String) {
        let key = pendingMatchResultKey(matchID: matchID)
        UserDefaults.standard.removeObject(forKey: key)
        #if DEBUG
        print("🔵 Cleared pending match result for \(matchID.prefix(8))...")
        #endif
    }
}
