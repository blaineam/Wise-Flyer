//
//  MessagesViewControllerTests.swift
//  WiseFlyerMessagesTests
//
//  MessagesViewController (the iMessage extension's root controller) driven
//  through its real lifecycle callbacks. MSConversation has no unavailable
//  initialiser, so a subclass (FakeConversation) stands in for the live one:
//  it serves a selected message and records inserted ones. The controller
//  subclass only overrides the system-owned reads/requests (activeConversation,
//  presentationStyle, requestPresentationStyle). Private state is read with
//  Mirror, so no production visibility changes were needed.
//

import XCTest
import Messages
import UIKit

// MARK: - Fakes

final class FakeConversation: MSConversation {
    var selected: MSMessage?
    var insertError: Error?
    private(set) var inserted: [MSMessage] = []

    override var selectedMessage: MSMessage? { selected }

    override func insert(_ message: MSMessage, completionHandler: ((Error?) -> Void)? = nil) {
        inserted.append(message)
        completionHandler?(insertError)
    }
}

final class TestMessagesViewController: MessagesViewController {
    var fakeConversation: MSConversation?
    var style: MSMessagesAppPresentationStyle = .compact
    private(set) var requestedStyles: [MSMessagesAppPresentationStyle] = []

    override var activeConversation: MSConversation? { fakeConversation }
    override var presentationStyle: MSMessagesAppPresentationStyle { style }

    override func requestPresentationStyle(_ presentationStyle: MSMessagesAppPresentationStyle) {
        requestedStyles.append(presentationStyle)
    }
}

/// Reads a (possibly private) stored property by label, walking superclasses.
func peek<T>(_ object: AnyObject, _ label: String, as type: T.Type = T.self) -> T? {
    var mirror: Mirror? = Mirror(reflecting: object)
    while let m = mirror {
        if let child = m.children.first(where: { $0.label == label }) {
            return child.value as? T
        }
        mirror = m.superclassMirror
    }
    return nil
}

private struct TestError: Error {}

// MARK: - Tests

final class MessagesViewControllerLifecycleTests: XCTestCase {

    private var matchIDs: [String] = []
    private let me = iMessageMatchProvider.generatePlayerID()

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

    /// Round 1 of a match between `p1` and `p2`. `attempts` are (playerID, score) in play order.
    private func makeMatch(p1: String, p2: String?, attempts: [(String, Int)] = [], turn: String? = nil,
                           p1Letters: Int = 0, p2Letters: Int = 0,
                           status: AttackMatchStatus = .active) -> PortableAttackMatch {
        let id = UUID().uuidString
        matchIDs.append(id)
        return PortableAttackMatch(
            matchID: id,
            currentRoundNumber: 1,
            player1: PortablePlayer(playerID: p1, displayName: "Ada", letters: Array(AttackLetter.sequence.prefix(p1Letters))),
            player2: p2.map { PortablePlayer(playerID: $0, displayName: "Bo", letters: Array(AttackLetter.sequence.prefix(p2Letters))) },
            rounds: [PortableRound(roundNumber: 1, seed: 3,
                                   attempts: attempts.map { PortableAttempt(playerID: $0.0, score: $0.1, ghostData: ghost($0.1), isComplete: true) },
                                   scoreToBeat: attempts.first?.1)],
            status: status,
            currentTurnPlayerID: turn ?? p1
        )
    }

    private func message(for match: PortableAttackMatch) -> MSMessage {
        var c = URLComponents()
        c.scheme = "https"
        c.host = "wiseflyer.app"
        c.path = "/match"
        c.queryItems = [URLQueryItem(name: "d", value: match.encodeToURLString())]
        let m = MSMessage()
        m.url = c.url
        return m
    }

    private func decodeSent(_ message: MSMessage?) -> PortableAttackMatch? {
        message?.url.flatMap { MessagesViewController.extractMatchFromURL($0) }
    }

    /// A controller wired to a fake conversation that has `match` selected.
    private func makeController(selecting match: PortableAttackMatch?, style: MSMessagesAppPresentationStyle)
        -> (TestMessagesViewController, FakeConversation) {
        let conversation = FakeConversation()
        conversation.selected = match.map { message(for: $0) }
        let vc = TestMessagesViewController()
        vc.style = style
        vc.fakeConversation = conversation
        vc.loadViewIfNeeded()
        return (vc, conversation)
    }

