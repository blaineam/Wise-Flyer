//
//  GameViewModelTests.swift
//  WiseFlyerTests
//
//  The SwiftUI shell's view model (window-size scaling, medal mapping at
//  game over, screenshot staging), the wiseflyer://attack deep link, the
//  Game Center leaderboard guards, and the App Store rating prompt gating.
//

import XCTest
@testable import WiseFlyer

final class GameViewModelTests: XCTestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipIf(ProcessInfo.processInfo.isiOSAppOnMac, "Mac always uses the 3x scale branch")
    }

    // MARK: - updateSceneSize

    func testPhoneSizedWindowUsesOneX() {
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        XCTAssertEqual(vm.scene.size, CGSize(width: 390, height: 844))
        XCTAssertEqual(vm.scene.deviceScale, 1)
        XCTAssertEqual(vm.scene.FLOOR_SCROLLING_SPEED, 3, accuracy: 0.0001)
        XCTAssertEqual(vm.scene.BACK_SCROLLING_SPEED, 0.5, accuracy: 0.0001)
    }

    func testScaleThresholdIs700PointMinimumDimension() {
        let small = GameViewModel()
        small.updateSceneSize(CGSize(width: 699, height: 1000))
        XCTAssertEqual(small.scene.deviceScale, 1, "699pt short side stays phone-scale")

        let big = GameViewModel()
        big.updateSceneSize(CGSize(width: 700, height: 1000))
        XCTAssertEqual(big.scene.deviceScale, 2)
        XCTAssertEqual(big.scene.FLOOR_SCROLLING_SPEED, 6, accuracy: 0.0001)
        XCTAssertEqual(big.scene.BACK_SCROLLING_SPEED, 1, accuracy: 0.0001)
    }

    func testIPadWindowShrunkSmallDropsBackToOneX() {
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 1024, height: 1366))
        XCTAssertEqual(vm.scene.deviceScale, 2)
        vm.updateSceneSize(CGSize(width: 500, height: 1366))   // Stage Manager / split view
        XCTAssertEqual(vm.scene.deviceScale, 1)
    }

    func testRotationRebuildsScene() {
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.updateSceneSize(CGSize(width: 844, height: 390))
        XCTAssertEqual(vm.scene.size, CGSize(width: 844, height: 390))
        XCTAssertNotNil(vm.scene.bird, "startGame rebuilt the nodes")
        XCTAssertTrue(vm.showGetReady, "rebuild routes through eventStart")
    }

    func testTinyResizeDoesNotRestart() {
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.scene.score = 5
        vm.updateSceneSize(CGSize(width: 395, height: 840))
        XCTAssertEqual(vm.scene.score, 5, "a <10pt change keeps the round going")
        XCTAssertEqual(vm.scene.size, CGSize(width: 395, height: 840))
    }

    func testInvalidSizeIsIgnored() {
        let vm = GameViewModel()
        vm.updateSceneSize(.zero)
        vm.updateSceneSize(CGSize(width: -5, height: 100))
        XCTAssertEqual(vm.scene.size, CGSize(width: 100, height: 100))
    }

    // MARK: - Game over / medals

    private func gameOver(score: Int) -> GameViewModel {
        let vm = GameViewModel()
        vm.scene.score = score
        vm.eventBirdDeath()
        return vm
    }

    func testMedalImageForScoreBoundaries() {
        let cases: [(Int, String?)] = [
            (0, nil), (4, nil), (5, "medal_bronze"), (14, "medal_bronze"), (15, "medal_silver"),
            (29, "medal_silver"), (30, "medal_gold"), (49, "medal_gold"), (50, "medal_platinum")
        ]
        for (score, image) in cases {
            XCTAssertEqual(gameOver(score: score).medalImage, image, "score \(score)")
        }
    }

    func testMedalImageAgreesWithFireworksTier() {
        let names: [MedalTier: String?] = [.none: nil, .bronze: "medal_bronze", .silver: "medal_silver",
                                           .gold: "medal_gold", .platinum: "medal_platinum"]
        for score in 0...60 {
            XCTAssertEqual(gameOver(score: score).medalImage, names[MedalTier.fromScore(score)]!, "score \(score)")
        }
    }

    func testGameOverPublishesScoreAndCachedBest() {
        let saved = UserDefaults.standard.object(forKey: "bestScore")
        defer { UserDefaults.standard.set(saved, forKey: "bestScore") }
        UserDefaults.standard.set(77, forKey: "bestScore")

        let vm = gameOver(score: 12)
        XCTAssertTrue(vm.showGameOver)
        XCTAssertEqual(vm.currentScore, 12)
        XCTAssertEqual(vm.bestScore, 77)
    }

    func testEventPlayHidesGetReadyAndRestartHidesGameOver() {
        let vm = GameViewModel()
        vm.eventStart()
        XCTAssertTrue(vm.showGetReady)
        vm.eventPlay()
        XCTAssertFalse(vm.showGetReady)
        vm.showGameOver = true
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.startGame()
        XCTAssertFalse(vm.showGameOver)
    }

    // MARK: - Screenshot staging

    func testScreenshotGameOverIsDeterministic() {
        let vm = GameViewModel()
        vm.seedScreenshotDemo(scene: "gameover")
        XCTAssertTrue(vm.showGameOver)
        XCTAssertFalse(vm.showGetReady)
        XCTAssertEqual(vm.currentScore, 42)
        XCTAssertEqual(vm.bestScore, 99)
        XCTAssertEqual(vm.medalImage, "medal_gold")
    }

    func testScreenshotWelcomeAndGameplay() {
        let vm = GameViewModel()
        vm.seedScreenshotDemo(scene: "welcome")
        XCTAssertTrue(vm.showGetReady)
        XCTAssertFalse(vm.showGameOver)

        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.seedScreenshotDemo(scene: "gameplay")
        XCTAssertFalse(vm.showGetReady)
        XCTAssertEqual(vm.scene.score, 9)
        XCTAssertNil(vm.scene.bird?.physicsBody, "staged owl never falls")
        let birdX = vm.scene.bird!.position.x
        XCTAssertTrue(vm.scene.topPipes.allSatisfy { $0.position.x > birdX }, "all pipes ahead, so no scoring")
    }

    func testUnknownScreenshotSceneChangesNothing() {
        let vm = GameViewModel()
        vm.seedScreenshotDemo(scene: "nope")
        XCTAssertFalse(vm.showGameOver)
        XCTAssertFalse(vm.showGetReady)
        XCTAssertNil(vm.medalImage)
    }

    func testScreenshotModeIsOffInTests() {
        XCTAssertFalse(ScreenshotMode.isActive)
        XCTAssertNil(ScreenshotMode.scene)
        XCTAssertEqual(ScreenshotMode.launchFlag, "-WiseFlyerScreenshotScene")
    }
}

