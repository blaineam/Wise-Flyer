//
//  ClassicGameUITests.swift
//  WiseFlyerUITests
//
//  The classic game shell: Get Ready → flight → crash → Game Over → restart,
//  plus the HUD buttons that sit over the SpriteKit play field.
//

import XCTest

final class ClassicGameUITests: WiseFlyerUITestCase {

    /// Get Ready with its HUD → one flap → crash to Game Over (seeded best
    /// kept, no medal, Rankings inert) → tap restarts → a second round ends
    /// the same way.
    func testLaunchFlyCrashRestartAndFlyAgain() {
        launchToGetReady(bestScore: 17)
        XCTAssertTrue(getReady.exists, "Get Ready overlay")
        XCTAssertFalse(gameOver.exists, "no Game Over panel before the first round")
        XCTAssertEqual(attackButton.label, "ATTACK")
        waitForHittable(aboutButton)
        XCTAssertEqual(aboutButton.label, "About Wise Flyer")

        // One flap and nothing more: the owl falls to the ground before the
        // first pipe, so the round always scores 0.
        tapCanvas()
        waitForAbsence(getReady)
        waitForValue(canvas, "gameOver")
        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "17", "the seeded best survives a lower score")
        XCTAssertFalse(element("gameOver.medal").exists, "no medal under 5 points")
        waitForHittable(attackButton)

        // Rankings opens Game Center's leaderboard, which UI-test mode skips:
        // the tap does nothing, and in particular does not restart the round.
        let rankings = app.buttons["gameOver.rankingsButton"]
        waitForHittable(rankings)
        rankings.tap()
        XCTAssertEqual(canvas.value as? String, "gameOver")
        XCTAssertTrue(gameOver.exists, "Game Over panel stays up")

        tapCanvas()
        waitForValue(canvas, "ready")
        waitForAbsence(gameOver)
        waitForExistence(getReady)
        waitForHittable(attackButton)

        tapCanvas()
        waitForValue(canvas, "gameOver")
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "17")
    }

    /// The HUD over the Game Over panel: About, then ATTACK, and neither tap
    /// reaches SpriteKit's restart catcher.
    func testAboutThenAttackFromGameOver() {
        launchToGetReady()
        tapCanvas()
        waitForValue(canvas, "gameOver")
        waitForExistence(gameOver)

        // Tapped where it is drawn: the HUD sits above the Game Over panel's
        // full-screen restart catcher.
        aboutButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForExistence(app.navigationBars["About Wise Flyer"])
        XCTAssertEqual(canvas.value as? String, "gameOver", "the tap did not restart the round")
        app.buttons["about.doneButton"].tap()
        waitForAbsence(app.navigationBars["About Wise Flyer"])

        // Tapped at its centre, where a finger lands. XCUITest's own hit point
        // for this button sits at its rounded top-left corner on iPad while the
        // Game Over panel is up, which is outside the button's shape.
        waitForHittable(attackButton)
        attackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForExistence(attackMenu)
        XCTAssertEqual(canvas.value as? String, "gameOver", "the tap did not restart the round")
    }

    func testFirstRoundWithNoBestRecordsZero() {
        launchToGetReady(bestScore: 0)
        tapCanvas()
        waitForValue(canvas, "gameOver")
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "0")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "0")
    }

    // MARK: - Staged game over (shared with the App Store screenshot rig)

    func testStagedGameOverShowsGoldMedalThenTapRestarts() {
        launch(bestScore: 17, ["-WiseFlyerScreenshotScene", "gameover"])
        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "42")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "99")
        XCTAssertEqual(element("gameOver.medal").value as? String, "medal_gold")
        XCTAssertEqual(canvas.value as? String, "gameOver")
        waitForHittable(app.buttons["gameOver.rankingsButton"])

        tapCanvas()
        waitForAbsence(gameOver)
        waitForValue(canvas, "ready")
    }
}
