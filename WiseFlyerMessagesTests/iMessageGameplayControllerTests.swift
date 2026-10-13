//
//  iMessageGameplayControllerTests.swift
//  WiseFlyerMessagesTests
//
//  iMessageGameplayController (the UIKit host), the SwiftUI screens it hosts
//  and the remaining iMessageGameViewModel paths: re-opened unsent turns,
//  round advancement, scene/audio delegate callbacks, throttled score saves.
//

import XCTest
import SwiftUI
import SpriteKit

final class iMessageGameplayControllerTests: XCTestCase {

    private var matchIDs: [String] = []

    override func tearDown() {
        let keys = UserDefaults.standard.dictionaryRepresentation().keys
        for id in matchIDs {
            for key in keys where key.contains(id) { UserDefaults.standard.removeObject(forKey: key) }
        }
        matchIDs = []
        super.tearDown()
    }

    // MARK: Fixtures

    private func ghost(_ score: Int) -> GhostReplayData {
        GhostReplayData(finalScore: score, deathTimestamp: 1.5,
                        snapshots: [GhostSnapshot(timestampMs: 0, yPosition: 100, didTap: true)])
    }

    private func attempt(_ id: String, _ score: Int, withGhost: Bool = true) -> PortableAttempt {
        PortableAttempt(playerID: id, score: score, ghostData: withGhost ? ghost(score) : nil, isComplete: true)
    }

    private func match(rounds: [PortableRound], current: Int = 1, p1Letters: Int = 0, p2Letters: Int = 0,
                       status: AttackMatchStatus = .active) -> PortableAttackMatch {
        let id = UUID().uuidString
        matchIDs.append(id)
        return PortableAttackMatch(
            matchID: id,
            currentRoundNumber: current,
            player1: PortablePlayer(playerID: "p1", displayName: "Ada", letters: Array(AttackLetter.sequence.prefix(p1Letters))),
            player2: PortablePlayer(playerID: "p2", displayName: "Bo", letters: Array(AttackLetter.sequence.prefix(p2Letters))),
            rounds: rounds,
            status: status,
            currentTurnPlayerID: "p1"
        )
    }

    private func round(_ n: Int, _ attempts: [PortableAttempt] = [], scoreToBeat: Int?? = nil) -> PortableRound {
        PortableRound(roundNumber: n, seed: UInt64(10 + n), attempts: attempts,
                      scoreToBeat: scoreToBeat ?? attempts.first?.score)
    }

