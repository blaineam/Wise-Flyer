//
//  SuiteUITests.swift
//  WiseFlyerUITests
//
//  The Miller Suite screen against the local StoreKit store in Suite.storekit.
//

import StoreKitTest
import XCTest

final class SuiteScreenUITests: WiseFlyerUITestCase {

    func testSuiteScreenShowsAllPlans() throws {
        let session = try SKTestSession(configurationFileNamed: "Suite")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true

        launch(bestScore: 17, ["-UITestSuiteStore", "YES", "-UITestRoute", "about"])
        waitForExistence(app.navigationBars["About Wise Flyer"])

        // The row is last in the list, and appears once the products load.
        let row = app.buttons["about.suiteRow"]
        var swipes = 0
        while !row.waitForExistence(timeout: 3) || !row.isHittable {
            guard swipes < 6 else { break }
            app.swipeUp()
            swipes += 1
        }
        waitForHittable(row)
        row.tap()

        let plans = [
            ("suite.monthly", "14.99"), ("suite.yearly", "119.99"),
            ("ultimate.monthly", "17.99"), ("ultimate.yearly", "149.99"),
            ("ultimate.lifetime", "499.99"),
        ]
        for (suffix, price) in plans {
            let plan = app.buttons["suite.plan.com.cenode.TechyOwlFlyer.suite.\(suffix)"]
            waitForExistence(plan)
            XCTAssertTrue(plan.label.contains(price), "\(suffix) shows \(price): \(plan.label)")
        }
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "suite.plan."))
        XCTAssertEqual(rows.count, 5)

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "suite-screen"
        shot.lifetime = .keepAlways
        add(shot)

        for identifier in ["suite.buy", "suite.restore", "suite.redeem", "suite.note", "suite.terms", "suite.privacy"] {
            waitForExistence(element(identifier))
        }
    }
}
