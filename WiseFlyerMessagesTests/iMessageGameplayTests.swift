//
//  iMessageGameplayTests.swift
//  WiseFlyerMessagesTests
//
//  iMessage gameplay view model (round-result computation, dismiss/abandon
//  persistence, interruption restart) and MessagesViewController's pure
//  turn/URL helpers.
//

import XCTest
import SpriteKit

final class iMessageGameViewModelTests: XCTestCase {

    private var matchIDs: [String] = []

    override func tearDown() {
        let keys = UserDefaults.standard.dictionaryRepresentation().keys
        for id in matchIDs {
            for key in keys where key.contains(id) { UserDefaults.standard.removeObject(forKey: key) }
        }
        matchIDs = []
        super.tearDown()
    }

    private func match(p1Letters: Int = 0, p2Letters: Int = 0, attempts: [PortableAttempt] = [],
                       scoreToBeat: Int? = nil) -> PortableAttackMatch {
        let id = UUID().uuidString
        matchIDs.append(id)
        return PortableAttackMatch(
            matchID: id,
            currentRoundNumber: 1,
            player1: PortablePlayer(playerID: "p1", displayName: "Ada", letters: Array(AttackLetter.sequence.prefix(p1Letters))),
            player2: PortablePlayer(playerID: "p2", displayName: "Bo", letters: Array(AttackLetter.sequence.prefix(p2Letters))),
            rounds: [PortableRound(roundNumber: 1, seed: 3, attempts: attempts, scoreToBeat: scoreToBeat ?? attempts.first?.score)],
            status: .active,
            currentTurnPlayerID: "p1"
        )
    }

    private func attempt(_ id: String, _ score: Int, ghost: GhostReplayData? = nil) -> PortableAttempt {
        PortableAttempt(playerID: id, score: score, ghostData: ghost, isComplete: true)
    }

    private func ghost(_ score: Int) -> GhostReplayData {
        GhostReplayData(finalScore: score, deathTimestamp: 1.5,
                        snapshots: [GhostSnapshot(timestampMs: 0, yPosition: 100, didTap: true)])
    }