    private func viewModel(_ m: PortableAttackMatch, me: String = "p1") -> (iMessageGameViewModel, iMessageMatchProvider) {
        let provider = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                             playerID: me, playerName: me == "p1" ? "Ada" : "Bo")
        return (iMessageGameViewModel(provider: provider), provider)
    }

    private func drainMain() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)
    }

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

    // MARK: - Controller (UIKit host)

    private func makeController(_ m: PortableAttackMatch, me: String = "p1",
                                onTurn: @escaping (PortableAttackMatch) -> Void = { _ in },
                                onClose: @escaping () -> Void = {})
        -> (iMessageGameplayController, iMessageMatchProvider) {
        let provider = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                             playerID: me, playerName: "Ada")
        let controller = iMessageGameplayController(provider: provider, onTurnComplete: onTurn, onClose: onClose)
        controller.loadViewIfNeeded()
        return (controller, provider)
    }

    func testControllerHostsTheGameAndWiresProviderCallbacks() throws {
        var sentTurns: [String] = []
        var finishedMatches: [String] = []
        let m = match(rounds: [round(1)])
        let (controller, provider) = makeController(m, onTurn: { sentTurns.append($0.matchID) })
        XCTAssertEqual(controller.children.count, 1, "SwiftUI game view is hosted")
        XCTAssertNotNil(controller.view.subviews.first)
        XCTAssertNotNil(peek(controller, "viewModel", as: iMessageGameViewModel.self))
        XCTAssertFalse(controller.isActivelyPlaying)

        provider.sendTurn()
        XCTAssertEqual(sentTurns, [m.matchID], "active turn goes through onTurnComplete")

        // A finished match is reported through the same sink.
        let finishing = match(rounds: [round(1, [attempt("p2", 1)])], p1Letters: 5)
        let (_, finishingProvider) = makeController(finishing, me: "p1", onTurn: { finishedMatches.append($0.matchID) })
        finishingProvider.recordAttemptLocally(score: 1, ghostData: ghost(1))   // tie: first player is p2 so p1 loses
        finishingProvider.sendTurn()
        XCTAssertEqual(finishedMatches, [finishing.matchID])
        XCTAssertEqual(finishingProvider.match.status, .completed)
    }

    func testControllerForwardsLifecycleCallsToTheViewModel() throws {
        let (controller, provider) = makeController(match(rounds: [round(1)]))
        let vm = try XCTUnwrap(peek(controller, "viewModel", as: iMessageGameViewModel.self))

        controller.pauseScene()
        XCTAssertTrue(vm.isScenePaused)
        XCTAssertTrue(vm.scene.isPaused)
        controller.resumeScene()
        XCTAssertFalse(vm.isScenePaused)
        XCTAssertFalse(vm.scene.isPaused)

        controller.pauseScene()
        controller.restartSceneIfNeeded()
        XCTAssertFalse(vm.isScenePaused, "restart always unpauses")

        // saveStateOnDismiss: a live score is persisted for the next session.
        vm.attackScoreChanged(score: 5)
        controller.saveStateOnDismiss()
        XCTAssertTrue(provider.hasPendingAttempt())

        // abandonAttempt after the bird is gone is a no-op (score locked in).
        controller.abandonAttempt()
    }

    func testAbandoningMidFlightThroughTheControllerSavesNothing() throws {
        let (controller, provider) = makeController(match(rounds: [round(1)]))
        let vm = try XCTUnwrap(peek(controller, "viewModel", as: iMessageGameViewModel.self))
        startPlaying(vm)
        controller.abandonAttempt()
        controller.saveStateOnDismiss()
        XCTAssertFalse(provider.hasPendingAttempt())
        XCTAssertTrue(provider.match.rounds[0].attempts.isEmpty)
    }

    func testControllerIsActivelyPlayingOnlyWhileTheBirdFlies() throws {
        let (controller, _) = makeController(match(rounds: [round(1)]))
        let vm = try XCTUnwrap(peek(controller, "viewModel", as: iMessageGameViewModel.self))
        startPlaying(vm)
        XCTAssertFalse(controller.isActivelyPlaying, "the view model hasn't been told play began")
        vm.isPlaying = true
        XCTAssertTrue(controller.isActivelyPlaying)
        vm.showResult = true
        XCTAssertFalse(controller.isActivelyPlaying, "result screen is not play")
    }

    func testControllerCloseHandlerIsTheOneItWasGiven() throws {
        var closed = 0
        let (controller, _) = makeController(match(rounds: [round(1)]), onClose: { closed += 1 })
        let onClose: (() -> Void) = try XCTUnwrap(peek(controller, "onClose"))
        onClose()
        XCTAssertEqual(closed, 1)
    }

    func testControllerWithoutAMessagesHostIgnoresGameplayNotifications() throws {
        let (controller, _) = makeController(match(rounds: [round(1)]))
        withExtendedLifetime(controller) {
            NotificationCenter.default.post(name: .gameplayStarted, object: nil)
            NotificationCenter.default.post(name: .gameplayEnded, object: nil)
        }
        XCTAssertNil(controller.parent)
    }

    // MARK: - SwiftUI screens

    private func renderedPNG<V: View>(_ view: V) throws -> Data {
        try MainActor.assumeIsolated {
            let renderer = ImageRenderer(content: view.frame(width: 375, height: 667))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.uiImage, "view rendered")
            XCTAssertGreaterThan(image.size.width, 0)
            return try XCTUnwrap(image.pngData())
        }
    }

    func testRoundResultOverlayReflectsTheRoundOutcome() throws {
        let (vm, _) = viewModel(match(rounds: [round(1)]))
        vm.player1Name = "YOU"
        vm.player2Name = "THEM"
        vm.updatedPlayer1Letters = ["A"]
        vm.finalScore = 12
        vm.completedRoundNumber = 2

        vm.isWaitingForOpponent = true
        let waiting = try renderedPNG(iMessageRoundResultOverlay(viewModel: vm))

        vm.isWaitingForOpponent = false
        vm.roundWasTie = true
        let tie = try renderedPNG(iMessageRoundResultOverlay(viewModel: vm))

        vm.roundWasTie = false
        vm.youWonRound = true
        vm.letterGained = "T"
        vm.youGotLetter = false
        let won = try renderedPNG(iMessageRoundResultOverlay(viewModel: vm))

        vm.youWonRound = false
        vm.youGotLetter = true
        vm.mustPlayNextRound = true
        let lost = try renderedPNG(iMessageRoundResultOverlay(viewModel: vm))

        XCTAssertEqual(Set([waiting, tie, won, lost]).count, 4, "each outcome renders its own screen")
    }

    func testGameViewRendersEveryPhase() throws {
        let m = match(rounds: [round(1, [attempt("p2", 6)])])
        let (vm, _) = viewModel(m)
        var closed = 0
        func host() -> UIHostingController<iMessageGameView> {
            let h = UIHostingController(rootView: iMessageGameView(viewModel: vm, onClose: { closed += 1 }))
            h.view.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
            h.view.layoutIfNeeded()
            return h
        }

        // Get Ready
        let ready = host()
        XCTAssertEqual(ready.view.bounds.size, CGSize(width: 375, height: 667))

        // In-game
        vm.isPlaying = true
        _ = host()
        vm.scoreToBeat = nil
        _ = host()

        // Round result
        vm.isPlaying = false
        vm.showResult = true
        _ = host()

        // Match won / lost
        vm.roundResult = AttackRoundResult(yourScore: 3, opponentScore: 2, opponentName: "THEM", youWonRound: true,
                                           isTie: false, letterGained: "T", youGotLetter: false, isMatchOver: true,
                                           youWonMatch: true, isWaitingForOpponent: false)
        vm.isMatchOver = true
        vm.youWonMatch = true
        _ = host()
        vm.youWonMatch = false
        _ = host()
        vm.isViewingReceivedResult = true
        _ = host()
        XCTAssertEqual(closed, 0, "rendering never presses buttons")
    }

    // MARK: - Re-opened unsent turns (startGame)

    func testReopeningMyUnsentFirstTurnOffersToSendIt() {
        var m = match(rounds: [round(1, [attempt("p1", 8)])])
        m.rounds[0].scoreToBeat = 8
        let (vm, provider) = viewModel(m)
        provider.savePendingAttempt(score: 8, ghostData: ghost(8))
        vm.startGame()
        XCTAssertTrue(vm.showResult)
        XCTAssertTrue(vm.isWaitingForOpponent, "Send Turn state")
        XCTAssertEqual(vm.finalScore, 8)
        XCTAssertNil(vm.scoreToBeat)
        XCTAssertEqual(vm.completedRoundNumber, 1)
    }

    func testReopeningAConsecutiveTurnShowsThePreviousRoundResult() {
        // I lost round 1 (2 vs 6), already played round 2 as the new first player, and haven't sent.
        let m = match(rounds: [round(1, [attempt("p2", 6), attempt("p1", 2)]), round(2)],
                      current: 2, p1Letters: 1)
        let (vm, provider) = viewModel(m)
        provider.savePendingAttempt(score: 2, ghostData: ghost(2))
        vm.startGame()

        XCTAssertTrue(vm.showResult)
        XCTAssertEqual(vm.completedRoundNumber, 1)
        XCTAssertEqual(vm.currentRoundNumber, 1)
        XCTAssertEqual(vm.finalScore, 2)
        XCTAssertEqual(vm.scoreToBeat, 6)
        XCTAssertTrue(vm.youGotLetter)
        XCTAssertFalse(vm.youWonRound)
        XCTAssertTrue(vm.mustPlayNextRound)
    }

    func testReopeningACompletedMatchWithAnUnsentResultIsNotViewOnly() {
        var m = match(rounds: [round(1, [attempt("p2", 1), attempt("p1", 2)])], p2Letters: 6)
        m.status = .completed
        let (vm, provider) = viewModel(m)
        provider.savePendingMatchResult()
        vm.startGame()
        XCTAssertFalse(vm.isViewingReceivedResult, "this result still has to be sent")
        XCTAssertTrue(vm.showResult)
        XCTAssertTrue(vm.isMatchOver)
    }

    func testStartGameIgnoresAnInvalidSceneSizeAndCanBeRetried() throws {
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p2", 4)])]))
        vm.scene.size = .zero
        vm.startGame()
        XCTAssertEqual(peek(vm, "isStartingGame", as: Bool.self), false, "not stuck 'starting'")
        XCTAssertFalse(vm.showResult)
        XCTAssertEqual(vm.scoreToBeat, 4)
    }

    func testStartGameSchedulesTheSceneUnlessPaused() throws {
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p2", 4)])]))
        vm.startGame()
        XCTAssertEqual(peek(vm, "isStartingGame", as: Bool.self), true)
        vm.startGame()    // re-entrant call is ignored
        XCTAssertEqual(peek(vm, "isStartingGame", as: Bool.self), true)

        vm.pauseForTransition()    // cancels the pending scene setup
        XCTAssertTrue(vm.isScenePaused)
        XCTAssertTrue(vm.scene.isPaused)
        vm.resumeRendering()
        XCTAssertFalse(vm.isScenePaused)
        XCTAssertFalse(vm.scene.isPaused)
    }

    func testStartGameEventuallyReadiesTheScene() throws {
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p2", 4)])]))
        vm.startGame()
        let ready = expectation(for: NSPredicate { _, _ in
            peek(vm, "isSceneReady", as: Bool.self) == true && peek(vm, "isStartingGame", as: Bool.self) == false
        }, evaluatedWith: NSObject())
        wait(for: [ready], timeout: 20)
        vm.stopMusic()
    }

    func testPausedSceneNeverStartsOnItsOwn() throws {
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p2", 4)])]))
        vm.pauseForTransition()
        vm.startGame()   // work item runs, sees the pause, backs out
        let backedOut = expectation(for: NSPredicate { _, _ in
            peek(vm, "isStartingGame", as: Bool.self) == false
        }, evaluatedWith: NSObject())
        wait(for: [backedOut], timeout: 20)
        XCTAssertEqual(peek(vm, "isSceneReady", as: Bool.self), false)
    }

    // MARK: - Round result variants

    func testWithoutAScoreToBeatTheArrayOrderDecidesWhoPlayedFirst() {
        // I (p1) played first with 7; p2 answered 3 → I won.
        let (first, _) = viewModel(match(rounds: [round(1, [attempt("p1", 7), attempt("p2", 3)], scoreToBeat: .some(nil))]))
        first.startGame()
        XCTAssertTrue(first.youWonRound)
        XCTAssertFalse(first.youGotLetter)

        // p1 played first with 5; I (p2) answered 9 → I won.
        let (second, _) = viewModel(match(rounds: [round(1, [attempt("p1", 5), attempt("p2", 9)], scoreToBeat: .some(nil))]), me: "p2")
        second.startGame()
        XCTAssertTrue(second.youWonRound)
        XCTAssertTrue(second.roundResult?.youWonRound ?? false)
        XCTAssertEqual(second.roundResult?.opponentScore, 5)
    }

    func testTwoAttemptsFromTheSamePlayerProduceNoResult() {
        // A hostile/corrupt payload: both attempts are mine. Never crash, never invent a result.
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p1", 3), attempt("p1", 4)])]))
        vm.attackRoundComplete(score: 9, ghostData: ghost(9))
        drainMain()
        XCTAssertNil(vm.roundResult)
        XCTAssertTrue(vm.showResult)
        XCTAssertFalse(vm.isPlaying)
    }

    func testRoundCompleteForAMissingRoundDoesNotShowAResult() {
        let (vm, provider) = viewModel(match(rounds: [round(1)], current: 3))
        vm.isPlaying = true
        vm.attackRoundComplete(score: 4, ghostData: ghost(4))
        drainMain()
        XCTAssertEqual(vm.finalScore, 4)
        XCTAssertFalse(vm.showResult)
        XCTAssertFalse(vm.isPlaying, "reset so the player is not stuck mid-round")
        XCTAssertTrue(provider.match.rounds[0].attempts.isEmpty)
    }

    func testRejectedAttemptDoesNotShowAResult() {
        let (vm, _) = viewModel(match(rounds: [round(1)]))
        vm.isPlaying = true
        vm.attackRoundComplete(score: 20_000, ghostData: ghost(20_000))
        drainMain()
        XCTAssertFalse(vm.showResult)
        XCTAssertFalse(vm.isPlaying)
    }

    // MARK: - Next round

    func testPlayNextRoundMovesToTheExistingNextRound() {
        let m = match(rounds: [round(1, [attempt("p2", 6), attempt("p1", 2)]), round(2)], p1Letters: 1)
        let (vm, provider) = viewModel(m)
        vm.startGame()
        XCTAssertEqual(vm.completedRoundNumber, 1)
        XCTAssertTrue(vm.mustPlayNextRound)

        vm.playNextRound()
        drainMain()

        XCTAssertEqual(provider.match.currentRoundNumber, 2)
        XCTAssertEqual(vm.currentRoundNumber, 2)
        XCTAssertFalse(vm.showResult)
        XCTAssertFalse(vm.mustPlayNextRound)
        XCTAssertNil(vm.scoreToBeat, "I set the bar in the new round")
        XCTAssertEqual(vm.player1Letters, ["A"])
    }

    func testPlayNextRoundCreatesTheRoundWhenItDoesNotExistYet() {
        let m = match(rounds: [round(1, [attempt("p2", 6), attempt("p1", 2)])])
        let (vm, provider) = viewModel(m)
        vm.startGame()
        XCTAssertEqual(provider.match.rounds.count, 1)

        vm.playNextRound()
        drainMain()

        XCTAssertEqual(provider.match.rounds.count, 2)
        XCTAssertEqual(provider.match.currentRoundNumber, 2)
        XCTAssertEqual(provider.match.player1.letters, [.A1], "the loser's letter is assigned exactly once")
        XCTAssertEqual(vm.player1Letters, ["A"])
        XCTAssertEqual(vm.currentRoundNumber, 2)
    }

    // MARK: - Scene & audio delegate callbacks

    func testSceneDelegateCallbacksDriveThePlayingStateAndNotifications() {
        let (vm, _) = viewModel(match(rounds: [round(1)]))
        drainMain()   // let callbacks queued by earlier tests' scenes land before observing
        var posted: [Notification.Name] = []
        let tokens = [Notification.Name.gameplayStarted, .gameplayEnded].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { posted.append($0.name) }
        }
        defer { tokens.forEach(NotificationCenter.default.removeObserver) }

        vm.eventPlay()
        drainMain()
        XCTAssertTrue(vm.isPlaying)
        XCTAssertTrue(posted.contains(.gameplayStarted), "sheet gestures are disabled when play begins")
        XCTAssertFalse(posted.contains(.gameplayEnded))

        vm.eventBirdDeath()
        drainMain()
        XCTAssertTrue(posted.contains(.gameplayEnded), "and restored when the bird dies")

        vm.eventStart()
        drainMain()
        XCTAssertFalse(vm.isPlaying)

        vm.eventGameOver(score: 12)   // no global leaderboard in iMessage
        XCTAssertFalse(vm.showResult)
        XCTAssertEqual(vm.rankingsView().allTargets.count, 0)
        vm.stopMusic()
    }

    func testStartAndStopMusicAreSafe() {
        let (vm, _) = viewModel(match(rounds: [round(1)]))
        vm.startMusic()
        vm.stopMusic()
        vm.stopMusic()
    }

    // MARK: - Dismiss persistence

    func testScoreChangesAreHeldInMemoryUntilDismiss() {
        let (vm, provider) = viewModel(match(rounds: [round(1)]))
        vm.attackScoreChanged(score: 2)
        vm.attackScoreChanged(score: 5)
        XCTAssertFalse(provider.hasPendingAttempt(), "no disk writes while the bird is flying")

        vm.saveStateOnDismiss()
        XCTAssertTrue(provider.hasPendingAttempt(), "dismiss flushes the latest score")
        let saved = UserDefaults.standard.dictionary(forKey: "PendingAttempt_\(provider.match.matchID)_\(provider.match.currentRoundNumber)")
        XCTAssertEqual(saved?["score"] as? Int, 5)
    }

    func testDismissAfterBirdDiedWithRecordedAttemptReSavesItWithTheGhost() {
        let (vm, provider) = viewModel(match(rounds: [round(1)]))
        startPlaying(vm)
        vm.scene.didBegin(SKPhysicsContact())     // bird dies
        provider.recordAttemptLocally(score: 4, ghostData: ghost(4))
        vm.saveStateOnDismiss()
        XCTAssertTrue(provider.hasPendingAttempt())
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(provider.match.matchID)"))
    }

    func testDismissWithARecordedAttemptAndGhostPersistsBoth() {
        let (vm, provider) = viewModel(match(rounds: [round(1)]))
        provider.recordAttemptLocally(score: 5, ghostData: ghost(5))
        vm.saveStateOnDismiss()
        XCTAssertTrue(provider.hasPendingAttempt())
    }

    func testViewModelPublishesTheInitialMatchState() {
        let (vm, _) = viewModel(match(rounds: [round(1, [attempt("p2", 6)])], p1Letters: 2, p2Letters: 1))
        XCTAssertEqual(vm.player1Letters, ["A", "T"])
        XCTAssertEqual(vm.player2Letters, ["A"])
        XCTAssertEqual(vm.updatedPlayer1Letters, ["A", "T"])
        XCTAssertTrue(vm.isPlayer1)
        XCTAssertEqual(vm.player1Name, String(localized: "YOU"))
        XCTAssertEqual(vm.player2Name, String(localized: "THEM"))
        XCTAssertEqual(vm.scoreToBeat, 6)
    }
}
