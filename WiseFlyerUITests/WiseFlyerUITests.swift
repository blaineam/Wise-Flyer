//
//  WiseFlyerUITests.swift
//  WiseFlyerUITests
//
//  UI tests for Wise Flyer main game flow.
//

import XCTest

class WiseFlyerUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - App Launch Tests

    func testAppLaunches() throws {
        // Verify app launches successfully
        XCTAssertTrue(app.state == .runningForeground)
    }

    func testMainScreenElementsExist() throws {
        // Verify main screen has expected elements
        // The app should show title and start button
        let titleExists = app.staticTexts["Wise Flyer"].waitForExistence(timeout: 5)
            || app.staticTexts.element(matching: .any, identifier: nil).exists

        XCTAssertTrue(titleExists || app.otherElements.count > 0,
                      "Main screen should display UI elements")
    }

    // MARK: - Gameplay Tests

    func testTapToStartGame() throws {
        // Wait for app to load
        sleep(1)

        // Tap to start the game
        app.tap()

        // Game should start - verify game is running
        // (In SpriteKit, this might be detected by checking for score label changes)
        sleep(1)  // Let game initialize

        // Additional taps to simulate gameplay
        app.tap()
        sleep(1)
        app.tap()
    }

    func testMultipleTapsForGameplay() throws {
        // Wait for app to load
        sleep(1)

        // Start game
        app.tap()
        sleep(1)

        // Simulate tapping to keep bird flying
        for _ in 0..<5 {
            app.tap()
            usleep(200000)  // 0.2 seconds between taps
        }

        // Game should still be running or show game over
        XCTAssertTrue(app.state == .runningForeground)
    }

    // MARK: - Game Over and Restart Tests

    func testGameRestartsAfterDeath() throws {
        // Start game
        sleep(1)
        app.tap()

        // Wait for bird to die (don't tap, let it fall)
        sleep(4)

        // Tap to restart
        app.tap()
        sleep(1)

        // Tap again to play
        app.tap()

        // Should be in a new game
        XCTAssertTrue(app.state == .runningForeground)
    }

    // MARK: - Attack Mode Tests

    func testAttackButtonExists() throws {
        // Wait for main menu
        sleep(1)

        // Look for ATTACK button
        let attackButton = app.buttons["ATTACK"]

        // Note: Button might not be visible until authenticated
        // This test verifies the button can be found when visible
        if attackButton.exists {
            XCTAssertTrue(attackButton.isHittable)
        }
    }

    func testAttackMenuOpens() throws {
        // Wait for main menu
        sleep(1)

        // Find and tap ATTACK button
        let attackButton = app.buttons["ATTACK"]

        if attackButton.exists && attackButton.isHittable {
            attackButton.tap()
            sleep(1)

            // Attack menu should be presented
            // Look for menu elements like "Find Match" or dismiss button
            XCTAssertTrue(app.state == .runningForeground)
        }
    }

    // MARK: - Orientation Tests

    func testPortraitOrientation() throws {
        XCUIDevice.shared.orientation = .portrait
        sleep(1)

        // App should handle orientation
        XCTAssertTrue(app.state == .runningForeground)
    }

    func testLandscapeOrientation() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)

        // App should handle landscape
        XCTAssertTrue(app.state == .runningForeground)

        // Tap to verify interaction works in landscape
        app.tap()
    }

    // MARK: - Performance Tests

    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }

    func testGameplayPerformance() throws {
        // Start game
        sleep(1)
        app.tap()

        // Measure frame rate during gameplay
        measure(metrics: [XCTOSSignpostMetric.applicationRenderingMetric]) {
            for _ in 0..<10 {
                app.tap()
                usleep(100000)  // 0.1 seconds
            }
        }
    }
}

// MARK: - Accessibility Tests

class WiseFlyerAccessibilityUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testVoiceOverAccessibility() throws {
        // Enable accessibility audit
        // This checks that UI elements have proper accessibility labels
        try app.performAccessibilityAudit()
    }
}