    private func viewModel(_ m: PortableAttackMatch, me: String = "p1") -> (iMessageGameViewModel, iMessageMatchProvider) {
        let provider = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                             playerID: me, playerName: me == "p1" ? "Ada" : "Bo")
        return (iMessageGameViewModel(provider: provider), provider)
    }

    /// attackRoundComplete hops to the main queue; drain it deterministically.
    private func drainMain() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)
    }

    // MARK: - Init

    func testInitMapsYouAndThemAndRoundState() {
        let (vm, _) = viewModel(match(p2Letters: 2, attempts: [attempt("p2", 6)]), me: "p2")
        XCTAssertFalse(vm.isPlayer1)
        XCTAssertEqual(vm.player1Name, "THEM")
        XCTAssertEqual(vm.player2Name, "YOU")
        XCTAssertEqual(vm.player2Letters, ["A", "T"])
        XCTAssertEqual(vm.scoreToBeat, 6)
        XCTAssertEqual(vm.currentRoundNumber, 1)
        XCTAssertTrue(vm.scene.forcePhoneScale, "iMessage renders phone-scale even on iPad")
    }

    // MARK: - Round results (live: attackRoundComplete)

    func testFailingToBeatGivesMeALetterAndNextRound() throws {
        let (vm, provider) = viewModel(match(attempts: [attempt("p2", 5, ghost: ghost(5))]))
        vm.attackRoundComplete(score: 3, ghostData: ghost(3))
        drainMain()

        XCTAssertTrue(vm.showResult)
        XCTAssertFalse(vm.isPlaying)
        XCTAssertEqual(vm.finalScore, 3)
        XCTAssertFalse(vm.youWonRound)
        XCTAssertTrue(vm.youGotLetter)
        XCTAssertFalse(vm.roundWasTie)
        XCTAssertEqual(vm.letterGained, "A")
        XCTAssertTrue(vm.mustPlayNextRound, "loser sets the next score immediately")
        XCTAssertFalse(vm.isMatchOver)
        let result = try XCTUnwrap(vm.roundResult)
        XCTAssertEqual(result.yourScore, 3)
        XCTAssertEqual(result.opponentScore, 5)
        XCTAssertEqual(result.opponentName, "THEM")
        XCTAssertFalse(result.isWaitingForOpponent)
        XCTAssertEqual(provider.match.player1.letters, [.A1])
        XCTAssertEqual(vm.completedRoundNumber, 1)
    }

    func testBeatingTheScoreWinsRoundAndOpponentGetsLetter() {
        let (vm, provider) = viewModel(match(p2Letters: 1, attempts: [attempt("p2", 5)]))
        vm.attackRoundComplete(score: 9, ghostData: ghost(9))
        drainMain()
        XCTAssertTrue(vm.youWonRound)
        XCTAssertFalse(vm.youGotLetter)
        XCTAssertEqual(vm.letterGained, "T")
        XCTAssertFalse(vm.mustPlayNextRound)
        XCTAssertEqual(provider.match.player2?.letters, [.A1, .T1])
    }

    func testTieCountsAsALossForTheSecondPlayer() {
        let (vm, _) = viewModel(match(attempts: [attempt("p2", 5)]))
        vm.attackRoundComplete(score: 5, ghostData: ghost(5))
        drainMain()
        XCTAssertTrue(vm.roundWasTie)
        XCTAssertFalse(vm.youWonRound)
        XCTAssertTrue(vm.youGotLetter)
        XCTAssertTrue(vm.roundResult?.isTie ?? false)
    }

    func testGivingTheSixthLetterWinsTheMatch() {
        let (vm, provider) = viewModel(match(p2Letters: 5, attempts: [attempt("p2", 1)]))
        vm.attackRoundComplete(score: 2, ghostData: ghost(2))
        drainMain()
        XCTAssertTrue(vm.isMatchOver)
        XCTAssertTrue(vm.youWonMatch)
        XCTAssertFalse(vm.mustPlayNextRound)
        XCTAssertEqual(provider.match.status, .completed)
        XCTAssertTrue(vm.roundResult?.isMatchOver ?? false)
    }

    func testFirstAttemptShowsWaitingForOpponent() {
        let (vm, provider) = viewModel(match())
        vm.attackRoundComplete(score: 4, ghostData: ghost(4))
        drainMain()
        XCTAssertTrue(vm.isWaitingForOpponent)
        XCTAssertTrue(vm.showResult)
        XCTAssertTrue(vm.roundResult?.isWaitingForOpponent ?? false)
        XCTAssertTrue(provider.hasPendingAttempt(), "attempt persisted until the message is sent")
    }

    func testDuplicateRoundCompleteDoesNotRecordTwice() {
        let (vm, provider) = viewModel(match())
        vm.attackRoundComplete(score: 4, ghostData: ghost(4))
        drainMain()
        vm.attackRoundComplete(score: 8, ghostData: ghost(8))
        drainMain()
        XCTAssertEqual(provider.match.rounds[0].attempts.map(\.score), [4])
    }

    func testMismatchedGhostIsNotRecorded() {
        let (vm, provider) = viewModel(match())
        vm.attackRoundComplete(score: 4, ghostData: ghost(9))
        drainMain()
        XCTAssertTrue(provider.match.rounds[0].attempts.isEmpty)
        XCTAssertFalse(vm.showResult)
    }

    // MARK: - Round results (re-opened message: startGame)

    func testReopenedCompletedRoundComputesResultFromScoreToBeat() {
        // I (p1) set 7, opponent answered 7 → I won (they didn't beat me).
        let (vm, _) = viewModel(match(attempts: [attempt("p1", 7), attempt("p2", 7)]))
        vm.startGame()
        XCTAssertTrue(vm.showResult)
        XCTAssertTrue(vm.youWonRound)
        XCTAssertFalse(vm.youGotLetter)
        XCTAssertTrue(vm.roundWasTie)
        XCTAssertEqual(vm.finalScore, 7)
    }

    func testReopenedRoundWithOnlyMyAttemptWaits() {
        let (vm, _) = viewModel(match(attempts: [attempt("p1", 2)]))
        vm.startGame()
        XCTAssertTrue(vm.isWaitingForOpponent)
        XCTAssertTrue(vm.showResult)
        XCTAssertEqual(vm.finalScore, 2)
    }

    func testReceivedCompletedMatchIsViewOnly() {
        var m = match(p1Letters: 6, attempts: [attempt("p1", 7), attempt("p2", 7)])
        m.status = .completed
        let (vm, _) = viewModel(m, me: "p2")
        vm.startGame()
        XCTAssertTrue(vm.isViewingReceivedResult)
    }

    // MARK: - Dismiss / abandon persistence

    private func startPlaying(_ vm: iMessageGameViewModel) {
        vm.scene.size = CGSize(width: 375, height: 667)
        vm.scene.setupForChallenge(seed: 3, opponentReplay: nil, scoreToBeat: nil)
        vm.scene.startGame()
        vm.scene.bird?.startPlaying()
        let t = CACurrentMediaTime()
        vm.scene.update(t)
        vm.scene.update(t + 0.1)
        XCTAssertTrue(vm.scene.isActivelyPlaying, "precondition: mid-round")
    }

    func testDismissMidRoundRecordsCurrentScoreAndSavesState() {
        let (vm, provider) = viewModel(match())
        startPlaying(vm)
        vm.scene.score = 3
        vm.saveStateOnDismiss()
        XCTAssertEqual(provider.match.rounds[0].attempts.map(\.score), [3], "closing mid-flight locks in the score")
        XCTAssertTrue(provider.hasPendingAttempt())
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(provider.match.matchID)"))
    }

    func testAbandonMidRoundSavesNothing() {
        let (vm, provider) = viewModel(match())
        startPlaying(vm)
        vm.abandonAttempt()
        vm.saveStateOnDismiss()
        XCTAssertTrue(provider.match.rounds[0].attempts.isEmpty)
        XCTAssertFalse(provider.hasPendingAttempt())
        XCTAssertNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(provider.match.matchID)"))
    }

    func testAbandonAfterDeathStillSavesTheScore() {
        let (vm, provider) = viewModel(match())
        startPlaying(vm)
        vm.scene.score = 2
        vm.scene.didBegin(SKPhysicsContact())   // owl died; attackRoundComplete is in flight
        vm.abandonAttempt()                      // X pressed after death: no retry allowed
        vm.saveStateOnDismiss()
        XCTAssertEqual(provider.match.rounds[0].attempts.map(\.score), [2])
        drainMain()
        XCTAssertEqual(provider.match.rounds[0].attempts.map(\.score), [2], "no duplicate when the async report lands")
    }

    func testDismissAfterRecordedAttemptPersistsIt() {
        let (vm, provider) = viewModel(match())
        provider.recordAttemptLocally(score: 5, ghostData: nil)
        vm.saveStateOnDismiss()
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(provider.match.matchID)"))
    }

    func testDismissAfterSubmitOnlyResavesMatchState() {
        let (vm, provider) = viewModel(match())
        vm.attackScoreChanged(score: 4)
        vm.submitScore()
        vm.saveStateOnDismiss()
        XCTAssertTrue(provider.match.rounds[0].attempts.isEmpty, "after send, dismiss only re-saves match state")
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(provider.match.matchID)"))
    }

    func testSubmitScoreOnFinishedMatchSavesPendingResult() {
        let (vm, provider) = viewModel(match(p2Letters: 5, attempts: [attempt("p2", 1)]))
        var completed = false
        provider.onMatchComplete = { _, _ in completed = true }
        vm.attackRoundComplete(score: 2, ghostData: ghost(2))
        drainMain()
        vm.submitScore()
        XCTAssertTrue(completed)
        XCTAssertTrue(provider.hasPendingMatchResult(), "result survives an unsent message")
    }

    // MARK: - Interruption

    func testRestartIfNeededUnpausesScene() {
        let (vm, _) = viewModel(match())
        vm.scene.isPaused = true
        vm.isScenePaused = true
        vm.restartIfNeeded()
        XCTAssertFalse(vm.scene.isPaused)
        XCTAssertFalse(vm.isScenePaused)
    }

    func testInterruptedRoundRestartsFromScratch() {
        let (interrupted, _) = viewModel(match())
        interrupted.isPlaying = true
        interrupted.markInterrupted()
        interrupted.restartIfNeeded()
        XCTAssertFalse(interrupted.isPlaying, "a collapse mid-flight restarts the round")

        let (resumed, _) = viewModel(match())
        resumed.isPlaying = true
        resumed.restartIfNeeded()
        XCTAssertTrue(resumed.isPlaying, "no interruption → keep playing")
    }
}

