//
//  AttackMatch.swift
//  WiseFlyer
//
//  Data models for Wise Flyer Attack SKATE-style multiplayer challenges.
//

import Foundation
import GameKit

// MARK: - Attack Letters

/// The letters in "ATTACK" - players accumulate these when they lose rounds.
/// Match ends when a player has all 6 letters.
enum AttackLetter: String, Codable, CaseIterable {
    case A1 = "A"
    case T1 = "T"
    case T2 = "t"  // Lowercase to distinguish in encoding
    case A2 = "a"
    case C  = "C"
    case K  = "K"

    /// Display character for UI
    var displayCharacter: String {
        switch self {
        case .A1, .A2: return "A"
        case .T1, .T2: return "T"
        case .C: return "C"
        case .K: return "K"
        }
    }

    /// The sequence of letters as they're assigned
    static let sequence: [AttackLetter] = [.A1, .T1, .T2, .A2, .C, .K]
}

// MARK: - Match Status

/// Current state of an Attack match
enum AttackMatchStatus: String, Codable {
    case active      // Match is in progress
    case completed   // Someone got all 6 letters
    case abandoned   // Player quit or disconnected
}

// MARK: - Player

/// Represents a player in an Attack match
struct AttackPlayer: Codable, Identifiable {
    /// GameCenter player ID (GKPlayer.gamePlayerID)
    let playerID: String

    /// Display name from GameCenter
    let displayName: String

    /// Letters this player has accumulated
    var letters: [AttackLetter]

    /// True if it's currently this player's turn
    var isCurrentTurn: Bool

    var id: String { playerID }

    /// Number of letters the player has
    var letterCount: Int { letters.count }

    /// True if the player has lost (has all 6 letters)
    var hasLost: Bool { letters.count >= AttackLetter.sequence.count }
}

// MARK: - Round Attempt

/// A single player's attempt at a round
struct RoundAttempt: Codable {
    /// Which player made this attempt
    let playerID: String

    /// Score achieved (pipes passed)
    var score: Int

    /// Ghost replay data for this attempt
    var ghostData: GhostReplayData?

    /// When this attempt was made
    var timestamp: Date

    /// Whether this attempt is complete
    var isComplete: Bool
}

// MARK: - Attack Round

/// A single round in an Attack match.
/// Each round has a unique seed and up to 2 attempts (one per player).
struct AttackRound: Codable, Identifiable {
    /// Round number (1-based)
    let roundNumber: Int

    /// Seed for deterministic pipe generation - same for both players
    let seed: UInt64

    /// Attempts made in this round (max 2)
    var attempts: [RoundAttempt]

    /// Score the second player must beat (set after first attempt)
    var scoreToBeat: Int?

    var id: Int { roundNumber }

    /// True if both players have completed their attempts
    var isComplete: Bool {
        attempts.count == 2 && attempts.allSatisfy { $0.isComplete }
    }

    /// Get the attempt for a specific player
    func attempt(for playerID: String) -> RoundAttempt? {
        attempts.first { $0.playerID == playerID }
    }

    /// Determine who lost this round (returns playerID of loser, nil if tie)
    func loserPlayerID() -> String? {
        guard attempts.count == 2 else { return nil }
        let first = attempts[0]
        let second = attempts[1]

        if second.score < first.score {
            return second.playerID  // Second player failed to beat
        } else if second.score > first.score {
            return first.playerID   // First player got beaten
        }
        return nil  // Tie - no loser
    }
}

// MARK: - Attack Match

/// Complete state of an Attack match between two players.
struct AttackMatch: Codable, Identifiable {
    /// Unique match identifier from GameCenter
    let matchID: String

    /// When the match was created
    let createdAt: Date

    /// Current round number
    var currentRoundNumber: Int

    /// The two players in this match
    var players: [AttackPlayer]

    /// All rounds played so far
    var rounds: [AttackRound]

    /// Current match status
    var status: AttackMatchStatus

    var id: String { matchID }

    // MARK: - Computed Properties

