//
//  AttackMatchManagerTests.swift
//  WiseFlyerTests
//
//  The Game Center Attack turn engine's pure logic: round resolution
//  (who gets a letter, who goes first next), submission de-dupe tracking,
//  and the score plausibility guard. No GameKit session is needed.
//

import XCTest
import GameKit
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

// MARK: - GameKit-facing orchestration (fakes behind the manager's seams)

/// A GKPlayer with canned identity (GameKit gives no public initializer).
private final class FakeGKPlayer: GKPlayer {
    private let fakeID: String
    private let fakeName: String
    init(id: String, name: String) {
        fakeID = id
        fakeName = name
        super.init()
    }
    override var gamePlayerID: String { fakeID }
    override var displayName: String { fakeName }
}

private final class FakeParticipant: GKTurnBasedParticipant {
    private let fakePlayer: GKPlayer?
    private var fakeStatus: GKTurnBasedParticipant.Status
    private var fakeOutcome: GKTurnBasedMatch.Outcome = .none

    init(id: String?, name: String = "", status: GKTurnBasedParticipant.Status = .active,
         outcome: GKTurnBasedMatch.Outcome = .none) {
        fakePlayer = id.map { FakeGKPlayer(id: $0, name: name.isEmpty ? $0.capitalized : name) }
        fakeStatus = status
        fakeOutcome = outcome
        super.init()
    }
    override var player: GKPlayer? { fakePlayer }
    override var status: GKTurnBasedParticipant.Status { fakeStatus }
    override var matchOutcome: GKTurnBasedMatch.Outcome {
        get { fakeOutcome }
        set { fakeOutcome = newValue }
    }
}

/// A GKTurnBasedMatch that records the turn/quit/remove calls and answers
/// their completion handlers synchronously with a scripted error.
private final class FakeGKMatch: GKTurnBasedMatch {
    private let fakeID: String
    private let fakeData: Data?
    private let fakeStatus: GKTurnBasedMatch.Status
    private let fakeParticipants: [GKTurnBasedParticipant]
    private let fakeCurrent: GKTurnBasedParticipant?

    var endTurnError: Error?
    var endMatchError: Error?
    var quitInTurnError: Error?
    var quitOutOfTurnError: Error?
    var removeError: Error?

    var endTurnCalls: [(next: [GKTurnBasedParticipant], data: Data)] = []
    var endMatchData: [Data] = []
    var quitInTurnCalls: [(next: [GKTurnBasedParticipant], timeout: TimeInterval)] = []
    var quitOutOfTurnCount = 0
    var removeCount = 0

    init(id: String = "gk1", data: Data? = nil, status: GKTurnBasedMatch.Status = .open,
         participants: [GKTurnBasedParticipant], current: GKTurnBasedParticipant?) {
        fakeID = id
        fakeData = data
        fakeStatus = status
        fakeParticipants = participants
        fakeCurrent = current
        super.init()
    }

    override var matchID: String { fakeID }
    override var matchData: Data? { fakeData }
    override var status: GKTurnBasedMatch.Status { fakeStatus }
    override var participants: [GKTurnBasedParticipant] { fakeParticipants }
    override var currentParticipant: GKTurnBasedParticipant? { fakeCurrent }

    override func endTurn(withNextParticipants nextParticipants: [GKTurnBasedParticipant],
                          turnTimeout timeout: TimeInterval, match matchData: Data,
                          completionHandler: ((Error?) -> Void)? = nil) {
        endTurnCalls.append((nextParticipants, matchData))
        completionHandler?(endTurnError)
    }

    override func endMatchInTurn(withMatch matchData: Data,
                                 completionHandler: ((Error?) -> Void)? = nil) {
        endMatchData.append(matchData)
        completionHandler?(endMatchError)
    }

    override func participantQuitInTurn(with matchOutcome: GKTurnBasedMatch.Outcome,
                                        nextParticipants: [GKTurnBasedParticipant],
                                        turnTimeout timeout: TimeInterval, match matchData: Data,
                                        completionHandler: ((Error?) -> Void)? = nil) {
        quitInTurnCalls.append((nextParticipants, timeout))
        completionHandler?(quitInTurnError)
    }

    override func participantQuitOutOfTurn(with matchOutcome: GKTurnBasedMatch.Outcome,
                                           withCompletionHandler completionHandler: ((Error?) -> Void)? = nil) {
        quitOutOfTurnCount += 1
        completionHandler?(quitOutOfTurnError)
    }

    override func remove(completionHandler: ((Error?) -> Void)? = nil) {
        removeCount += 1
        completionHandler?(removeError)
    }
}