final class MessagesViewControllerLogicTests: XCTestCase {

    private func match(p2: Bool = true, attempts: [String] = [], turn: String = "p1", rounds: Bool = true) -> PortableAttackMatch {
        PortableAttackMatch(
            matchID: UUID().uuidString,
            currentRoundNumber: 1,
            player1: PortablePlayer(playerID: "p1", displayName: "Ada"),
            player2: p2 ? PortablePlayer(playerID: "p2", displayName: "Bo") : nil,
            rounds: rounds ? [PortableRound(roundNumber: 1, seed: 1,
                                            attempts: attempts.map { PortableAttempt(playerID: $0, score: 1, isComplete: true) })] : [],
            currentTurnPlayerID: turn
        )
    }

    private func waiting(_ m: PortableAttackMatch, _ me: String) -> Bool {
        MessagesViewController.isWaitingForOpponent(in: m, localPlayerID: me)
    }

    // MARK: - isWaitingForOpponent

    func testNoCurrentRoundIsNotWaiting() {
        XCTAssertFalse(waiting(match(rounds: false), "p1"))
    }

    func testCompletedRoundShowsResultNotWaiting() {
        XCTAssertFalse(waiting(match(attempts: ["p1", "p2"]), "p1"))
    }

    func testAfterMyAttemptIAmWaiting() {
        XCTAssertTrue(waiting(match(attempts: ["p1"], turn: "p2"), "p1"))
    }

