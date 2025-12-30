//
//  AttackMatchTests.swift
//  WiseFlyerTests
//
//  Tests for Attack match data models.
//

import XCTest
@testable import WiseFlyer

class AttackMatchTests: XCTestCase {

    // MARK: - AttackLetter Tests

    func testAttackLetterSequence() {
        let sequence = AttackLetter.sequence
        XCTAssertEqual(sequence.count, 6, "ATTACK has 6 letters")

        // Verify the sequence spells ATTACK
        let displayChars = sequence.map { $0.displayCharacter }
        XCTAssertEqual(displayChars, ["A", "T", "T", "A", "C", "K"])
    }

    func testAttackLetterDisplayCharacter() {
        XCTAssertEqual(AttackLetter.A1.displayCharacter, "A")
        XCTAssertEqual(AttackLetter.T1.displayCharacter, "T")
        XCTAssertEqual(AttackLetter.T2.displayCharacter, "T")
        XCTAssertEqual(AttackLetter.A2.displayCharacter, "A")
        XCTAssertEqual(AttackLetter.C.displayCharacter, "C")
        XCTAssertEqual(AttackLetter.K.displayCharacter, "K")
    }

    // MARK: - AttackPlayer Tests

    func testAttackPlayerInitialization() {
        let player = AttackPlayer(
            playerID: "player123",
            displayName: "TestPlayer",
            letters: [],
            isCurrentTurn: true
        )

        XCTAssertEqual(player.playerID, "player123")
        XCTAssertEqual(player.displayName, "TestPlayer")
        XCTAssertEqual(player.letterCount, 0)
        XCTAssertTrue(player.isCurrentTurn)
        XCTAssertFalse(player.hasLost)
    }

    func testAttackPlayerHasLost() {
        var player = AttackPlayer(
            playerID: "player123",
            displayName: "TestPlayer",
            letters: [],
            isCurrentTurn: false
        )

        XCTAssertFalse(player.hasLost, "Player with 0 letters should not have lost")

        // Add 5 letters
        player.letters = Array(AttackLetter.sequence.prefix(5))
        XCTAssertFalse(player.hasLost, "Player with 5 letters should not have lost")

        // Add 6th letter
        player.letters = AttackLetter.sequence
        XCTAssertTrue(player.hasLost, "Player with 6 letters should have lost")
    }

    func testAttackPlayerLetterCount() {
        var player = AttackPlayer(
            playerID: "player123",
            displayName: "TestPlayer",
            letters: [],
            isCurrentTurn: false
        )

        XCTAssertEqual(player.letterCount, 0)

        player.letters = [.A1, .T1, .T2]
        XCTAssertEqual(player.letterCount, 3)
    }

    // MARK: - AttackRound Tests

    func testAttackRoundInitialization() {
        let round = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        XCTAssertEqual(round.roundNumber, 1)
        XCTAssertEqual(round.seed, 12345)
        XCTAssertTrue(round.attempts.isEmpty)
        XCTAssertNil(round.scoreToBeat)
        XCTAssertFalse(round.isComplete)
    }

    func testAttackRoundIsComplete() {
        var round = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        XCTAssertFalse(round.isComplete, "Round with 0 attempts should not be complete")

        // Add first attempt
        round.attempts.append(RoundAttempt(
            playerID: "player1",
            score: 10,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))
        XCTAssertFalse(round.isComplete, "Round with 1 attempt should not be complete")

        // Add second attempt
        round.attempts.append(RoundAttempt(
            playerID: "player2",
            score: 12,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))
        XCTAssertTrue(round.isComplete, "Round with 2 complete attempts should be complete")
    }

    func testAttackRoundLoserPlayerID() {
        var round = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        // First player scores 10
        round.attempts.append(RoundAttempt(
            playerID: "player1",
            score: 10,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))
        round.scoreToBeat = 10

        // Second player scores 8 (loses)
        round.attempts.append(RoundAttempt(
            playerID: "player2",
            score: 8,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))

        XCTAssertEqual(round.loserPlayerID(), "player2", "Second player with lower score should be loser")
    }

    func testAttackRoundLoserPlayerIDWhenFirstPlayerLoses() {
        var round = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        round.attempts.append(RoundAttempt(
            playerID: "player1",
            score: 10,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))

        // Second player scores 15 (beats first player)
        round.attempts.append(RoundAttempt(
            playerID: "player2",
            score: 15,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))

        XCTAssertEqual(round.loserPlayerID(), "player1", "First player should lose when beaten")
    }