private final class RecordingDelegate: AttackMatchManagerDelegate {
    var received: [AttackMatch] = []
    var errors: [Error] = []
    var quits: [GKTurnBasedMatch] = []
    var turns: [AttackMatch] = []

    func matchManager(_ manager: AttackMatchManager, didReceiveMatch match: AttackMatch) { received.append(match) }
    func matchManager(_ manager: AttackMatchManager, didFailWithError error: Error) { errors.append(error) }
    func matchManager(_ manager: AttackMatchManager, playerWantsToQuit match: GKTurnBasedMatch) { quits.append(match) }
    func matchManager(_ manager: AttackMatchManager, isNowPlayerTurn match: AttackMatch) { turns.append(match) }
}

private struct ScriptedError: Error {}

final class AttackMatchManagerGameKitTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!
    private let manager = AttackMatchManager.shared
    private let delegate = RecordingDelegate()

    private var authenticated = true
    private var findResult: GKTurnBasedMatch?
    private var loadResults: [String: GKTurnBasedMatch] = [:]
    private var listResult: [GKTurnBasedMatch]?

    private let pa = FakeParticipant(id: "alice")
    private let pb = FakeParticipant(id: "bob")

    override func setUp() {
        super.setUp()
        suiteName = "AttackMatchManagerGameKitTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        manager.submissionDefaults = defaults
        manager.delegate = delegate
        AttackMatch.localPlayerIDProvider = { "alice" }
        authenticated = true
        findResult = nil
        loadResults = [:]
        listResult = nil
        manager.isAuthenticatedProvider = { [unowned self] in authenticated }
        manager.findMatchProvider = { [unowned self] _, done in done(findResult, nil) }
        manager.loadMatchProvider = { [unowned self] id, done in
            if let m = loadResults[id] { done(m, nil) } else { done(nil, ScriptedError()) }
        }
        manager.loadMatchesProvider = { [unowned self] done in done(listResult, listResult == nil ? ScriptedError() : nil) }
    }

    override func tearDown() {
        manager.quitCurrentMatch()   // clears currentGKMatch/currentMatch (fake calls are inert)
        manager.delegate = nil
        manager.isAuthenticatedProvider = { GKLocalPlayer.local.isAuthenticated }
        manager.findMatchProvider = { GKTurnBasedMatch.find(for: $0, withCompletionHandler: $1) }
        manager.loadMatchProvider = { GKTurnBasedMatch.load(withID: $0, withCompletionHandler: $1) }
        manager.loadMatchesProvider = { GKTurnBasedMatch.loadMatches(completionHandler: $0) }
        manager.submissionDefaults = .standard
        AttackMatch.localPlayerIDProvider = { GKLocalPlayer.local.gamePlayerID }
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    // MARK: - Fixtures

    private func ghost(_ score: Int) -> GhostReplayData {
        GhostReplayData(finalScore: score, deathTimestamp: 2, snapshots: [])
    }

    private func attempt(_ id: String, _ score: Int) -> RoundAttempt {
        RoundAttempt(playerID: id, score: score, ghostData: nil, timestamp: Date(), isComplete: true)
    }

    /// alice (local) vs bob, round 1 with the given attempts.
    private func match(id: String = "m1", attempts: [RoundAttempt] = [], aliceLetters: Int = 0,
                       aliceTurn: Bool = true) -> AttackMatch {
        AttackMatch(
            matchID: id,
            createdAt: Date(),
            currentRoundNumber: 1,
            players: [
                AttackPlayer(playerID: "alice", displayName: "Alice",
                             letters: Array(AttackLetter.sequence.prefix(aliceLetters)), isCurrentTurn: aliceTurn),
                AttackPlayer(playerID: "bob", displayName: "Bob", letters: [], isCurrentTurn: !aliceTurn)
            ],
            rounds: [AttackRound(roundNumber: 1, seed: 7, attempts: attempts,
                                 scoreToBeat: attempts.first?.score)],
            status: .active
        )
    }

    private func encoded(_ m: AttackMatch) throws -> Data { try AttackMatchCoder.encode(m) }

    private func gk(id: String = "gk1", data: Data? = nil, status: GKTurnBasedMatch.Status = .open,
                    participants: [GKTurnBasedParticipant]? = nil,
                    current: GKTurnBasedParticipant?? = nil) -> FakeGKMatch {
        FakeGKMatch(id: id, data: data, status: status,
                    participants: participants ?? [pa, pb],
                    current: current ?? pa)
    }

    private func decoded(_ data: Data) throws -> AttackMatch { try AttackMatchCoder.decode(data) }

    // MARK: - findMatch / createMatch

    func testFindMatchRequiresAuthentication() {
        authenticated = false
        XCTAssertFalse(manager.isReady)
        manager.findMatch()
        XCTAssertEqual(delegate.errors.count, 1)
        XCTAssertEqual((delegate.errors.first as? AttackMatchError)?.errorDescription,
                       AttackMatchError.notAuthenticated.errorDescription)
    }

    func testCreateMatchUnauthenticatedCompletesNil() {
        authenticated = false
        var result: String? = "unset"
        manager.createMatch { result = $0 }
        XCTAssertNil(result)
        XCTAssertTrue(delegate.received.isEmpty)
    }

    func testCreateMatchWithoutResultCompletesNil() {
        findResult = nil
        var result: String? = "unset"
        manager.createMatch { result = $0 }
        XCTAssertNil(result)
    }

    func testCreateMatchBuildsInitialStateAndNotifiesDelegate() {
        findResult = gk(id: "fresh", participants: [pa, FakeParticipant(id: nil)])
        var result: String?
        manager.createMatch { result = $0 }
        XCTAssertEqual(result, "fresh")
        let received = try? XCTUnwrap(delegate.received.first)
        XCTAssertEqual(received?.matchID, "fresh")
        XCTAssertEqual(received?.currentRoundNumber, 1)
        XCTAssertEqual(received?.rounds.count, 1)
        XCTAssertEqual(received?.status, .active)
        XCTAssertEqual(received?.players.map(\.playerID), ["alice", "pending_1"], "unresolved opponent is a placeholder")
        XCTAssertEqual(received?.players.map(\.displayName), ["Alice", "Waiting..."])
        XCTAssertEqual(received?.players.map(\.isCurrentTurn), [true, false])
        XCTAssertEqual(manager.currentMatch?.matchID, "fresh")
        XCTAssertEqual(manager.currentGKMatch?.matchID, "fresh")
    }

    // MARK: - loadMatch

    func testLoadMatchMissingCompletesNil() {
        var called = false
        manager.loadMatch(id: "nope") { XCTAssertNil($0); called = true }
        XCTAssertTrue(called)
        XCTAssertNil(manager.currentGKMatch)
    }

    func testLoadMatchWithoutDataCompletesNilButKeepsGKMatch() {
        loadResults["m1"] = gk(id: "m1", data: nil)
        var out: AttackMatch? = match()
        manager.loadMatch(id: "m1") { out = $0 }
        XCTAssertNil(out)
        XCTAssertEqual(manager.currentGKMatch?.matchID, "m1")
        XCTAssertNil(manager.currentMatch)
    }

    func testLoadMatchWithCorruptDataCompletesNil() {
        loadResults["m1"] = gk(id: "m1", data: Data([1, 2, 3, 4]))
        var out: AttackMatch? = match()
        manager.loadMatch(id: "m1") { out = $0 }
        XCTAssertNil(out)
        XCTAssertNil(manager.currentMatch)
    }

    func testLoadMatchDecodesAndSetsCurrent() throws {
        loadResults["m1"] = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 9)])))
        var out: AttackMatch?
        manager.loadMatch(id: "m1") { out = $0 }
        XCTAssertEqual(out?.matchID, "m1")
        XCTAssertEqual(out?.currentRound?.attempts.count, 1)
        XCTAssertEqual(manager.currentMatch?.matchID, "m1")
    }

    // MARK: - setCurrentMatch

    func testSetCurrentMatchFailsWhenGKMatchCannotLoad() {
        var ok: Bool?
        manager.setCurrentMatch(match()) { ok = $0 }
        XCTAssertEqual(ok, false)
        XCTAssertNil(manager.currentMatch)
    }

    func testSetCurrentMatchPrefersFreshGameCenterDataAndSyncsTurn() throws {
        let stale = match()
        let fresh = match(attempts: [attempt("bob", 12)], aliceTurn: false)
        loadResults["m1"] = gk(id: "m1", data: try encoded(fresh), current: pa)
        var ok: Bool?
        manager.setCurrentMatch(stale) { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(manager.currentMatch?.currentRound?.attempts.count, 1, "fresh GC data wins over the stale copy")
        let alice = manager.currentMatch?.players.first { $0.playerID == "alice" }
        let bob = manager.currentMatch?.players.first { $0.playerID == "bob" }
        XCTAssertEqual(alice?.isCurrentTurn, true, "turn follows GC's currentParticipant")
        XCTAssertEqual(bob?.isCurrentTurn, false)
    }

    func testSetCurrentMatchFallsBackToPassedMatchWithoutData() {
        loadResults["m1"] = gk(id: "m1", data: nil)
        var ok: Bool?
        manager.setCurrentMatch(match(attempts: [attempt("bob", 3)])) { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(manager.currentMatch?.currentRound?.attempts.first?.score, 3)
    }

    // MARK: - loadActiveMatches

    func testLoadActiveMatchesFailureCompletesEmpty() {
        listResult = nil
        var out: [AttackMatch]?
        manager.loadActiveMatches { out = $0 }
        XCTAssertEqual(out?.count, 0)
    }

    func testLoadActiveMatchesFiltersAndBuilds() throws {
        let data = try encoded(match(id: "good"))
        let good = gk(id: "good", data: data)
        let ended = gk(id: "ended", data: data, status: .ended)
        let declined = gk(id: "declined", data: data,
                          participants: [FakeParticipant(id: "alice", status: .declined), pb])
        let quit = gk(id: "quit", data: data,
                      participants: [FakeParticipant(id: "alice", outcome: .quit), pb])
        let corrupt = gk(id: "corrupt", data: Data([9, 9, 9]))
        let freshOpen = gk(id: "open-new", data: nil, status: .open)
        let freshMatching = gk(id: "matching-new", data: nil, status: .matching)
        let noDataUnknown = gk(id: "unknown-new", data: nil, status: .unknown)
        listResult = [good, ended, declined, quit, corrupt, freshOpen, freshMatching, noDataUnknown]

        var out: [AttackMatch] = []
        manager.loadActiveMatches { out = $0 }
        XCTAssertEqual(out.map(\.matchID), ["good", "open-new", "matching-new"])
        XCTAssertEqual(out[1].rounds.count, 1, "no-data match gets a fresh first round")
    }

    func testLoadActiveMatchesClearsTrackingWhenRoundAdvancedAndPrunesStale() throws {
        // Tracked for round 1 but the saved match is already on round 2.
        var advanced = match(id: "adv")
        advanced.currentRoundNumber = 2
        advanced.rounds.append(AttackRound(roundNumber: 2, seed: 3, attempts: [], scoreToBeat: nil))
        let same = match(id: "same")
        manager.markAsSubmitted(matchID: "adv", roundNumber: 1)
        manager.markAsSubmitted(matchID: "same", roundNumber: 1)
        manager.markAsSubmitted(matchID: "gone", roundNumber: 4)
        listResult = [gk(id: "adv", data: try encoded(advanced)), gk(id: "same", data: try encoded(same))]

        var out: [AttackMatch] = []
        manager.loadActiveMatches { out = $0 }
        XCTAssertEqual(out.count, 2)
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "adv", roundNumber: 1), "opponent played: tracking cleared")
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "same", roundNumber: 1), "same round: still blocked")
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "gone", roundNumber: 4), "stale entries pruned")
    }

    // MARK: - updatePlayersFromGKMatch

    func testUpdatePlayersReplacesPlaceholdersAndAddsMissing() {
        var m = match()
        m.players = [
            AttackPlayer(playerID: "alice", displayName: "Alice", letters: [], isCurrentTurn: false),
            AttackPlayer(playerID: "pending_1", displayName: "Waiting...", letters: [], isCurrentTurn: false)
        ]
        let out = manager.updatePlayersFromGKMatch(m, gkMatch: gk(current: pb))
        XCTAssertEqual(out.players.map(\.playerID), ["alice", "bob"])
        XCTAssertEqual(out.players.map(\.isCurrentTurn), [false, true], "bob is GC's current participant")
        XCTAssertEqual(out.players[1].displayName, "Bob")
    }

    func testUpdatePlayersSyncsTurnFlagsToCurrentParticipant() {
        let out = manager.updatePlayersFromGKMatch(match(aliceTurn: true), gkMatch: gk(current: pb))
        XCTAssertEqual(out.players.map(\.isCurrentTurn), [false, true])
    }

    func testUpdatePlayersCreatesRoundOneWhenNoRounds() {
        var m = match()
        m.rounds = []
        m.currentRoundNumber = 5
        let out = manager.updatePlayersFromGKMatch(m, gkMatch: gk())
        XCTAssertEqual(out.rounds.count, 1)
        XCTAssertEqual(out.currentRoundNumber, 1)
        XCTAssertNotNil(out.currentRound)
    }

    func testUpdatePlayersRenumbersRoundsWhenCurrentRoundMissing() {
        var m = match()
        m.rounds = [
            AttackRound(roundNumber: 5, seed: 1, attempts: [], scoreToBeat: nil),
            AttackRound(roundNumber: 6, seed: 2, attempts: [attempt("bob", 4)], scoreToBeat: 4)
        ]
        m.currentRoundNumber = 1
        let out = manager.updatePlayersFromGKMatch(m, gkMatch: gk())
        XCTAssertEqual(out.rounds.map(\.roundNumber), [1, 2])
        XCTAssertEqual(out.rounds.map(\.seed), [1, 2])
        XCTAssertEqual(out.currentRoundNumber, 2)
        XCTAssertEqual(out.currentRound?.attempts.count, 1)
    }

    // MARK: - handleNewMatch / createNewMatch

    func testHandleNewMatchDecodesExistingState() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        XCTAssertEqual(delegate.received.first?.matchID, "m1")
        XCTAssertEqual(manager.currentMatch?.matchID, "m1")
        XCTAssertEqual(manager.currentGKMatch?.matchID, "m1")
    }

    func testHandleNewMatchReportsCorruptData() {
        manager.handleNewMatch(gk(data: Data([1, 2, 3])))
        XCTAssertEqual(delegate.errors.count, 1)
        XCTAssertTrue(delegate.received.isEmpty)
    }

    func testCreateNewMatchMarksOnlyCurrentParticipantsTurn() {
        let out = manager.createNewMatch(gkMatch: gk(id: "x", current: pb))
        XCTAssertEqual(out.matchID, "x")
        XCTAssertEqual(out.players.map(\.isCurrentTurn), [false, true])
        XCTAssertEqual(out.currentRoundNumber, 1)
        XCTAssertEqual(out.status, .active)
    }

    // MARK: - submitRoundAttempt

    func testSubmitRejectsImplausibleScoreAndMismatchedReplay() throws {
        manager.handleNewMatch(gk(id: "m1", data: try encoded(match())))
        manager.submitRoundAttempt(score: 10_000, ghostData: ghost(10_000))
        manager.submitRoundAttempt(score: -1, ghostData: ghost(-1))
        manager.submitRoundAttempt(score: 5, ghostData: ghost(6))   // replay says 6, claimed 5
        XCTAssertEqual(manager.currentMatch?.currentRound?.attempts.count, 0)
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))
    }

    func testSubmitWithoutGKMatchIsIgnored() {
        manager.submitRoundAttempt(score: 5, ghostData: ghost(5))
        XCTAssertNil(manager.currentMatch)
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))
    }

    func testFirstAttemptSetsScoreToBeatAndPassesTurnToOpponent() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 8, ghostData: ghost(8))

        let round = manager.currentMatch?.currentRound
        XCTAssertEqual(round?.attempts.count, 1)
        XCTAssertEqual(round?.attempts.first?.playerID, "alice")
        XCTAssertEqual(round?.scoreToBeat, 8)
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1))

        XCTAssertEqual(m.endTurnCalls.count, 1)
        XCTAssertEqual(m.endTurnCalls[0].next.compactMap { $0.player?.gamePlayerID }, ["bob"])
        let saved = try decoded(m.endTurnCalls[0].data)
        XCTAssertEqual(saved.currentRound?.attempts.first?.score, 8)
        XCTAssertEqual(saved.currentRound?.attempts.first?.ghostData?.finalScore, 8)
    }

    func testSecondAttemptResolvesRoundAndLoserStartsNextRound() throws {
        let m = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 10)])), current: pa)
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 4, ghostData: ghost(4))   // alice fails to beat 10

        let after = try XCTUnwrap(manager.currentMatch)
        XCTAssertEqual(after.players.first { $0.playerID == "alice" }?.letters, [.A1])
        XCTAssertEqual(after.currentRoundNumber, 2)
        XCTAssertEqual(after.rounds.count, 2)
        XCTAssertTrue(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1), "tracks the round just played, not the new one")
        // The loser (alice) sets the next score, so the turn comes back to her.
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["alice"])
    }

    func testSecondAttemptWinPassesNextRoundToOpponentWhoLost() throws {
        let m = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 3)])), current: pa)
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 9, ghostData: ghost(9))   // alice beats 3, bob gets a letter

        XCTAssertEqual(manager.currentMatch?.players.first { $0.playerID == "bob" }?.letters, [.A1])
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])
    }

    func testFinalLetterEndsMatchAndAssignsOutcomes() throws {
        let observer = FakeParticipant(id: nil)   // unresolved seat
        let bystander = FakeParticipant(id: "carol")   // resolved but neither winner nor loser
        let m = gk(id: "m1",
                   data: try encoded(match(attempts: [attempt("bob", 10)], aliceLetters: 5)),
                   participants: [pa, pb, observer, bystander], current: pa)
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 1, ghostData: ghost(1))   // alice's sixth letter

        XCTAssertEqual(manager.currentMatch?.status, .completed)
        XCTAssertTrue(m.endTurnCalls.isEmpty)
        XCTAssertEqual(m.endMatchData.count, 1)
        XCTAssertEqual(pa.matchOutcome, .lost)
        XCTAssertEqual(pb.matchOutcome, .won)
        XCTAssertEqual(observer.matchOutcome, GKTurnBasedMatch.Outcome.none)
        XCTAssertEqual(bystander.matchOutcome, .tied)
        XCTAssertEqual(try decoded(m.endMatchData[0]).status, .completed)
        XCTAssertTrue(delegate.errors.isEmpty)
    }

    func testEndMatchFailureIsReportedToDelegate() throws {
        let m = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 10)], aliceLetters: 5)), current: pa)
        m.endMatchError = ScriptedError()
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 1, ghostData: ghost(1))
        XCTAssertEqual(delegate.errors.count, 1)
    }

    func testEndTurnFailureIsReportedToDelegate() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        m.endTurnError = ScriptedError()
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 2, ghostData: ghost(2))
        XCTAssertEqual(delegate.errors.count, 1)
    }

    func testTieKeepsScoreSetterFirstAndPassesTurnBackToThem() throws {
        let m = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 6)], aliceTurn: false)), current: pa)
        manager.handleNewMatch(m)
        manager.submitRoundAttempt(score: 6, ghostData: ghost(6))
        XCTAssertTrue(manager.currentMatch?.players.allSatisfy { $0.letters.isEmpty } ?? false)
        XCTAssertEqual(manager.currentMatch?.currentRoundNumber, 2)
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])
    }

    // MARK: - saveAndAdvanceTurn fallbacks

    func testSaveWithoutGKMatchDoesNothing() {
        manager.saveAndAdvanceTurn(match: match())   // no current GK match: must not crash
        XCTAssertTrue(delegate.errors.isEmpty)
    }

    func testNewRoundWithNoMarkedPlayerFallsBackToOpponent() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        var next = match()
        next.players[0].isCurrentTurn = false
        next.players[1].isCurrentTurn = false
        manager.saveAndAdvanceTurn(match: next)
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])
    }

    func testMissingCurrentRoundAndCompletedRoundFallBackToOpponent() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        var orphan = match()
        orphan.currentRoundNumber = 42
        manager.saveAndAdvanceTurn(match: orphan)
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])

        let full = match(attempts: [attempt("alice", 1), attempt("bob", 2)])
        manager.saveAndAdvanceTurn(match: full)
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])
    }

    func testUnknownNextPlayerFallsBackToEveryoneButLocal() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        var stranger = match()
        stranger.players[0].isCurrentTurn = false
        stranger.players[1] = AttackPlayer(playerID: "carol", displayName: "Carol", letters: [], isCurrentTurn: true)
        manager.saveAndAdvanceTurn(match: stranger)
        XCTAssertEqual(m.endTurnCalls.last?.next.compactMap { $0.player?.gamePlayerID }, ["bob"])
    }

    func testOversizedMatchFailsToEncodeAndReportsError() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(m)
        var huge = match()
        // Incompressible name pushes the payload past Game Center's 64KB limit.
        var rng = SystemRandomNumberGenerator()
        let noise = (0..<120_000).map { _ in UInt8.random(in: 0...255, using: &rng) }
        huge.players[0] = AttackPlayer(playerID: "alice", displayName: Data(noise).base64EncodedString(),
                                       letters: [], isCurrentTurn: true)
        manager.saveAndAdvanceTurn(match: huge)
        XCTAssertEqual(delegate.errors.count, 1)
        XCTAssertTrue(m.endTurnCalls.isEmpty)
    }

    // MARK: - quitCurrentMatch

    func testQuitCurrentMatchWithoutMatchIsNoop() {
        manager.quitCurrentMatch()
        XCTAssertNil(manager.currentGKMatch)
    }

    func testQuitCurrentMatchOnOurTurnQuitsInTurnToOpponents() throws {
        let m = gk(id: "m1", data: try encoded(match()), current: pa)
        manager.handleNewMatch(m)
        manager.quitCurrentMatch()
        XCTAssertEqual(m.quitInTurnCalls.count, 1)
        XCTAssertEqual(m.quitInTurnCalls[0].next.compactMap { $0.player?.gamePlayerID }, ["bob"])
        XCTAssertEqual(m.quitOutOfTurnCount, 0)
        XCTAssertNil(manager.currentGKMatch)
        XCTAssertNil(manager.currentMatch)
    }

    func testQuitCurrentMatchOutOfTurnQuitsOutOfTurn() throws {
        let m = gk(id: "m1", data: try encoded(match()), current: pb)
        manager.handleNewMatch(m)
        manager.quitCurrentMatch()
        XCTAssertEqual(m.quitOutOfTurnCount, 1)
        XCTAssertTrue(m.quitInTurnCalls.isEmpty)
        XCTAssertNil(manager.currentGKMatch)
    }

    // MARK: - quitMatch

    func testQuitMatchClearsTrackingAndFailsWhenNotLoadable() {
        manager.markAsSubmitted(matchID: "q", roundNumber: 2)
        var ok: Bool?
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, false)
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "q", roundNumber: 2))
    }

    func testQuitMatchInTurnSucceeds() {
        let m = gk(id: "q", current: pa)
        loadResults["q"] = m
        var ok: Bool?
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(m.quitInTurnCalls.count, 1)
        XCTAssertEqual(m.removeCount, 0)
    }

    func testQuitMatchInTurnFallsBackToRemove() {
        let m = gk(id: "q", current: pa)
        m.quitInTurnError = ScriptedError()
        loadResults["q"] = m
        var ok: Bool?
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(m.removeCount, 1)

        m.removeError = ScriptedError()
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, false, "quit and remove both failed")
    }

    func testQuitMatchOutOfTurnPaths() {
        let m = gk(id: "q", current: pb)
        loadResults["q"] = m
        var ok: Bool?
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(m.quitOutOfTurnCount, 1)

        m.quitOutOfTurnError = ScriptedError()
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, true)
        XCTAssertEqual(m.removeCount, 1)

        m.removeError = ScriptedError()
        manager.quitMatch(matchID: "q") { ok = $0 }
        XCTAssertEqual(ok, false)
    }

    // MARK: - cleanupAllMatches

    func testCleanupAllMatchesFailureReturnsZero() {
        listResult = nil
        let done = expectation(description: "cleanup")
        manager.cleanupAllMatches { count in
            XCTAssertEqual(count, 0)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
    }

    func testCleanupAllMatchesCountsEveryStrategy() {
        manager.markAsSubmitted(matchID: "m1", roundNumber: 1)

        let ended = gk(id: "ended", status: .ended, current: pa)
        let ourTurnOK = gk(id: "a", current: pa)
        let ourTurnRemoved = gk(id: "b", current: pa)
        ourTurnRemoved.quitInTurnError = ScriptedError()
        let ourTurnStuck = gk(id: "c", current: pa)
        ourTurnStuck.quitInTurnError = ScriptedError()
        ourTurnStuck.removeError = ScriptedError()
        let theirTurnOK = gk(id: "d", current: pb)
        let theirTurnRemoved = gk(id: "e", current: pb)
        theirTurnRemoved.quitOutOfTurnError = ScriptedError()
        let theirTurnStuck = gk(id: "f", current: pb)
        theirTurnStuck.quitOutOfTurnError = ScriptedError()
        theirTurnStuck.removeError = ScriptedError()
        let noCurrentOK = gk(id: "g", current: .some(nil))
        let noCurrentStuck = gk(id: "h", current: .some(nil))
        noCurrentStuck.removeError = ScriptedError()

        listResult = [ended, ourTurnOK, ourTurnRemoved, ourTurnStuck, theirTurnOK, theirTurnRemoved,
                      theirTurnStuck, noCurrentOK, noCurrentStuck]

        let done = expectation(description: "cleanup")
        var count = -1
        manager.cleanupAllMatches { count = $0; done.fulfill() }
        wait(for: [done], timeout: 5)

        XCTAssertEqual(count, 5, "a, b (via remove), d, e (via remove) and g succeed; c, f and h are stuck")
        XCTAssertEqual(ended.removeCount + ended.quitInTurnCalls.count + ended.quitOutOfTurnCount, 0, "ended matches are left alone")
        XCTAssertEqual(ourTurnRemoved.removeCount, 1)
        XCTAssertEqual(noCurrentOK.removeCount, 1)
        XCTAssertEqual(ourTurnOK.quitInTurnCalls.first?.timeout, 0)
        XCTAssertEqual(ourTurnOK.participants.map(\.matchOutcome), [.quit, .quit], "every seat marked quit")
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1), "tracking wiped")
    }

    // MARK: - GKLocalPlayerListener

    func testTurnEventForEndedMatchNotifiesAbandonedAndDoesNotAdopt() throws {
        let m = gk(id: "m1", data: try encoded(match()), status: .ended)
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: m, didBecomeActive: true)
        XCTAssertEqual(delegate.received.first?.status, .abandoned)
        XCTAssertTrue(delegate.turns.isEmpty)
        XCTAssertNil(manager.currentGKMatch)
    }

    func testTurnEventWithQuitParticipantNotifiesAbandoned() throws {
        let quitter = FakeParticipant(id: "bob", outcome: .quit)
        let m = gk(id: "m1", data: try encoded(match()), participants: [pa, quitter])
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: m, didBecomeActive: false)
        XCTAssertEqual(delegate.received.first?.status, .abandoned)
    }

    func testTurnEventForEndedMatchWithoutDataSaysNothing() {
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: gk(data: nil, status: .ended), didBecomeActive: true)
        XCTAssertTrue(delegate.received.isEmpty)
        XCTAssertTrue(delegate.errors.isEmpty)
    }

    func testTurnEventBecomingActiveReportsPlayerTurnAndClearsTracking() throws {
        manager.markAsSubmitted(matchID: "m1", roundNumber: 1)
        let m = gk(id: "m1", data: try encoded(match(attempts: [attempt("bob", 5)])), current: pa)
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: m, didBecomeActive: true)
        XCTAssertEqual(delegate.turns.count, 1)
        XCTAssertTrue(delegate.received.isEmpty)
        XCTAssertEqual(manager.currentMatch?.matchID, "m1")
        XCTAssertEqual(manager.currentGKMatch?.matchID, "m1")
        XCTAssertFalse(manager.hasLocallySubmitted(matchID: "m1", roundNumber: 1), "opponent played: tracking cleared")
    }

    func testTurnEventInBackgroundReportsReceivedMatch() throws {
        let m = gk(id: "m1", data: try encoded(match()))
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: m, didBecomeActive: false)
        XCTAssertEqual(delegate.received.count, 1)
        XCTAssertTrue(delegate.turns.isEmpty)
    }

    func testTurnEventWithCorruptDataReportsError() {
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: gk(data: Data([5, 5, 5])), didBecomeActive: true)
        XCTAssertEqual(delegate.errors.count, 1)
    }

    func testTurnEventWithoutDataBuildsFreshMatch() {
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: gk(id: "fresh", data: nil), didBecomeActive: true)
        XCTAssertEqual(delegate.turns.first?.matchID, "fresh")
        manager.player(GKLocalPlayer.local, receivedTurnEventFor: gk(id: "fresh2", data: Data()), didBecomeActive: false)
        XCTAssertEqual(delegate.received.first?.matchID, "fresh2")
    }

    func testWantsToQuitForwardsToDelegate() {
        let m = gk(id: "w")
        manager.player(GKLocalPlayer.local, wantsToQuitMatch: m)
        XCTAssertTrue(delegate.quits.first === m)
    }

    func testMatchEndedRefreshesOnlyTheCurrentMatch() throws {
        let current = gk(id: "m1", data: try encoded(match()))
        manager.handleNewMatch(current)
        delegate.received.removeAll()

        var finished = match()
        finished.status = .completed
        let ended = gk(id: "m1", data: try encoded(finished), status: .ended)
        manager.player(GKLocalPlayer.local, matchEnded: ended)
        XCTAssertEqual(delegate.received.first?.status, .completed)
        XCTAssertEqual(manager.currentMatch?.status, .completed)

        delegate.received.removeAll()
        manager.player(GKLocalPlayer.local, matchEnded: gk(id: "other", data: try encoded(finished), status: .ended))
        XCTAssertTrue(delegate.received.isEmpty, "a different match is not adopted")

        manager.player(GKLocalPlayer.local, matchEnded: gk(id: "m1", data: Data([1, 2]), status: .ended))
        XCTAssertTrue(delegate.received.isEmpty, "undecodable data is ignored")
    }

    // MARK: - Matchmaker delegate

    func testMatchmakerFailureAndFoundCallbacks() throws {
        let vc = GKTurnBasedMatchmakerViewController(matchRequest: GKMatchRequest())
        manager.turnBasedMatchmakerViewControllerWasCancelled(vc)
        manager.turnBasedMatchmakerViewController(vc, didFailWithError: ScriptedError())
        XCTAssertEqual(delegate.errors.count, 1)
        manager.turnBasedMatchmakerViewController(vc, didFind: gk(id: "found", data: nil))
        XCTAssertEqual(delegate.received.first?.matchID, "found")
    }

    // MARK: - Event registration

    func testRegisterForEventsDoesNotDisturbState() {
        manager.registerForEvents()
        GKLocalPlayer.local.unregisterAllListeners()
        XCTAssertNil(manager.currentGKMatch)
    }

    // MARK: - Errors

    func testErrorDescriptionsAreAllPresent() {
        for e in [AttackMatchError.notAuthenticated, .noMatchData, .encodingFailed, .decodingFailed] {
            XCTAssertFalse((e.errorDescription ?? "").isEmpty)
        }
    }
}
