//
//  AboutUITests.swift
//  WiseFlyerUITests
//
//  The (i) About sheet: MillerKit's support and rating sections. The rows
//  open Mail / the App Store, so they are asserted, never tapped.
//

import XCTest

final class AboutUITests: WiseFlyerUITestCase {

    private func openAbout() {
        launchToGetReady()
        aboutButton.tap()
        waitForExistence(app.navigationBars["About Wise Flyer"])
    }

    func testAboutShowsSupportAndRatingRows() {
        openAbout()
        for title in ["Report an Issue", "Suggest a Feature", "Ask a Question"] {
            XCTAssertTrue(app.buttons[title].exists, "\(title) row")
        }
        XCTAssertTrue(anyElement(labelContaining: "Rate Wise Flyer").exists, "rate row")
        XCTAssertTrue(anyElement(labelContaining: "My Other Apps").exists, "other apps row")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Feedback & Support")).firstMatch.exists,
                      "support section header")
        XCTAssertTrue(app.buttons["about.doneButton"].exists)
    }

    func testDoneDismissesWithoutStartingARound() {
        openAbout()
        app.buttons["about.doneButton"].tap()
        waitForAbsence(app.navigationBars["About Wise Flyer"])
        // Had the (i) tap leaked into SpriteKit the owl would be flying.
        waitForValue(canvas, "ready")
        waitForHittable(aboutButton)
        XCTAssertTrue(getReady.exists)
    }

    func testAboutThenAttackPresentsTheAttackMenu() {
        // Regression: two sheet modifiers on one view meant only the first
        // ever presented.
        openAbout()
        app.buttons["about.doneButton"].tap()
        waitForAbsence(app.navigationBars["About Wise Flyer"])
        waitForHittable(attackButton)
        attackButton.tap()
        waitForExistence(attackMenu)
        XCTAssertTrue(app.staticTexts["attack.howToPlay"].exists)
    }

    func testAboutRouteOpensSheetDirectly() {
        launch(bestScore: 17, ["-UITestRoute", "about"])
        waitForExistence(app.navigationBars["About Wise Flyer"])
        XCTAssertTrue(app.buttons["Report an Issue"].exists)
    }
}
