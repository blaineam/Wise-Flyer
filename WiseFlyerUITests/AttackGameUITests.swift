//
//  AttackGameUITests.swift
//  WiseFlyerUITests
//
//  Playing an Attack round against a fixture opponent: the Get Ready panel,
//  the HUD, the round result (letter / tie / opponent's letter / score set),
//  the match win and loss celebrations, and the Leave Game? alert.
//
//  A crash with no pipe passed always scores 0. Results that need a higher
//  score use `-UITestRoundScore n`, which replaces the crash score in the
//  DEBUG-only UI-test mode; everything after that (who gets a letter,
//  whether the match ends) is the app's real logic.
//

import XCTest

final class AttackGameUITests: WiseFlyerUITestCase {

    private var gameCanvas: XCUIElement { element("attackGame.canvas") }
    private var result: XCUIElement { element("attackResult.view") }

    /// Opens a fixture match from the Attack menu and waits for its Get Ready.
    private func openMatch(_ id: String, _ extra: [String] = [],
                           file: StaticString = #filePath, line: UInt = #line) {
        launchToAttackMenu(extra, file: file, line: line)
        app.buttons["attack.pending.\(id)"].tap()
        waitForExistence(gameCanvas, file: file, line: line)
        waitForExistence(element("attackGetReady.view"), file: file, line: line)
    }

    /// One flap, then the owl falls and the round ends.
    private func playRound(file: StaticString = #filePath, line: UInt = #line) {
        tapCanvas()
        waitForAbsence(element("attackGetReady.view"), file: file, line: line)
    }

    private func assertBackOnMenu(file: StaticString = #filePath, line: UInt = #line) {
        waitForAbsence(gameCanvas, file: file, line: line)
        waitForHittable(app.buttons["attack.closeButton"], file: file, line: line)
    }

    // MARK: - Get Ready + HUD

    func testOpeningRileyShowsScoreToBeatAndLetters() {
        openMatch("demo.pending")
        XCTAssertEqual(app.staticTexts["attackGetReady.beat"].label, "14")
        XCTAssertEqual(app.staticTexts["attackHUD.scoreToBeat"].label, "14")
        XCTAssertEqual(element("attackHUD.myLetters").value as? String, "2", "you hold A-T")
        XCTAssertEqual(element("attackHUD.opponentLetters").value as? String, "1", "Riley holds A")
        XCTAssertFalse(app.staticTexts["attackGetReady.goFirst"].exists)
    }

    // MARK: - Round results

    func testLosingTheRoundGivesYouTheNextLetter() {
        openMatch("demo.pending")
        playRound()
        waitForExistence(result)
        XCTAssertEqual(app.staticTexts["attackResult.header"].label, "ROUND OVER")
        XCTAssertEqual(app.staticTexts["attackResult.yourScore"].label, "0")
        XCTAssertEqual(app.staticTexts["attackResult.opponentScore"].label, "14")
        XCTAssertEqual(app.staticTexts["attackResult.letterOwner"].label, "You got:")
        XCTAssertEqual(app.staticTexts["attackResult.letter"].label, "T", "A-T held, so the third letter")
        XCTAssertEqual(app.buttons["attackResult.continue"].label, "Continue")

        app.buttons["attackResult.continue"].tap()
        assertBackOnMenu()
    }

    func testBeatingTheScoreGivesOpponentALetter() {
        openMatch("demo.pending", ["-UITestRoundScore", "20"])
        playRound()
        waitForExistence(result)
        XCTAssertEqual(app.staticTexts["attackResult.yourScore"].label, "20")
        XCTAssertEqual(app.staticTexts["attackResult.letterOwner"].label, "Riley got:")
        XCTAssertEqual(app.staticTexts["attackResult.letter"].label, "T")
        XCTAssertFalse(app.staticTexts["attackResult.tie"].exists)
    }

    func testMatchingTheScoreIsATie() {
        openMatch("demo.pending", ["-UITestRoundScore", "14"])
        playRound()
        waitForExistence(result)
        XCTAssertEqual(app.staticTexts["attackResult.tie"].label, "It's a tie! No letter.")
        XCTAssertFalse(app.staticTexts["attackResult.letter"].exists)
    }

    func testGoingFirstSetsTheScoreAndWaits() {
        openMatch("demo.sam")
        XCTAssertEqual(app.staticTexts["attackGetReady.goFirst"].label, "YOU GO FIRST!")
        XCTAssertTrue(app.staticTexts["attackHUD.setScore"].exists)
        XCTAssertFalse(app.staticTexts["attackHUD.scoreToBeat"].exists)

        playRound()
        waitForExistence(result)
        XCTAssertEqual(app.staticTexts["attackResult.scoreSet"].label, "SCORE SET!")
        XCTAssertEqual(app.staticTexts["attackResult.yourScore"].label, "0")
        XCTAssertEqual(app.staticTexts["attackResult.waiting"].label, "Waiting for Sam to play...")
        XCTAssertEqual(app.buttons["attackResult.continue"].label, "Done")

        app.buttons["attackResult.continue"].tap()
        assertBackOnMenu()
    }

    // MARK: - Match end

    func testLosingOnMatchPointShowsMatchLoss() {
        openMatch("demo.jordan")
        XCTAssertEqual(element("attackHUD.myLetters").value as? String, "5")
        playRound()
        waitForExistence(element("matchLoss.view"))
        XCTAssertFalse(result.exists, "the celebration replaces the round result")
        let done = app.buttons["matchLoss.continue"]
        waitForHittable(done)
        done.tap()
        assertBackOnMenu()
    }

    func testWinningOnTheirMatchPointShowsMatchWin() {
        openMatch("demo.morgan", ["-UITestRoundScore", "4"])
        XCTAssertEqual(element("attackHUD.opponentLetters").value as? String, "5")
        playRound()
        waitForExistence(element("matchWin.view"))
        let done = app.buttons["matchWin.continue"]
        waitForHittable(done)
        done.tap()
        assertBackOnMenu()
    }

    // MARK: - Leave Game? alert

    private func openLeaveAlert() -> XCUIElement {
        openMatch("demo.pending")
        app.buttons["attackGame.closeButton"].tap()
        let alert = app.alerts["Leave Game?"]
        waitForExistence(alert)
        XCTAssertTrue(alert.buttons["Stay"].exists)
        XCTAssertTrue(alert.buttons["Leave"].exists)
        XCTAssertTrue(alert.buttons["Quit Match"].exists)
        return alert
    }

    func testLeaveAlertStayKeepsTheGame() {
        let alert = openLeaveAlert()
        alert.buttons["Stay"].tap()
        waitForAbsence(alert)
        XCTAssertTrue(gameCanvas.exists)
        XCTAssertTrue(element("attackGetReady.view").exists, "the round has not started")
    }

    func testLeaveAlertLeaveReturnsToMenuKeepingTheMatch() {
        let alert = openLeaveAlert()
        alert.buttons["Leave"].tap()
        assertBackOnMenu()
        XCTAssertTrue(app.buttons["attack.pending.demo.pending"].exists)
    }

    func testLeaveAlertQuitMatchReturnsToMenu() {
        let alert = openLeaveAlert()
        alert.buttons["Quit Match"].tap()
        assertBackOnMenu()
    }
}
