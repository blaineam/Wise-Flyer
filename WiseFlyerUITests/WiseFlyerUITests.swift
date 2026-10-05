//
//  WiseFlyerUITests.swift
//  WiseFlyerUITests
//
//  UI smoke tests for the main game shell. Every launch passes the
//  screenshot-mode flag so Game Center authentication is skipped: nothing
//  here depends on the network, an Apple ID or a Game Center account.
//  Waits are condition-based (waitForExistence / predicates), never sleeps.
//

import XCTest

final class WiseFlyerUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    private func launch(scene: String) {
        app.launchArguments += ["-WiseFlyerScreenshotScene", scene]
        app.launch()
    }

    private var attackButton: XCUIElement { app.buttons["ATTACK"] }
    private var infoButton: XCUIElement { app.buttons["About Wise Flyer"] }

    private func waitUntil(_ element: XCUIElement, hittable: Bool, timeout: TimeInterval = 10,
                           file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let inverse = NSPredicate(format: "exists == false OR hittable == false")
        let exp = XCTNSPredicateExpectation(predicate: hittable ? predicate : inverse, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: timeout), .completed,
                       "\(element) never became \(hittable ? "hittable" : "hidden")", file: file, line: line)
    }

    // MARK: - Get Ready → play → game over

    func testLaunchShowsGetReadyHUD() {
        launch(scene: "welcome")
        waitUntil(attackButton, hittable: true)
        XCTAssertTrue(infoButton.isHittable)
    }

    func testTapStartsPlayThenOwlDiesToGameOver() {
        launch(scene: "welcome")
        waitUntil(attackButton, hittable: true)
        XCTAssertFalse(app.staticTexts["0"].exists, "no game-over score panel on Get Ready")

        // One flap, then nothing: the owl falls and dies. The game-over panel
        // (score 0) can only appear if the tap actually started a round.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.6)).tap()
        XCTAssertTrue(app.staticTexts["0"].waitForExistence(timeout: 20), "game over after the owl falls")
        waitUntil(attackButton, hittable: true)
    }

    // MARK: - (i) button regression: opens About, never starts a round

    func testInfoButtonOpensAboutWithoutStartingARound() {
        launch(scene: "welcome")
        waitUntil(infoButton, hittable: true)

        infoButton.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "About sheet presented")
        XCTAssertTrue(app.navigationBars["About Wise Flyer"].exists)

        done.tap()
        // Still on Get Ready: had the tap leaked into SpriteKit, the HUD would
        // have hidden and the owl would be falling.
        waitUntil(attackButton, hittable: true)
        XCTAssertTrue(infoButton.isHittable)
        XCTAssertFalse(app.staticTexts["0"].exists, "a leaked tap would have flown and crashed the owl by now")
    }

    // MARK: - Attack menu

    func testAttackButtonOpensAttackMenu() {
        launch(scene: "welcome")
        waitUntil(attackButton, hittable: true)
        attackButton.tap()
        XCTAssertTrue(app.staticTexts["HOW TO PLAY"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Challenge friends to a SKATE-style battle!"].exists)
    }

    func testAttackDeepLinkOpensAttackMenu() {
        launch(scene: "welcome")
        waitUntil(attackButton, hittable: true)
        app.open(URL(string: "wiseflyer://attack")!)
        XCTAssertTrue(app.staticTexts["HOW TO PLAY"].waitForExistence(timeout: 15))
    }

    func testScreenshotAttackSceneOpensMenu() {
        launch(scene: "attack")
        XCTAssertTrue(app.staticTexts["HOW TO PLAY"].waitForExistence(timeout: 15))
    }

    // MARK: - Game over screen

    func testGameOverShowsScoreAndBest() {
        launch(scene: "gameover")
        XCTAssertTrue(app.staticTexts["42"].waitForExistence(timeout: 10), "current score")
        XCTAssertTrue(app.staticTexts["99"].exists, "best score")
        waitUntil(attackButton, hittable: true)
    }

    func testTapOnGameOverRestarts() {
        launch(scene: "gameover")
        XCTAssertTrue(app.staticTexts["42"].waitForExistence(timeout: 10))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.staticTexts["42"])
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "game-over dismissed on tap")
    }
}