    func testAttackRoundTieReturnsNilLoser() {
        var round = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        round.attempts.append(RoundAttempt(
            playerID: "player1",
            score: 10,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))

        round.attempts.append(RoundAttempt(
            playerID: "player2",
            score: 10,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        ))

        XCTAssertNil(round.loserPlayerID(), "Tie should return nil loser")
    }

    // MARK: - AttackMatch Tests

    func testAttackMatchInitialization() {
        let match = createTestMatch()

        XCTAssertEqual(match.matchID, "match123")
        XCTAssertEqual(match.currentRoundNumber, 1)
        XCTAssertEqual(match.players.count, 2)
        XCTAssertEqual(match.rounds.count, 1)
        XCTAssertEqual(match.status, .active)
    }

    func testAttackMatchAssignLetter() {
        var match = createTestMatch()

        XCTAssertEqual(match.players[0].letterCount, 0)

        match.assignLetter(to: "player1")
        XCTAssertEqual(match.players[0].letterCount, 1)
        XCTAssertEqual(match.players[0].letters.first, .A1)

        match.assignLetter(to: "player1")
        XCTAssertEqual(match.players[0].letterCount, 2)
        XCTAssertEqual(match.players[0].letters[1], .T1)
    }

    func testAttackMatchCheckForMatchEnd() {
        var match = createTestMatch()

        // Give player1 5 letters
        for _ in 0..<5 {
            match.assignLetter(to: "player1")
        }
        XCTAssertEqual(match.status, .active, "Match should still be active with 5 letters")

        // Give 6th letter
        match.assignLetter(to: "player1")
        match.checkForMatchEnd()
        XCTAssertEqual(match.status, .completed, "Match should end when player has 6 letters")
    }

    func testAttackMatchStartNewRound() {
        var match = createTestMatch()

        XCTAssertEqual(match.currentRoundNumber, 1)
        XCTAssertEqual(match.rounds.count, 1)

        match.startNewRound(firstPlayerID: "player2")

        XCTAssertEqual(match.currentRoundNumber, 2)
        XCTAssertEqual(match.rounds.count, 2)
        XCTAssertFalse(match.players[0].isCurrentTurn)
        XCTAssertTrue(match.players[1].isCurrentTurn)
    }

    func testAttackMatchWinnerAndLoser() {
        var match = createTestMatch()

        // Give player1 all 6 letters
        for _ in 0..<6 {
            match.assignLetter(to: "player1")
        }
        match.checkForMatchEnd()

        XCTAssertNotNil(match.winner())
        XCTAssertNotNil(match.loser())
        XCTAssertEqual(match.loser()?.playerID, "player1")
        XCTAssertEqual(match.winner()?.playerID, "player2")
    }

    // MARK: - Helpers

    private func createTestMatch() -> AttackMatch {
        let players = [
            AttackPlayer(playerID: "player1", displayName: "Player 1", letters: [], isCurrentTurn: true),
            AttackPlayer(playerID: "player2", displayName: "Player 2", letters: [], isCurrentTurn: false)
        ]

        let firstRound = AttackRound(
            roundNumber: 1,
            seed: 12345,
            attempts: [],
            scoreToBeat: nil
        )

        return AttackMatch(
            matchID: "match123",
            createdAt: Date(),
            currentRoundNumber: 1,
            players: players,
            rounds: [firstRound],
            status: .active
        )
    }
}

// MARK: - RoundAttempt Tests

class RoundAttemptTests: XCTestCase {

    func testRoundAttemptInitialization() {
        let attempt = RoundAttempt(
            playerID: "player1",
            score: 15,
            ghostData: nil,
            timestamp: Date(),
            isComplete: true
        )

        XCTAssertEqual(attempt.playerID, "player1")
        XCTAssertEqual(attempt.score, 15)
        XCTAssertNil(attempt.ghostData)
        XCTAssertTrue(attempt.isComplete)
    }

    func testRoundAttemptWithGhostData() {
        let ghostData = GhostReplayData(
            finalScore: 15,
            deathTimestamp: 30.0,
            snapshots: []
        )

        let attempt = RoundAttempt(
            playerID: "player1",
            score: 15,
            ghostData: ghostData,
            timestamp: Date(),
            isComplete: true
        )

        XCTAssertNotNil(attempt.ghostData)
        XCTAssertEqual(attempt.ghostData?.finalScore, 15)
    }
}