final class AttackDeepLinkTests: XCTestCase {

    private func parse(_ s: String) -> (openAttack: Bool, autoStart: Bool) {
        AttackDeepLink.parse(URL(string: s)!)
    }

    func testAttackOpensMenu() {
        let link = parse("wiseflyer://attack")
        XCTAssertTrue(link.openAttack)
        XCTAssertFalse(link.autoStart)
    }

    func testStartMatchFlagAutoStarts() {
        let link = parse("wiseflyer://attack?startMatch=true")
        XCTAssertTrue(link.openAttack)
        XCTAssertTrue(link.autoStart)
        XCTAssertTrue(parse("wiseflyer://attack?foo=1&startMatch=true").autoStart)
    }

    func testOtherStartMatchValuesDoNotAutoStart() {
        XCTAssertFalse(parse("wiseflyer://attack?startMatch=false").autoStart)
        XCTAssertFalse(parse("wiseflyer://attack?startMatch=TRUE").autoStart)
        XCTAssertFalse(parse("wiseflyer://attack?startMatch").autoStart)
    }

    func testWrongSchemeOrHostDoesNothing() {
        for s in ["https://attack", "wiseflyer://imessage-attack?x", "wiseflyer://menu?startMatch=true",
                  "otherapp://attack?startMatch=true", "wiseflyer:attack"] {
            let link = parse(s)
            XCTAssertFalse(link.openAttack, s)
            XCTAssertFalse(link.autoStart, s)
        }
    }
}

final class GameCenterGuardTests: XCTestCase {

    private var savedFlag: String?

    override func setUp() {
        super.setUp()
        savedFlag = SecureStorage.getString(forKey: "gcEnabled")
    }

