//
//  UITestSupport.swift
//  WiseFlyerUITests
//
//  Shared launch + wait helpers. Every launch runs the app in its DEBUG-only
//  UI-test mode (`-UITestMode YES`): isolated, wiped UserDefaults, no Game
//  Center, no music, animations off, seeded pipes and fictional attack
//  matches. Nothing here depends on the network, an Apple ID or a Game
//  Center account. Waits are condition-based; there are no sleeps.
//

import XCTest

class WiseFlyerUITestCase: XCTestCase {

    var app: XCUIApplication!

    /// Generous: the shared build machine is often heavily loaded.
    let timeout: TimeInterval = 20

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Launch

    /// Launches in UI-test mode with a seeded local best score.
    func launch(bestScore: Int = 17, _ extra: [String] = []) {
        app.launchArguments = [
            "-UITestMode", "YES",
            "-UITestBestScore", String(bestScore),
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ] + extra
        app.launch()
    }

    /// Launches and waits for the Get Ready screen with its HUD.
    func launchToGetReady(bestScore: Int = 17, _ extra: [String] = [],
                          file: StaticString = #filePath, line: UInt = #line) {
        launch(bestScore: bestScore, extra)
        waitForValue(canvas, "ready", file: file, line: line)
        waitForHittable(attackButton, file: file, line: line)
    }

    /// Launches straight into the Attack menu (the `attack` route, or another
    /// route that opens it, such as `attackError`).
    func launchToAttackMenu(route: String = "attack", _ extra: [String] = [],
                            file: StaticString = #filePath, line: UInt = #line) {
        launch(bestScore: 17, ["-UITestRoute", route] + extra)
        waitForExistence(attackMenu, file: file, line: line)
    }

    // MARK: - Elements

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    var canvas: XCUIElement { element("game.canvas") }
    var attackButton: XCUIElement { app.buttons["hud.attackButton"] }
    var aboutButton: XCUIElement { app.buttons["hud.aboutButton"] }
    var getReady: XCUIElement { element("getReady.overlay") }
    var gameOver: XCUIElement { element("gameOver.overlay") }
    var attackMenu: XCUIElement { element("attack.menu") }

    /// A static text whose label matches exactly.
    func text(_ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Any element whose label contains `fragment`.
    func anyElement(labelContaining fragment: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    // MARK: - Actions

    /// Taps open sky: clear of the HUD corner and of the Game Over panel and
    /// its Rankings button (one flap, or one restart).
    func tapCanvas() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.22)).tap()
    }

    // MARK: - Waits

    func waitFor(_ object: XCUIElement, _ predicate: NSPredicate, _ what: String,
                 timeout: TimeInterval? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let exp = XCTNSPredicateExpectation(predicate: predicate, object: object)
        let result = XCTWaiter.wait(for: [exp], timeout: timeout ?? self.timeout)
        guard result != .completed else { return }
        // Say what the element looked like when the wait gave up.
        let state = object.exists
            ? "exists, value \(String(describing: object.value)), hittable \(object.isHittable)"
            : "does not exist"
        XCTFail("\(object) never \(what) (\(state))", file: file, line: line)
    }

    func waitForExistence(_ element: XCUIElement, timeout: TimeInterval? = nil,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout ?? self.timeout),
                      "\(element) never appeared", file: file, line: line)
    }

    func waitForAbsence(_ element: XCUIElement, timeout: TimeInterval? = nil,
                        file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, NSPredicate(format: "exists == false"), "went away",
                timeout: timeout, file: file, line: line)
    }

    func waitForHittable(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, NSPredicate(format: "exists == true AND hittable == true"), "became hittable",
                file: file, line: line)
    }

    func waitForNotHittable(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, NSPredicate(format: "exists == false OR hittable == false"), "stopped being hittable",
                file: file, line: line)
    }

    func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval? = nil,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, NSPredicate(format: "value == %@", value), "had value \"\(value)\"",
                timeout: timeout, file: file, line: line)
    }

    func waitForLabel(_ element: XCUIElement, _ label: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, NSPredicate(format: "label == %@", label), "had label \"\(label)\"",
                file: file, line: line)
    }
}
