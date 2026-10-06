//
//  AttackMenuUITests.swift
//  WiseFlyerUITests
//
//  The Attack menu sheet with UI-test fixtures: Riley (your turn, round 3,
//  beat 14), Jordan (your match point), Morgan (their match point), Sam (you
//  go first) and Casey (waiting on them, your score 12).
//

import XCTest

final class AttackMenuUITests: WiseFlyerUITestCase {

    private func pendingRow(_ id: String) -> XCUIElement { app.buttons["attack.pending.\(id)"] }

    func testAttackButtonOpensMenuListingFixturesThenCloses() {
        launchToGetReady()
        attackButton.tap()
        waitForExistence(attackMenu)

        XCTAssertTrue(text("ATTACK").exists)
        XCTAssertTrue(text("Challenge friends to a SKATE-style battle!").exists)
        let findMatch = app.buttons["attack.findMatchButton"]
        XCTAssertTrue(findMatch.isEnabled, "Find Match enabled when signed in")
        XCTAssertFalse(app.staticTexts["attack.signedOutNotice"].exists)

        XCTAssertEqual(app.staticTexts["attack.section.yourTurn"].label, "YOUR TURN")
        let riley = pendingRow("demo.pending")
        XCTAssertTrue(riley.label.contains("vs Riley"), riley.label)
        XCTAssertTrue(riley.label.contains("Round 3"), riley.label)
        XCTAssertTrue(pendingRow("demo.jordan").label.contains("vs Jordan"))
        XCTAssertTrue(pendingRow("demo.morgan").label.contains("vs Morgan"))
        XCTAssertTrue(pendingRow("demo.sam").label.contains("Round 1"))

        XCTAssertEqual(app.staticTexts["attack.section.waiting"].label, "WAITING FOR OPPONENT")
        let casey = element("attack.waiting.demo.waiting")
        XCTAssertTrue(casey.label.contains("vs Casey"), casey.label)
        XCTAssertTrue(casey.label.contains("Round 2 • Your score: 12"), casey.label)

        XCTAssertEqual(app.staticTexts["attack.howToPlay"].label, "HOW TO PLAY")
        XCTAssertTrue(anyElement(labelContaining: "First to spell ATTACK loses!").exists)
        XCTAssertTrue(anyElement(labelContaining: "Fail to beat the score = get a letter.").exists)
        XCTAssertTrue(anyElement(labelContaining: "Take turns trying to beat each other's score.").exists)

        app.buttons["attack.closeButton"].tap()
        waitForAbsence(attackMenu)
        waitForHittable(attackButton)
        XCTAssertEqual(canvas.value as? String, "ready", "closing the menu never starts a round")
    }

    func testSignedOutShowsNoticeAndDisablesFindMatch() {
        launchToAttackMenu(["-UITestGameCenter", "signedOut"])
        XCTAssertEqual(app.staticTexts["attack.signedOutNotice"].label, "Sign in to Game Center to play")
        XCTAssertFalse(app.buttons["attack.findMatchButton"].isEnabled)
        XCTAssertFalse(app.staticTexts["attack.section.yourTurn"].exists)
        XCTAssertFalse(app.staticTexts["attack.section.waiting"].exists)
        XCTAssertTrue(app.staticTexts["attack.howToPlay"].exists)
    }

    func testNoMatchesShowsNoSections() {
        launchToAttackMenu(["-UITestAttackFixtures", "empty"])
        XCTAssertTrue(app.buttons["attack.findMatchButton"].isEnabled)
        XCTAssertFalse(app.staticTexts["attack.section.yourTurn"].exists)
        XCTAssertFalse(app.staticTexts["attack.section.waiting"].exists)
        XCTAssertFalse(app.staticTexts["attack.signedOutNotice"].exists)
    }

    /// Cancel opens no match; Find Match again and create one, and it opens
    /// with you going first.
    func testMatchmakerCancelThenCreateOpensMatchGoingFirst() {
        launchToAttackMenu()
        app.buttons["attack.findMatchButton"].tap()
        waitForExistence(element("attack.matchmaker.stub"))
        app.buttons["attack.matchmaker.cancel"].tap()
        waitForAbsence(element("attack.matchmaker.stub"))
        waitForHittable(app.buttons["attack.findMatchButton"])
        XCTAssertFalse(element("attackGame.canvas").exists, "cancel opens no match")

        app.buttons["attack.findMatchButton"].tap()
        waitForExistence(element("attack.matchmaker.stub"))
        app.buttons["attack.matchmaker.createDemo"].tap()
        waitForExistence(element("attackGame.canvas"))
        waitForExistence(app.staticTexts["attackGetReady.goFirst"])
        XCTAssertEqual(app.staticTexts["attackGetReady.goFirst"].label, "YOU GO FIRST!")
        XCTAssertTrue(app.staticTexts["attackHUD.setScore"].exists, "HUD asks you to set the score")
        XCTAssertEqual(element("attackHUD.opponentLetters").value as? String, "0")
    }

    func testOpenFailureShowsErrorThatTapClears() {
        launchToAttackMenu(route: "attackError")
        pendingRow("demo.pending").tap()
        let error = element("attack.errorMessage")
        waitForExistence(error)
        XCTAssertEqual(error.label, "Failed to load match")
        XCTAssertFalse(element("attackGame.canvas").exists)

        error.tap()
        waitForAbsence(error)
    }

    // MARK: - Quit Match? alert

    /// Cancel keeps Riley; Quit removes only Riley; quitting Casey, the only
    /// waiting match, removes the Waiting section.
    func testQuitAlertCancelThenQuitPendingAndWaitingMatches() {
        launchToAttackMenu()
        app.buttons["attack.pending.demo.pending.quit"].tap()
        var alert = app.alerts["Quit Match?"]
        waitForExistence(alert)
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "against Riley")).firstMatch.exists)
        alert.buttons["Cancel"].tap()
        waitForAbsence(alert)
        XCTAssertTrue(pendingRow("demo.pending").exists)

        app.buttons["attack.pending.demo.pending.quit"].tap()
        alert = app.alerts["Quit Match?"]
        waitForExistence(alert)
        alert.buttons["Quit"].tap()
        waitForAbsence(pendingRow("demo.pending"))
        XCTAssertTrue(pendingRow("demo.jordan").exists, "only the quit match goes")

        app.buttons["attack.waiting.demo.waiting.quit"].tap()
        alert = app.alerts["Quit Match?"]
        waitForExistence(alert)
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "against Casey")).firstMatch.exists)
        alert.buttons["Quit"].tap()
        waitForAbsence(element("attack.waiting.demo.waiting"))
        waitForAbsence(app.staticTexts["attack.section.waiting"])
        XCTAssertEqual(app.staticTexts["attack.section.yourTurn"].label, "YOUR TURN", "other matches remain")
    }
}
