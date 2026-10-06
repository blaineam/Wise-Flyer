//
//  RoutesAndDeepLinkUITests.swift
//  WiseFlyerUITests
//
//  wiseflyer:// deep links, the match-end cover (only reachable from a Game
//  Center turn event, so a UI-test route stands in), and the
//  -WiseFlyerScreenshotScene routes the App Store screenshot rig depends on.
//

import XCTest

final class DeepLinkUITests: WiseFlyerUITestCase {

    /// An unknown host is ignored (still on Get Ready, no sheet); then
    /// wiseflyer://attack opens the menu without auto-starting a match.
    func testUnknownLinkIgnoredThenAttackLinkOpensMenu() {
        launchToGetReady()
        app.open(URL(string: "wiseflyer://leaderboard")!)
        // Back in the foreground on Get Ready, with no sheet.
        waitForHittable(attackButton)
        XCTAssertEqual(canvas.value as? String, "ready")
        XCTAssertFalse(attackMenu.exists)

        app.open(URL(string: "wiseflyer://attack")!)
        waitForExistence(attackMenu)
        XCTAssertFalse(element("attack.matchmaker.stub").exists, "no auto-start without startMatch")
    }

    func testStartMatchLinkOpensMatchmaker() {
        launchToGetReady()
        app.open(URL(string: "wiseflyer://attack?startMatch=true")!)
        waitForExistence(element("attack.matchmaker.stub"))
        app.buttons["attack.matchmaker.cancel"].tap()
        waitForExistence(attackMenu)
    }
}

final class MatchEndCoverUITests: WiseFlyerUITestCase {

    func testMatchEndWinCoverContinuesToMenu() {
        launch(bestScore: 17, ["-UITestRoute", "matchEnd-win"])
        let cover = element("matchEnd.view")
        waitForExistence(cover)
        XCTAssertEqual(cover.value as? String, "win")
        let done = app.buttons["matchEnd.continue"]
        waitForHittable(done)
        XCTAssertEqual(done.label, "Continue")
        done.tap()
        waitForAbsence(cover)
        waitForExistence(attackMenu)
    }

    func testMatchEndLossCoverContinuesToMenu() {
        launch(bestScore: 17, ["-UITestRoute", "matchEnd-loss"])
        let cover = element("matchEnd.view")
        waitForExistence(cover)
        XCTAssertEqual(cover.value as? String, "lose")
        let done = app.buttons["matchEnd.continue"]
        waitForHittable(done)
        done.tap()
        waitForAbsence(cover)
        waitForExistence(attackMenu)
    }
}

/// Guards the store screenshot rig's launch routes (Tools/capture_screenshots.sh).
/// Launched exactly as the rig does: the scene flag alone, no UI-test mode.
final class ScreenshotRouteUITests: WiseFlyerUITestCase {

    private func launchRig(_ scene: String) {
        app.launchArguments = ["-WiseFlyerScreenshotScene", scene, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func testWelcomeRouteShowsGetReady() {
        launchRig("welcome")
        waitForExistence(getReady)
        waitForValue(canvas, "ready")
        waitForHittable(attackButton)
    }

    func testGameplayRouteStagesMidFlight() {
        launchRig("gameplay")
        // The staged scene holds still (no physics), so every signal below is
        // stable once reached; a late layout pass re-stages it rather than
        // dropping back to Get Ready.
        waitForValue(canvas, "playing", timeout: 30)
        waitForAbsence(getReady, timeout: 30)
        waitForNotHittable(attackButton)
        XCTAssertFalse(gameOver.exists)
        XCTAssertEqual(canvas.value as? String, "playing")
    }

    func testAttackRouteShowsDemoMatches() {
        launchRig("attack")
        waitForExistence(attackMenu)
        XCTAssertTrue(app.buttons["attack.pending.demo.pending"].label.contains("vs Riley"))
        XCTAssertTrue(element("attack.waiting.demo.waiting").label.contains("vs Casey"))
        XCTAssertFalse(app.buttons["attack.pending.demo.jordan"].exists, "UI-test fixtures stay out of the rig")
    }

    func testGameOverRouteShowsStagedPanel() {
        launchRig("gameover")
        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "42")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "99")
        XCTAssertEqual(element("gameOver.medal").value as? String, "medal_gold")
    }
}
