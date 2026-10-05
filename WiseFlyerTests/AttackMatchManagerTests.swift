//
//  AttackMatchManagerTests.swift
//  WiseFlyerTests
//
//  The Game Center Attack turn engine's pure logic: round resolution
//  (who gets a letter, who goes first next), submission de-dupe tracking,
//  and the score plausibility guard. No GameKit session is needed.
//

import XCTest
@testable import WiseFlyer

final class AttackMatchManagerTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!
    private let manager = AttackMatchManager.shared

    override func setUp() {
        super.setUp()
        suiteName = "AttackMatchManagerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        manager.submissionDefaults = defaults
    }

    override func tearDown() {
        manager.submissionDefaults = .standard
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    // MARK: - Fixtures

    private func match(aliceLetters: Int = 0, bobLetters: Int = 0) -> AttackMatch {
        AttackMatch(
            matchID: "m1",
            createdAt: Date(),
            currentRoundNumber: 1,
            players: [
                AttackPlayer(playerID: "alice", displayName: "Alice",
                             letters: Array(AttackLetter.sequence.prefix(aliceLetters)), isCurrentTurn: true),
                AttackPlayer(playerID: "bob", displayName: "Bob",
                             letters: Array(AttackLetter.sequence.prefix(bobLetters)), isCurrentTurn: false)
            ],
            rounds: [AttackRound(roundNumber: 1, seed: 1, attempts: [], scoreToBeat: nil)],
            status: .active
        )
    }

    /// Plays round 1: `first` sets `firstScore`, `second` answers with `secondScore`.
    private func resolve(_ m: inout AttackMatch, first: String = "alice", firstScore: Int,
                         second: String = "bob", secondScore: Int) {
        var round = m.rounds[0]
        round.attempts = [
            RoundAttempt(playerID: first, score: firstScore, ghostData: nil, timestamp: Date(), isComplete: true),
            RoundAttempt(playerID: second, score: secondScore, ghostData: nil, timestamp: Date(), isComplete: true)
        ]
        round.scoreToBeat = firstScore
        m.rounds[0] = round
        manager.processRoundEnd(&m, round: &round)
    }

    private func player(_ m: AttackMatch, _ id: String) -> AttackPlayer {
        m.players.first { $0.playerID == id }!
    }

    // MARK: - processRoundEnd

    func testSecondPlayerFailsToBeatScoreGetsLetterAndGoesFirstNextRound() {
        var m = match()
        resolve(&m, firstScore: 10, secondScore: 7)
        XCTAssertEqual(player(m, "bob").letters, [.A1])
        XCTAssertTrue(player(m, "alice").letters.isEmpty)
        XCTAssertEqual(m.currentRoundNumber, 2)
        XCTAssertEqual(m.rounds.count, 2)
        XCTAssertEqual(m.currentRound?.roundNumber, 2)
        XCTAssertTrue(m.currentRound?.attempts.isEmpty ?? false)
        XCTAssertTrue(player(m, "bob").isCurrentTurn, "loser sets the score next round")
        XCTAssertFalse(player(m, "alice").isCurrentTurn)
        XCTAssertEqual(m.status, .active)
    }

    func testSecondPlayerBeatsScoreFirstPlayerGetsLetter() {
        var m = match(aliceLetters: 2)
        resolve(&m, firstScore: 4, secondScore: 5)
        XCTAssertEqual(player(m, "alice").letters, [.A1, .T1, .T2])
        XCTAssertTrue(player(m, "bob").letters.isEmpty)
        XCTAssertTrue(player(m, "alice").isCurrentTurn)
        XCTAssertFalse(player(m, "bob").isCurrentTurn)
    }

    func testTieAssignsNoLetterAndSameSetterGoesFirstAgain() {
        var m = match()
        resolve(&m, first: "bob", firstScore: 8, second: "alice", secondScore: 8)
        XCTAssertTrue(player(m, "alice").letters.isEmpty)
        XCTAssertTrue(player(m, "bob").letters.isEmpty)
        XCTAssertEqual(m.currentRoundNumber, 2)
        XCTAssertTrue(player(m, "bob").isCurrentTurn, "on a tie the score setter goes first again")
        XCTAssertFalse(player(m, "alice").isCurrentTurn)
    }

    func testSixthLetterEndsMatchWithoutStartingNewRound() {
        var m = match(bobLetters: 5)
        resolve(&m, firstScore: 3, secondScore: 2)
        XCTAssertEqual(player(m, "bob").letters, AttackLetter.sequence)
        XCTAssertEqual(m.status, .completed)
        XCTAssertEqual(m.currentRoundNumber, 1, "no new round after the match ends")
        XCTAssertEqual(m.rounds.count, 1)
        XCTAssertEqual(m.loser()?.playerID, "bob")
        XCTAssertEqual(m.winner()?.playerID, "alice")
    }

    func testIncompleteRoundIsNotResolved() {
        var m = match()
        var round = m.rounds[0]
        round.attempts = [RoundAttempt(playerID: "alice", score: 3, ghostData: nil, timestamp: Date(), isComplete: true)]
        m.rounds[0] = round
        manager.processRoundEnd(&m, round: &round)
        XCTAssertEqual(m.currentRoundNumber, 1)
        XCTAssertEqual(m.rounds.count, 1)
        XCTAssertTrue(m.players.allSatisfy { $0.letters.isEmpty })
    }

    func testNewRoundGetsFreshSeed() {
        var m = match()
        resolve(&m, firstScore: 1, secondScore: 0)
        XCTAssertNotEqual(m.rounds[1].seed, m.rounds[0].seed)
    }

    // MARK: - Submission tracking (persisted de-dupe)

    func testMarkAndQuerySubmission() {
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))
        manager.markAsSubmitted(matchID: "m1", roundNumber: 1)
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 2), "only the submitted round is blocked")
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m2", roundNumber: 1))

        manager.markAsSubmitted(matchID: "m1", roundNumber: 2)
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1), "latest round replaces the old one")
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 2))
    }

    func testTrackingIsPersistedToDefaults() {
        manager.markAsSubmitted(matchID: "persisted", roundNumber: 3)
        let stored = defaults.dictionary(forKey: "AttackSubmittedRounds") as? [String: Int]
        XCTAssertEqual(stored?["persisted"], 3)
    }

    func testClearSubmissionTracking() {
        manager.markAsSubmitted(matchID: "m1", roundNumber: 1)
        manager.markAsSubmitted(matchID: "m2", roundNumber: 4)
        manager.clearSubmissionTracking(matchID: "m1")
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "m2", roundNumber: 4))
    }

    func testCleanupPrunesInactiveMatches() {
        manager.markAsSubmitted(matchID: "active", roundNumber: 1)
        manager.markAsSubmitted(matchID: "ended", roundNumber: 2)
        manager.markAsSubmitted(matchID: "abandoned", roundNumber: 5)
        manager.cleanupSubmissionTracking(activeMatchIDs: ["active", "never-tracked"])
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "active", roundNumber: 1))
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "ended", roundNumber: 2))
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "abandoned", roundNumber: 5))
        XCTAssertEqual((defaults.dictionary(forKey: "AttackSubmittedRounds") ?? [:]).count, 1)
    }

    // MARK: - Score plausibility guard

    func testScorePlausibilityGuard() {
        XCTAssertFalse(AttackMatchManager.isPlausibleScore(-1))
        XCTAssertTrue(AttackMatchManager.isPlausibleScore(0))
        XCTAssertTrue(AttackMatchManager.isPlausibleScore(9999))
        XCTAssertFalse(AttackMatchManager.isPlausibleScore(10_000))
        XCTAssertFalse(AttackMatchManager.isPlausibleScore(Int.max))
    }

    func testSubmitWithoutActiveMatchDoesNotRecordSubmission() {
        let ghost = GhostReplayData(finalScore: 5, deathTimestamp: 3, snapshots: [])
        manager.submitRoundAttempt(score: 5, ghostData: ghost)
        XCTAssertTrue((defaults.dictionary(forKey: "AttackSubmittedRounds") ?? [:]).isEmpty)
    }
}