    func testAfterOpponentAttemptItIsMyTurn() {
        XCTAssertFalse(waiting(match(attempts: ["p2"], turn: "p2"), "p1"), "turn ID is stale; attempts decide")
    }

    func testJoiningPlayerTwoCanPlay() {
        XCTAssertFalse(waiting(match(p2: false, turn: "p1"), "newcomer"))
    }

    func testOutsiderIsNotBlocked() {
        XCTAssertFalse(waiting(match(turn: "p1"), "p3"))
    }

    func testEmptyRoundUsesTurnOwner() {
        XCTAssertFalse(waiting(match(turn: "p1"), "p1"))
        XCTAssertTrue(waiting(match(turn: "p1"), "p2"))
    }

    // MARK: - extractMatchFromURL (the path the shipped extension uses)

    private func messageURL(_ m: PortableAttackMatch, param: String = "d") -> URL {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "wiseflyer.app"
        c.path = "/match"
        c.queryItems = [URLQueryItem(name: param, value: m.encodeToURLString())]
        return c.url!
    }

    func testSentMessageURLRoundtrips() throws {
        let m = match(attempts: ["p1"])
        let decoded = try XCTUnwrap(MessagesViewController.extractMatchFromURL(messageURL(m)))
        XCTAssertEqual(decoded.matchID, m.matchID)
        XCTAssertEqual(decoded.rounds[0].attempts.map(\.playerID), ["p1"])
    }

    func testLegacyMatchParameterIsAccepted() {
        let m = match()
        XCTAssertEqual(MessagesViewController.extractMatchFromURL(messageURL(m, param: "match"))?.matchID, m.matchID)
    }

    func testURLWithoutPayloadIsRejected() {
        XCTAssertNil(MessagesViewController.extractMatchFromURL(URL(string: "https://wiseflyer.app/match")!))
        XCTAssertNil(MessagesViewController.extractMatchFromURL(URL(string: "https://wiseflyer.app/match?x=1")!))
        XCTAssertNil(MessagesViewController.extractMatchFromURL(URL(string: "https://wiseflyer.app/match?d=garbage")!))
    }

    /// The shipped extension reads messages through extractMatchFromURL, which
    /// calls PortableAttackMatch.decode directly — NOT the validated
    /// iMessageMatchProvider.extractMatch(from:) (dead code). A peer can send
    /// states the audit says are rejected.
    func testHostileStateFromPeerIsRejected() {
        var m = match(attempts: ["p2"])
        m.rounds[0].attempts[0].score = -40
        let decoded = MessagesViewController.extractMatchFromURL(messageURL(m))
        XCTExpectFailure("KNOWN GAP: MessagesViewController.extractMatchFromURL skips the post-decode validation (SECURITY_AUDIT #3)")
        XCTAssertNil(decoded)
    }
}