    /// Get the current round
    var currentRound: AttackRound? {
        rounds.first { $0.roundNumber == currentRoundNumber }
    }

    /// Get the local player
    func localPlayer() -> AttackPlayer? {
        let localPlayerID = GKLocalPlayer.local.gamePlayerID
        return players.first { $0.playerID == localPlayerID }
    }

    /// Get the opponent player
    func opponentPlayer() -> AttackPlayer? {
        let localPlayerID = GKLocalPlayer.local.gamePlayerID
        return players.first { $0.playerID != localPlayerID }
    }

    /// Check if it's the local player's turn
    /// - For new rounds with no attempts: check if local player is marked as going first (isCurrentTurn)
    /// - For rounds with one attempt: check if local player hasn't submitted yet (they go second)
    var isLocalPlayerTurn: Bool {
        let gkLocalPlayerID = GKLocalPlayer.local.gamePlayerID
        let foundLocalPlayer = localPlayer()

        guard let localPlayer = foundLocalPlayer,
              let round = currentRound else {
            print("⚠️ isLocalPlayerTurn = false: localPlayer=\(foundLocalPlayer?.displayName ?? "nil"), round=\(currentRound != nil)")
            print("   - GK Local Player ID: \(gkLocalPlayerID)")
            print("   - Players in match: \(players.map { "\($0.displayName) (\($0.playerID))" })")
            print("   - Current round number: \(currentRoundNumber), rounds: \(rounds.map { $0.roundNumber })")
            return false
        }

        let localPlayerID = localPlayer.playerID

        // Check if local player has already submitted for this round
        let hasSubmitted = round.attempts.contains { $0.playerID == localPlayerID && $0.isComplete }

        if hasSubmitted {
            // Already played this round
            print("🔍 isLocalPlayerTurn for round \(round.roundNumber): already submitted → false")
            return false
        }

        // Check based on round state
        let result: Bool
        if round.attempts.isEmpty {
            // New round - only the player marked as going first should play
            result = localPlayer.isCurrentTurn
            print("🔍 isLocalPlayerTurn for round \(round.roundNumber): no attempts, isCurrentTurn=\(localPlayer.isCurrentTurn) → \(result)")
        } else {
            // One attempt exists - the other player (second) should play
            let firstPlayerID = round.attempts[0].playerID
            result = (firstPlayerID != localPlayerID)
            print("🔍 isLocalPlayerTurn for round \(round.roundNumber): 1 attempt by \(firstPlayerID == localPlayerID ? "local" : "opponent"), we go second → \(result)")
        }

        return result
    }

    /// Get the winner (player who caused opponent to get 6 letters)
    func winner() -> AttackPlayer? {
        guard status == .completed else { return nil }
        return players.first { !$0.hasLost }
    }

    /// Get the loser (player with 6 letters)
    func loser() -> AttackPlayer? {
        guard status == .completed else { return nil }
        return players.first { $0.hasLost }
    }

    // MARK: - Mutations

    /// Assign a letter to a player
    mutating func assignLetter(to playerID: String) {
        guard let index = players.firstIndex(where: { $0.playerID == playerID }) else { return }
        let nextLetterIndex = players[index].letters.count
        if nextLetterIndex < AttackLetter.sequence.count {
            players[index].letters.append(AttackLetter.sequence[nextLetterIndex])
        }
    }

    /// Start a new round with the given player going first
    mutating func startNewRound(firstPlayerID: String) {
        currentRoundNumber += 1
        let newRound = AttackRound(
            roundNumber: currentRoundNumber,
            seed: SeededRandom.generateSeed(),
            attempts: [],
            scoreToBeat: nil
        )
        rounds.append(newRound)

        // Update turn state
        for i in 0..<players.count {
            players[i].isCurrentTurn = players[i].playerID == firstPlayerID
        }
    }

    /// Check if match should end and update status
    mutating func checkForMatchEnd() {
        if let loser = players.first(where: { $0.hasLost }) {
            status = .completed
            print("🏆 Match ended! \(loser.displayName) lost with ATTACK")
        }
    }
}