    override func tearDown() {
        if let flag = savedFlag {
            _ = SecureStorage.setString(flag, forKey: "gcEnabled")
        } else {
            SecureStorage.removeValue(forKey: "gcEnabled")
        }
        UserDefaults.standard.removeObject(forKey: "gcEnabled")
        super.tearDown()
    }

    func testLeaderboardScorePlausibilityGuard() {
        XCTAssertFalse(GameCenter.isPlausibleScore(-1))
        XCTAssertTrue(GameCenter.isPlausibleScore(0))
        XCTAssertTrue(GameCenter.isPlausibleScore(9999))
        XCTAssertFalse(GameCenter.isPlausibleScore(10_000))
    }

    func testDisabledGameCenterReportsZeroBestSynchronously() {
        XCTAssertTrue(SecureStorage.setBool(false, forKey: "gcEnabled"))
        let gc = GameCenter()
        XCTAssertFalse(gc.gcEnabled())
        var best: Int64?
        gc.getBestScore { best = $0 }
        XCTAssertEqual(best, 0, "GC-off path answers immediately with 0 (Score keeps the local max)")
        gc.reportScore(score: 5)   // must be a silent no-op
        gc.showLeaderboard()       // ditto
    }

    func testKeychainFlagWinsOverLegacyUserDefaults() {
        XCTAssertTrue(SecureStorage.setBool(false, forKey: "gcEnabled"))
        UserDefaults.standard.set(true, forKey: "gcEnabled")
        XCTAssertFalse(GameCenter().gcEnabled())
    }

    func testLegacyUserDefaultsFlagIsReadWhenKeychainEmpty() {
        SecureStorage.removeValue(forKey: "gcEnabled")
        UserDefaults.standard.set(true, forKey: "gcEnabled")
        XCTAssertTrue(GameCenter().gcEnabled())
        UserDefaults.standard.set(false, forKey: "gcEnabled")
        XCTAssertFalse(GameCenter().gcEnabled())
    }

    func testLeaderboardIdentifier() {
        XCTAssertEqual(GameCenter().leaderboardIdentifier, "Rankings")
    }

    func testEnabledGameCenterRejectsImplausibleScoresBeforeSubmitting() {
        XCTAssertTrue(SecureStorage.setBool(true, forKey: "gcEnabled"))
        let gc = GameCenter()
        XCTAssertTrue(gc.gcEnabled())
        gc.reportScore(score: -5)
        gc.reportScore(score: 10_000)   // both stop at the plausibility guard
        gc.reportScore(score: 42)       // plausible: handed to GameKit, whose unauthenticated error is swallowed
    }

    func testEnabledButUnauthenticatedBestScoreFallsBackToZero() {
        XCTAssertTrue(SecureStorage.setBool(true, forKey: "gcEnabled"))
        let done = expectation(description: "best score")
        var best: Int64?
        GameCenter().getBestScore { best = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        XCTAssertEqual(best, 0, "no authenticated leaderboard entry: answers 0")
    }
}

final class AppStoreRatingManagerTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    private let launchKey = "AppStoreRating_LaunchCount"
    private let actionsKey = "AppStoreRating_SignificantActionCount"
    private let firstLaunchKey = "AppStoreRating_FirstLaunchDate"
    private let requestedKey = "AppStoreRating_HasRequestedReview"
    private let lastRequestKey = "AppStoreRating_LastReviewRequestDate"

