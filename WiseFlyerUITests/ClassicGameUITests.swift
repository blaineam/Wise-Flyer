//
//  ClassicGameUITests.swift
//  WiseFlyerUITests
//
//  The classic game shell: Get Ready → flight → crash → Game Over → restart,
//  plus the HUD buttons that sit over the SpriteKit play field.
//

import XCTest

final class ClassicGameUITests: WiseFlyerUITestCase {

    func testLaunchShowsGetReadyWithHUD() {
        launchToGetReady()
        XCTAssertTrue(getReady.exists, "Get Ready overlay")
        XCTAssertFalse(gameOver.exists, "no Game Over panel before the first round")
        XCTAssertEqual(attackButton.label, "ATTACK")
        waitForHittable(aboutButton)
        XCTAssertEqual(aboutButton.label, "About Wise Flyer")
    }

    func testTapStartsFlightThenOwlCrashesToGameOverWithSeededBest() {
        launchToGetReady(bestScore: 17)

        // One flap and nothing more: the owl falls to the ground before the
        // first pipe, so the round always scores 0.
        tapCanvas()
        waitForAbsence(getReady)
        waitForValue(canvas, "gameOver")

        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "17", "the seeded best survives a lower score")
        XCTAssertFalse(element("gameOver.medal").exists, "no medal under 5 points")
        XCTAssertTrue(app.buttons["gameOver.rankingsButton"].exists)
        waitForHittable(attackButton)
    }

    func testAboutButtonOnGameOverOpensAbout() {
        launchToGetReady()
        tapCanvas()
        waitForValue(canvas, "gameOver")
        waitForExistence(gameOver)
        // Tapped where it is drawn: the HUD sits above the Game Over panel's
        // full-screen restart catcher.
        aboutButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForExistence(app.navigationBars["About Wise Flyer"])
        XCTAssertEqual(canvas.value as? String, "gameOver", "the tap did not restart the round")
    }

    func testFirstRoundWithNoBestRecordsZero() {
        launchToGetReady(bestScore: 0)
        tapCanvas()
        waitForValue(canvas, "gameOver")
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "0")
    }

    func testTapOnGameOverRestartsToGetReady() {
        launchToGetReady()
        tapCanvas()
        waitForValue(canvas, "gameOver")
        waitForExistence(gameOver)

        tapCanvas()
        waitForValue(canvas, "ready")
        waitForAbsence(gameOver)
        waitForExistence(getReady)
        waitForHittable(attackButton)
    }

    func testSecondRoundAfterRestartAlsoEndsInGameOver() {
        launchToGetReady()
        tapCanvas()
        waitForValue(canvas, "gameOver")
        tapCanvas()
        waitForValue(canvas, "ready")

        tapCanvas()
        waitForValue(canvas, "gameOver")
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "17")
    }

    func testAttackButtonOnGameOverOpensAttackMenu() {
        launchToGetReady()
        tapCanvas()
        waitForValue(canvas, "gameOver")
        waitForHittable(attackButton)

        // Tapped at its centre, where a finger lands. XCUITest's own hit point
        // for this button sits at its rounded top-left corner on iPad while the
        // Game Over panel is up, which is outside the button's shape.
        attackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForExistence(attackMenu)
        // The HUD tap never reached SpriteKit: the round did not restart.
        XCTAssertEqual(canvas.value as? String, "gameOver")
    }

    // MARK: - Staged game over (shared with the App Store screenshot rig)

    func testStagedGameOverShowsScoreBestAndGoldMedal() {
        launch(bestScore: 17, ["-WiseFlyerScreenshotScene", "gameover"])
        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "42")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "99")
        XCTAssertEqual(element("gameOver.medal").value as? String, "medal_gold")
        XCTAssertEqual(canvas.value as? String, "gameOver")
        // Rankings is wired but stubbed off in UI-test mode; only assert it.
        waitForHittable(app.buttons["gameOver.rankingsButton"])
    }

    func testStagedGameOverTapRestarts() {
        launch(bestScore: 17, ["-WiseFlyerScreenshotScene", "gameover"])
        waitForExistence(gameOver)
        tapCanvas()
        waitForAbsence(gameOver)
        waitForValue(canvas, "ready")
    }
}