    private func texts(in view: UIView) -> [String] {
        var found: [String] = []
        if let label = view as? UILabel, let t = label.text { found.append(t) }
        if let button = view as? UIButton, let t = button.title(for: .normal) { found.append(t) }
        for sub in view.subviews { found.append(contentsOf: texts(in: sub)) }
        return found
    }

    private func gameplayChild(of vc: UIViewController) -> iMessageGameplayController? {
        vc.children.compactMap { $0 as? iMessageGameplayController }.first
    }

    private func provider(of vc: MessagesViewController) -> iMessageMatchProvider? {
        peek(vc, "matchProvider")
    }

    private func viewModel(of vc: MessagesViewController) -> iMessageGameViewModel? {
        gameplayChild(of: vc).flatMap { peek($0, "viewModel") }
    }

    private func drainMain() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)
    }

    private func hasTapGesture(_ vc: UIViewController) -> Bool {
        vc.view.gestureRecognizers?.contains { $0 is UITapGestureRecognizer } ?? false
    }

    // MARK: - View setup

    func testRoundedFontKeepsTheSize() {
        XCTAssertEqual(UIFont.systemFont(ofSize: 21, weight: .black).rounded().pointSize, 21)
    }

    func testViewDidLoadShowsTheChallengeScreen() {
        let vc = TestMessagesViewController()
        vc.loadViewIfNeeded()
        let shown = texts(in: vc.view)
        XCTAssertTrue(shown.contains("ATTACK"))
        XCTAssertTrue(shown.contains("WISE FLYER"))
        XCTAssertTrue(shown.contains("Send Challenge"))
    }

    func testNoSelectedMessageFallsBackToTheChallengeScreen() {
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertTrue(texts(in: vc.view).contains("Send Challenge"))
        XCTAssertNil(provider(of: vc))
    }

    func testMessageWithoutMatchPayloadFallsBackToTheChallengeScreen() {
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        let junk = MSMessage()
        junk.url = URL(string: "https://wiseflyer.app/match?d=garbage")
        conversation.selected = junk
        vc.willBecomeActive(with: conversation)
        XCTAssertTrue(texts(in: vc.view).contains("Send Challenge"))
        XCTAssertNil(provider(of: vc))
    }

    // MARK: - willBecomeActive

    func testCompactOnMyTurnPromptsToTapToPlay() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)

        let shown = texts(in: vc.view)
        XCTAssertTrue(shown.contains(String(localized: "TAP TO PLAY")))
        XCTAssertTrue(hasTapGesture(vc), "tapping the card asks to expand")
        XCTAssertNil(gameplayChild(of: vc), "nothing heavy is loaded while compact")
        let p = try XCTUnwrap(provider(of: vc))
        XCTAssertEqual(p.match.matchID, m.matchID)
        XCTAssertEqual(p.localPlayerID, me)
    }

    func testCompactAfterIPlayedShowsWaitingForOpponent() {
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "WAITING FOR OPPONENT")))
        XCTAssertFalse(hasTapGesture(vc), "nothing to expand into while waiting")
    }

    func testTappingTheLoadingCardRequestsExpansion() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.perform(NSSelectorFromString("loadingViewTapped"))
        XCTAssertEqual(vc.requestedStyles, [.expanded])
    }

    func testExpandedOnMyTurnPresentsGameplay() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)

        let controller = try XCTUnwrap(gameplayChild(of: vc))
        XCTAssertTrue(controller.view.isDescendant(of: vc.view), "gameplay fills the extension")
        XCTAssertEqual(peek(vc, "isGameplayPresented", as: Bool.self), true)
        XCTAssertEqual(viewModel(of: vc)?.scoreToBeat, 4)
    }

    func testExpandedAfterIPlayedShowsWaitingNotGameplay() {
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        XCTAssertNil(gameplayChild(of: vc))
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "WAITING FOR OPPONENT")))
    }

    func testExpandedWithUnsentAttemptPresentsGameplayToSendIt() throws {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        // A previous session finished a round but the message was never sent.
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 6, ghostData: ghost(6))

        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)

        let p = try XCTUnwrap(provider(of: vc))
        XCTAssertEqual(p.match.rounds[0].attempts.map(\.score), [6], "pending attempt is re-recorded")
        XCTAssertNotNil(gameplayChild(of: vc), "shown even though I am technically waiting")
        // The re-opened controller shows the unsent result with Send Turn.
        let vm = try XCTUnwrap(viewModel(of: vc))
        vm.startGame()
        XCTAssertTrue(vm.showResult)
        XCTAssertTrue(vm.isWaitingForOpponent)
        XCTAssertEqual(vm.finalScore, 6)
    }

    func testCompactWithUnsentAttemptPromptsToTapToPlay() {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 6, ghostData: ghost(6))

        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")),
                      "unsent turn: prompt the player to expand and send")
    }

    func testJoiningAnOpenChallengeMakesMePlayerTwo() throws {
        let m = makeMatch(p1: "opp", p2: nil, turn: "opp")
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        let p = try XCTUnwrap(provider(of: vc))
        XCTAssertEqual(p.match.player2?.playerID, me)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")))
    }

    func testSavedStateNewerThanTheMessageIsRestored() throws {
        // I played consecutive turns, dismissed, and the URL in the old bubble is stale.
        let url = makeMatch(p1: me, p2: "opp", turn: me)
        var newer = url
        newer.rounds[0].attempts = [PortableAttempt(playerID: me, score: 5, ghostData: ghost(5), isComplete: true)]
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: newer,
                                            playerID: me, playerName: "Ada")
        earlier.saveMatchState()

        let (vc, conversation) = makeController(selecting: url, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertEqual(try XCTUnwrap(provider(of: vc)).match.rounds[0].attempts.map(\.score), [5])
    }

    func testPendingMatchResultForTheSameMatchWinsOverTheMessage() throws {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()

        // The bubble in the thread still shows the last live state.
        var stale = finished
        stale.status = .active
        stale.rounds[0].attempts = [PortableAttempt(playerID: "opp", score: 1, ghostData: ghost(1), isComplete: true)]
        stale.player1.letters = Array(AttackLetter.sequence.prefix(5))

        let (vc, conversation) = makeController(selecting: stale, style: .expanded)
        vc.willBecomeActive(with: conversation)

        let p = try XCTUnwrap(provider(of: vc))
        XCTAssertEqual(p.match.status, .completed, "the unsent result is shown so it can be re-sent")
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testPendingResultStoredUnderAnotherMatchIsDiscarded() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let other = makeMatch(p1: "x", p2: "y", status: .completed)
        // Corrupt/foreign data under this match's key.
        UserDefaults.standard.set(other.encodeToURLString(), forKey: "PendingMatchResult_\(m.matchID)")

        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)

        XCTAssertNil(UserDefaults.standard.string(forKey: "PendingMatchResult_\(m.matchID)"),
                     "the conversation moved on: the stale pending result is dropped")
        XCTAssertEqual(provider(of: vc)?.match.matchID, m.matchID, "the URL state is used")
    }

    // MARK: - viewDidAppear fallback

    func testViewDidAppearExpandedPresentsGameplayWhenItIsMyTurn() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertNil(gameplayChild(of: vc))

        vc.style = .expanded     // didTransition never fired
        vc.viewDidAppear(false)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testViewDidAppearDoesNotPresentWhileWaiting() {
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.viewDidAppear(false)
        XCTAssertNil(gameplayChild(of: vc))
    }

    func testViewDidAppearPresentsForUnsentAttemptEvenWhileWaiting() {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 3, ghostData: ghost(3))
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.viewDidAppear(false)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testViewDidAppearWithoutAMatchDoesNothing() {
        let (vc, _) = makeController(selecting: nil, style: .expanded)
        vc.viewDidAppear(false)
        XCTAssertNil(gameplayChild(of: vc))
    }

    // MARK: - Transitions

    func testExpandingOnMyTurnPresentsGameplay() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.didTransition(to: .expanded)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testExpandingAfterIPlayedShowsWaiting() {
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.didTransition(to: .expanded)
        XCTAssertNil(gameplayChild(of: vc))
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "WAITING FOR OPPONENT")))
    }

    func testExpandingWithUnsentAttemptPresentsGameplay() {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 3, ghostData: ghost(3))
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.didTransition(to: .expanded)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testExpandingWithUnsentMatchResultPresentsGameplay() {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        let (vc, conversation) = makeController(selecting: finished, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.style = .expanded
        vc.didTransition(to: .expanded)
        XCTAssertNotNil(gameplayChild(of: vc), "the result screen is shown so the player can send it")
    }

    func testTransitionWithoutAnActiveConversationIsIgnored() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        vc.fakeConversation = nil
        vc.style = .expanded
        vc.didTransition(to: .expanded)
        XCTAssertNil(gameplayChild(of: vc))
    }

    func testCollapsingSavesTheMidFlightScore() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))
        vm.scene.size = CGSize(width: 375, height: 667)
        vm.scene.setupForChallenge(seed: 3, opponentReplay: nil, scoreToBeat: 4)
        vm.scene.startGame()
        vm.scene.bird?.startPlaying()
        let t = CACurrentMediaTime()
        vm.scene.update(t)
        vm.scene.update(t + 0.1)
        vm.scene.score = 3
        XCTAssertTrue(vm.scene.isActivelyPlaying, "precondition: mid-round")

        vc.didTransition(to: .compact)
        XCTAssertEqual(try XCTUnwrap(provider(of: vc)).match.rounds[0].attempts.last?.score, 3)
    }

    func testWillTransitionToCompactWhileGameplayIsVisibleAsksToStayExpanded() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        XCTAssertNotNil(gameplayChild(of: vc))

        vc.willTransition(to: .compact)
        drainMain()
        XCTAssertEqual(vc.requestedStyles, [.expanded], "collapsing under the SpriteKit view can crash")
    }

    func testWillTransitionToExpandedPausesTheScene() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))
        vc.willTransition(to: .expanded)
        XCTAssertTrue(vm.isScenePaused)
        XCTAssertTrue(vm.scene.isPaused)
        XCTAssertTrue(vc.requestedStyles.isEmpty)
    }

    func testWillTransitionWithoutGameplayIsHarmless() {
        let (vc, _) = makeController(selecting: nil, style: .compact)
        vc.willTransition(to: .compact)
        vc.willTransition(to: .expanded)
        XCTAssertTrue(vc.requestedStyles.isEmpty)
    }

    func testExpandingRestartsAnInterruptedScene() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))
        vm.isPlaying = true
        vc.willTransition(to: .expanded)          // pauses + marks interrupted
        vc.didTransition(to: .expanded)           // restartSceneIfNeeded
        XCTAssertFalse(vm.isScenePaused)
        XCTAssertFalse(vm.scene.isPaused)
        XCTAssertFalse(vm.isPlaying, "a collapse mid-flight restarts the round")
    }

    // MARK: - Dismiss / select

    func testResigningActiveSavesTheMidFlightScore() throws {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let p = try XCTUnwrap(provider(of: vc))
        p.recordAttemptLocally(score: 7, ghostData: ghost(7))   // bird already died, not yet sent

        vc.willResignActive(with: conversation)
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(m.matchID)"),
                        "dismissing keeps the unsent attempt recoverable")
        XCTAssertTrue(p.hasPendingAttempt())
    }

    func testResigningActiveWithoutGameplayIsHarmless() {
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        vc.willResignActive(with: conversation)
        XCTAssertNil(provider(of: vc))
    }

    func testSelectingAMessageReloadsTheMatchInCompact() throws {
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        vc.didSelect(message(for: m), conversation: conversation)
        XCTAssertEqual(provider(of: vc)?.match.matchID, m.matchID)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")))
    }

    func testSelectingAMessageWhereIAlreadyPlayedShowsWaitingInCompact() {
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        vc.didSelect(message(for: m), conversation: conversation)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "WAITING FOR OPPONENT")))
    }

    func testSelectingAnUnsentCompletedResultInCompactPromptsToPlay() {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        let (vc, conversation) = makeController(selecting: nil, style: .compact)
        vc.didSelect(message(for: finished), conversation: conversation)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")))
    }

    func testSelectingAMessageWhileExpandedReplacesTheGameplayController() throws {
        let first = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: first, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let oldController = try XCTUnwrap(gameplayChild(of: vc))

        let second = makeMatch(p1: "opp", p2: me, attempts: [("opp", 9)], turn: me)
        vc.didSelect(message(for: second), conversation: conversation)

        let newController = try XCTUnwrap(gameplayChild(of: vc))
        XCTAssertFalse(newController === oldController)
        XCTAssertNil(oldController.parent)
        XCTAssertEqual(viewModel(of: vc)?.scoreToBeat, 9)
        XCTAssertEqual(vc.children.count, 1)
    }

    func testSelectingAMessageWhileExpandedAfterIPlayedShowsWaiting() {
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        let m = makeMatch(p1: me, p2: "opp", attempts: [(me, 4)], turn: "opp")
        vc.didSelect(message(for: m), conversation: conversation)
        XCTAssertNil(gameplayChild(of: vc))
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "WAITING FOR OPPONENT")))
    }

    func testSelectingAMessageWhileExpandedWithUnsentAttemptPresentsGameplay() {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 3, ghostData: ghost(3))
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        vc.didSelect(message(for: m), conversation: conversation)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testSelectingAnUnsentCompletedResultWhileExpandedPresentsGameplay() {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        vc.didSelect(message(for: finished), conversation: conversation)
        XCTAssertNotNil(gameplayChild(of: vc))
    }

    func testSelectingAMessageWithoutAPayloadChangesNothing() {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let before = gameplayChild(of: vc)
        let junk = MSMessage()
        junk.url = URL(string: "https://wiseflyer.app/match")
        vc.didSelect(junk, conversation: conversation)
        XCTAssertTrue(gameplayChild(of: vc) === before)
        vc.didSelect(MSMessage(), conversation: conversation)   // no URL at all
        XCTAssertTrue(gameplayChild(of: vc) === before)
    }

    // MARK: - Sending

    func testSendingAChallengeInsertsAMessageAndCollapses() throws {
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        vc.perform(NSSelectorFromString("sendChallengeTapped"))

        let sent = try XCTUnwrap(conversation.inserted.first)
        XCTAssertEqual(conversation.inserted.count, 1)
        XCTAssertEqual(sent.url?.host, "wiseflyer.app")
        XCTAssertEqual(sent.url?.path, "/match")
        let challenge = try XCTUnwrap(decodeSent(sent))
        XCTAssertEqual(challenge.player1.playerID, me)
        XCTAssertNil(challenge.player2, "an open challenge: the opponent joins when they tap it")
        XCTAssertEqual(challenge.status, .active)
        let layout = try XCTUnwrap(sent.layout as? MSMessageTemplateLayout)
        XCTAssertEqual(layout.caption, String(localized: "Wise Flyer Attack!"))
        XCTAssertEqual(layout.subcaption, String(localized: "Tap to play"))
        XCTAssertEqual(provider(of: vc)?.match.matchID, challenge.matchID)

        drainMain()
        XCTAssertEqual(vc.requestedStyles, [.compact], "collapse so the player sees the bubble to send")
        matchIDs.append(challenge.matchID)
    }

    func testTheChallengeButtonSendsAChallenge() {
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        let button = vc.view.subviews.compactMap { $0 as? UIButton }.first
        XCTAssertNotNil(button)
        button?.sendActions(for: .touchUpInside)
        XCTAssertEqual(conversation.inserted.count, 1)
        if let id = decodeSent(conversation.inserted.first)?.matchID { matchIDs.append(id) }
    }

    func testFailedChallengeInsertDoesNotCollapse() {
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        conversation.insertError = TestError()
        vc.perform(NSSelectorFromString("sendChallengeTapped"))
        drainMain()
        XCTAssertEqual(conversation.inserted.count, 1)
        XCTAssertTrue(vc.requestedStyles.isEmpty)
        if let id = decodeSent(conversation.inserted.first)?.matchID { matchIDs.append(id) }
    }

    func testChallengeWithoutAConversationDoesNothing() {
        let (vc, conversation) = makeController(selecting: nil, style: .expanded)
        vc.fakeConversation = nil
        vc.perform(NSSelectorFromString("sendChallengeTapped"))
        drainMain()
        XCTAssertTrue(conversation.inserted.isEmpty)
        XCTAssertNil(provider(of: vc))
    }

    func testStartingANewChallengeClearsTheOldMatchsPendingResult() {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        let (vc, conversation) = makeController(selecting: finished, style: .compact)
        vc.willBecomeActive(with: conversation)
        XCTAssertTrue(provider(of: vc)?.hasPendingMatchResult() ?? false, "precondition")

        vc.perform(NSSelectorFromString("sendChallengeTapped"))
        XCTAssertNil(UserDefaults.standard.string(forKey: "PendingMatchResult_\(finished.matchID)"))
        if let id = decodeSent(conversation.inserted.first)?.matchID { matchIDs.append(id) }
    }

    func testFinishingATurnSendsTheMatchAndCollapses() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))

        vm.attackRoundComplete(score: 2, ghostData: ghost(2))     // lose to 4
        drainMain()
        XCTAssertTrue(vm.mustPlayNextRound)
        vm.submitScore()

        let sent = try XCTUnwrap(conversation.inserted.first)
        let state = try XCTUnwrap(decodeSent(sent))
        XCTAssertEqual(state.matchID, m.matchID)
        XCTAssertEqual(state.rounds[0].attempts.map(\.score), [4, 2])
        let layout = try XCTUnwrap(sent.layout as? MSMessageTemplateLayout)
        XCTAssertEqual(layout.caption, String(localized: "Wise Flyer Attack"))
        XCTAssertEqual(layout.subcaption, String(localized: "Your turn!"))

        drainMain()
        XCTAssertEqual(vc.requestedStyles.last, .compact)
        XCTAssertEqual(peek(vc, "isGameplayPresented", as: Bool.self), false)
    }

    func testFinishingTheMatchSendsTheResultAndShowsTheSendPrompt() throws {
        // Opponent has 5 letters; I beat their 1 with 2 → their sixth letter, I win.
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1)], turn: me, p1Letters: 5)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))

        vm.attackRoundComplete(score: 2, ghostData: ghost(2))
        drainMain()
        XCTAssertTrue(vm.isMatchOver)
        XCTAssertTrue(vm.youWonMatch)
        vm.submitScore()

        let sent = try XCTUnwrap(conversation.inserted.first)
        XCTAssertEqual(decodeSent(sent)?.status, .completed)
        let layout = try XCTUnwrap(sent.layout as? MSMessageTemplateLayout)
        XCTAssertEqual(layout.caption, String(localized: "Wise Flyer Attack - Match Over!"))
        XCTAssertEqual(layout.subcaption, String(localized: "Tap to see results"))

        drainMain()
        XCTAssertNil(gameplayChild(of: vc), "gameplay is torn down while the message waits to be sent")
        XCTAssertEqual(vc.requestedStyles.last, .compact)
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")))
        XCTAssertTrue(provider(of: vc)?.hasPendingMatchResult() ?? false,
                      "result is kept until the message really goes out")
    }

    func testSendTurnWithoutAConversationStillReleasesGameplay() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))
        vm.attackRoundComplete(score: 2, ghostData: ghost(2))
        drainMain()
        vc.fakeConversation = nil
        vm.submitScore()
        XCTAssertTrue(conversation.inserted.isEmpty)
        XCTAssertEqual(peek(vc, "isGameplayPresented", as: Bool.self), false)
    }

    func testSendFailureStillCollapses() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        let vm = try XCTUnwrap(viewModel(of: vc))
        vm.attackRoundComplete(score: 2, ghostData: ghost(2))
        drainMain()
        conversation.insertError = TestError()
        vm.submitScore()
        drainMain()
        XCTAssertEqual(vc.requestedStyles.last, .compact)
    }

    // MARK: - Closing gameplay (X button)

    private func close(_ vc: MessagesViewController) throws {
        let controller = try XCTUnwrap(gameplayChild(of: vc))
        let onClose: (() -> Void) = try XCTUnwrap(peek(controller, "onClose"))
        onClose()
    }

    func testClosingAnActiveMatchCollapses() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        try close(vc)
        XCTAssertEqual(vc.requestedStyles, [.compact])
        XCTAssertEqual(peek(vc, "isGameplayPresented", as: Bool.self), false)
    }

    func testClosingAReceivedFinishedMatchResetsToTheChallengeScreen() throws {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let (vc, conversation) = makeController(selecting: finished, style: .expanded)
        vc.willBecomeActive(with: conversation)
        XCTAssertNotNil(gameplayChild(of: vc))

        try close(vc)
        XCTAssertNil(provider(of: vc), "nothing left to send: start fresh")
        XCTAssertNil(gameplayChild(of: vc))
        XCTAssertTrue(texts(in: vc.view).contains("Send Challenge"))
    }

    func testClosingAFinishedMatchWithAnUnsentResultKeepsIt() throws {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        let (vc, conversation) = makeController(selecting: finished, style: .expanded)
        vc.willBecomeActive(with: conversation)

        try close(vc)
        XCTAssertNotNil(provider(of: vc), "the unsent result must survive the X button")
        XCTAssertNil(gameplayChild(of: vc))
        XCTAssertEqual(vc.requestedStyles, [.compact])
        XCTAssertTrue(texts(in: vc.view).contains(String(localized: "TAP TO PLAY")))
    }

    // MARK: - Delivery callbacks

    func testStartSendingAnActiveTurnClearsThePendingAttempt() throws {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 3, ghostData: ghost(3))
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)
        let p = try XCTUnwrap(provider(of: vc))
        XCTAssertTrue(p.hasPendingAttempt(), "precondition")

        vc.didStartSending(MSMessage(), conversation: conversation)
        XCTAssertFalse(p.hasPendingAttempt())
        XCTAssertNotNil(provider(of: vc), "an active match stays loaded")
    }

    func testStartSendingTheFinalResultResetsToTheChallengeScreen() throws {
        var finished = makeMatch(p1: "opp", p2: me, attempts: [("opp", 1), (me, 2)], p1Letters: 6)
        finished.status = .completed
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: finished,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingMatchResult()
        earlier.saveMatchState()
        let (vc, conversation) = makeController(selecting: finished, style: .compact)
        vc.willBecomeActive(with: conversation)

        vc.didStartSending(MSMessage(), conversation: conversation)
        XCTAssertNil(provider(of: vc))
        XCTAssertNil(UserDefaults.standard.string(forKey: "PendingMatchResult_\(finished.matchID)"))
        XCTAssertNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(finished.matchID)"))
        XCTAssertTrue(texts(in: vc.view).contains("Send Challenge"))
    }

    func testCancellingSendingKeepsThePendingState() throws {
        let m = makeMatch(p1: me, p2: "opp", turn: me)
        let earlier = iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: m,
                                            playerID: me, playerName: "Ada")
        earlier.savePendingAttempt(score: 3, ghostData: ghost(3))
        let (vc, conversation) = makeController(selecting: m, style: .compact)
        vc.willBecomeActive(with: conversation)

        vc.didCancelSending(MSMessage(), conversation: conversation)
        XCTAssertTrue(try XCTUnwrap(provider(of: vc)).hasPendingAttempt(),
                      "the player can re-queue the message")
    }

    // MARK: - Sheet gestures

    func testSheetGesturesAreDisabledAndRestored() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let (vc, _) = makeController(selecting: nil, style: .expanded)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
        window.addSubview(vc.view)
        let viewPan = UIPanGestureRecognizer()
        let windowPan = UIPanGestureRecognizer()
        let tap = UITapGestureRecognizer()
        vc.view.addGestureRecognizer(viewPan)
        vc.view.addGestureRecognizer(tap)
        window.addGestureRecognizer(windowPan)

        vc.disableSheetGestures()
        XCTAssertFalse(viewPan.isEnabled)
        XCTAssertFalse(windowPan.isEnabled)
        XCTAssertTrue(tap.isEnabled, "only pans fight the game")

        vc.disableSheetGestures()   // idempotent: nothing more is recorded
        vc.enableSheetGestures()
        XCTAssertTrue(viewPan.isEnabled)
        XCTAssertTrue(windowPan.isEnabled)
    }

    func testGameplayNotificationsToggleTheSheetGestures() throws {
        let m = makeMatch(p1: "opp", p2: me, attempts: [("opp", 4)], turn: me)
        let (vc, conversation) = makeController(selecting: m, style: .expanded)
        vc.willBecomeActive(with: conversation)
        XCTAssertNotNil(gameplayChild(of: vc))
        let pan = UIPanGestureRecognizer()
        vc.view.addGestureRecognizer(pan)

        NotificationCenter.default.post(name: .gameplayStarted, object: nil)
        XCTAssertFalse(pan.isEnabled, "the controller finds its host through the responder chain")
        NotificationCenter.default.post(name: .gameplayEnded, object: nil)
        XCTAssertTrue(pan.isEnabled)
    }
}