    override func setUp() {
        super.setUp()
        suiteName = "AppStoreRatingManagerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    /// Calendar days, like the manager's cooldown: a fixed 86_400 s per day is an hour short of 120
    /// calendar days whenever the window crosses the autumn DST change, which failed this test every
    /// December through March.
    private func daysAgo(_ n: Int) -> Date {
        (Calendar.current.date(byAdding: .day, value: -n, to: Date()) ?? Date()).addingTimeInterval(-60)
    }

    /// A manager whose counters all exactly meet the thresholds.
    private func eligible() -> AppStoreRatingManager {
        let m = AppStoreRatingManager(defaults: defaults)
        defaults.set(10, forKey: launchKey)
        defaults.set(3, forKey: actionsKey)
        defaults.set(daysAgo(7), forKey: firstLaunchKey)
        return m
    }

    func testInitRecordsFirstLaunchDateOnce() throws {
        _ = AppStoreRatingManager(defaults: defaults)
        let first = try XCTUnwrap(defaults.object(forKey: firstLaunchKey) as? Date)
        XCTAssertLessThan(abs(first.timeIntervalSinceNow), 5)
        defaults.set(daysAgo(30), forKey: firstLaunchKey)
        _ = AppStoreRatingManager(defaults: defaults)
        XCTAssertEqual((defaults.object(forKey: firstLaunchKey) as? Date)?.timeIntervalSince1970 ?? 0,
                       daysAgo(30).timeIntervalSince1970, accuracy: 5, "existing date is not overwritten")
    }

    func testFreshInstallIsNotEligible() {
        XCTAssertFalse(AppStoreRatingManager(defaults: defaults).shouldRequestReview())
    }

    func testAllThresholdsMetIsEligible() {
        XCTAssertTrue(eligible().shouldRequestReview())
    }

    func testNineLaunchesIsNotEnough() {
        let m = eligible()
        defaults.set(9, forKey: launchKey)
        XCTAssertFalse(m.shouldRequestReview())
    }

    func testSixDaysIsNotEnough() {
        let m = eligible()
        defaults.set(daysAgo(6), forKey: firstLaunchKey)
        XCTAssertFalse(m.shouldRequestReview())
    }

    func testTwoActionsIsNotEnough() {
        let m = eligible()
        defaults.set(2, forKey: actionsKey)
        XCTAssertFalse(m.shouldRequestReview())
    }

    func testMissingFirstLaunchDateIsNotEligible() {
        let m = eligible()
        defaults.removeObject(forKey: firstLaunchKey)
        XCTAssertFalse(m.shouldRequestReview())
    }

    func testCooldownIs120Days() {
        let m = eligible()
        defaults.set(daysAgo(119), forKey: lastRequestKey)
        XCTAssertFalse(m.shouldRequestReview())
        defaults.set(daysAgo(120), forKey: lastRequestKey)
        XCTAssertTrue(m.shouldRequestReview(), "a past prompt is a cooldown, not a permanent one-shot")
    }

    func testLegacyAskedFlagSeedsCooldownInsteadOfBlockingForever() throws {
        let m = eligible()
        defaults.set(true, forKey: requestedKey)
        XCTAssertFalse(m.shouldRequestReview())
        let seeded = try XCTUnwrap(defaults.object(forKey: lastRequestKey) as? Date)
        XCTAssertLessThan(abs(seeded.timeIntervalSinceNow), 5)
    }

    func testIncrementCounters() {
        let m = AppStoreRatingManager(defaults: defaults)
        m.incrementLaunchCount(); m.incrementLaunchCount()
        m.incrementSignificantActionCount()
        XCTAssertEqual(defaults.integer(forKey: launchKey), 2)
        XCTAssertEqual(defaults.integer(forKey: actionsKey), 1)
    }

    func testRequestWhenIneligibleRecordsNothing() {
        let m = AppStoreRatingManager(defaults: defaults)
        m.requestReviewIfAppropriate()
        XCTAssertNil(defaults.object(forKey: lastRequestKey))
        XCTAssertFalse(defaults.bool(forKey: requestedKey))
    }

    func testEligibleRequestRecordsAttemptAndStartsCooldown() throws {
        let m = eligible()
        m.requestReviewIfAppropriate()
        XCTAssertTrue(defaults.bool(forKey: requestedKey))
        let at = try XCTUnwrap(defaults.object(forKey: lastRequestKey) as? Date)
        XCTAssertLessThan(abs(at.timeIntervalSinceNow), 5)
        XCTAssertFalse(m.shouldRequestReview(), "the cooldown now blocks a second prompt")
    }

    func testResetForTestingClearsCounters() {
        let m = eligible()
        defaults.set(daysAgo(200), forKey: lastRequestKey)
        m.resetForTesting()
        XCTAssertEqual(defaults.integer(forKey: launchKey), 0)
        XCTAssertEqual(defaults.integer(forKey: actionsKey), 0)
        XCTAssertNil(defaults.object(forKey: lastRequestKey))
        XCTAssertNotNil(defaults.object(forKey: firstLaunchKey))
        XCTAssertFalse(m.shouldRequestReview())
    }
}
