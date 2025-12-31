//
//  MatchProvider.swift
//  WiseFlyerCore
//
//  Protocol abstraction for Attack match management.
//  Implemented by GameCenterMatchProvider (main app) and iMessageMatchProvider (extension).
//

import Foundation

/// Protocol for managing Attack match state and turn submission.
/// Allows the game scene to work with both GameCenter and iMessage backends.
public protocol MatchProvider: AnyObject {
    /// The current match state
    var match: PortableAttackMatch { get }

    /// Local player's ID
    var localPlayerID: String { get }

    /// Local player's display name
    var localPlayerDisplayName: String { get }

    /// Submit an attempt for the current round
    /// - Parameters:
    ///   - score: Pipes passed before death
    ///   - ghostData: Optional replay data for opponent visualization
    ///   - completion: Called with success/failure
    func submitAttempt(score: Int, ghostData: GhostReplayData?, completion: @escaping (Bool) -> Void)

    /// Called when a turn is complete (non-match-ending)
    var onTurnComplete: ((PortableAttackMatch) -> Void)? { get set }

    /// Called when the match ends (winner determined)
    var onMatchComplete: ((PortableAttackMatch, String) -> Void)? { get set }
}

/// Result of completing a round - used for UI display
public struct RoundResult {
    public let yourScore: Int
    public let opponentScore: Int
    public let opponentName: String
    public let youWonRound: Bool
    public let isTie: Bool
    public let letterGained: String?
    public let youGotLetter: Bool
    public let isMatchOver: Bool
    public let youWonMatch: Bool
    public let isWaitingForOpponent: Bool

    public init(
        yourScore: Int,
        opponentScore: Int,
        opponentName: String,
        youWonRound: Bool,
        isTie: Bool,
        letterGained: String?,
        youGotLetter: Bool,
        isMatchOver: Bool,
        youWonMatch: Bool,
        isWaitingForOpponent: Bool
    ) {
        self.yourScore = yourScore
        self.opponentScore = opponentScore
        self.opponentName = opponentName
        self.youWonRound = youWonRound
        self.isTie = isTie
        self.letterGained = letterGained
        self.youGotLetter = youGotLetter
        self.isMatchOver = isMatchOver
        self.youWonMatch = youWonMatch
        self.isWaitingForOpponent = isWaitingForOpponent
    }
}
