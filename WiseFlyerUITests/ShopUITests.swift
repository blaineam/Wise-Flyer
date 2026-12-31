//
//  ShopUITests.swift
//  WiseFlyerUITests
//
//  Everything the game sells, bought in Apple's local test store
//  (Suite.storekit): the free limit, the packs, the plans screen, Player Won
//  and Ultimate, and Restore.
//

import StoreKitTest
import XCTest

final class ShopUITests: WiseFlyerUITestCase {
    private let prefix = "com.cenode.TechyOwlFlyer."

    private func store() throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "Suite")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
    }

    /// A new player (no best score) with the local store.
    private func launchShop(_ route: String) {
        launch(bestScore: 0, ["-UITestSuiteStore", "YES", "-UITestRoute", route])
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func scrollTo(_ target: XCUIElement, in scroll: XCUIElement? = nil, swipes: Int = 12) {
        var left = swipes
        while !(target.exists && target.isHittable), left > 0 {
            (scroll ?? app).swipeUp(velocity: .slow)
            left -= 1
        }
        waitForHittable(target)
    }

    /// Brings something on the plans screen to where a tap lands on it. The buy panel (its choices, then the button)
    /// lies over the bottom of the page on a phone; on a wide screen the choices have a column of their own.
    private func scrollOnPlans(to target: XCUIElement) {
        waitForExistence(target)
        let buy = app.buttons["SuiteShowcaseBuy"]
        waitForExistence(buy)
        for _ in 0..<24 {
            let page = element("SuiteShowcasePage").frame
            let f = target.frame
            let beside = buy.frame.minX >= page.maxX
            let choices = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'SuiteOffer.'"))
            let panelTop = choices.allElementsBoundByIndex.map(\.frame.minY).reduce(buy.frame.minY, min)
            let inSidebar = beside && f.midX > page.maxX
            let bottom = inSidebar ? buy.frame.minY - 20 : beside ? page.maxY - 40 : panelTop - 40
            let top = page.minY + 90
            let x = inSidebar ? buy.frame.minX + 4 : page.minX + 12
            let room = bottom - top - 20
            let distance: CGFloat
            if f.midY > bottom { distance = -min(f.midY - bottom + 60, room) }
            else if f.midY < top { distance = min(top - f.midY + 60, room) }
            else { break }
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: x, dy: distance < 0 ? bottom - 10 : top + 10))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        waitForHittable(target)
    }

    private func bought(_ session: SKTestSession, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            session.allTransactions().contains { $0.productIdentifier == id }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: timeout), .completed, "\(id) was not bought", file: file, line: line)
    }

    // MARK: The free limit

    func testBuyingEndlessLevelsFliesOnFromLevel25() throws {
        let session = try store()
        launchShop("levelLimit")
        waitForExistence(element("limit.screen"))
        waitForValue(canvas, "held")
        XCTAssertEqual(app.staticTexts["limit.title"].label, "Level 25!")
        let buy = app.buttons["limit.buyEndless"]
        waitFor(buy, NSPredicate(format: "label CONTAINS %@", "4.99"), "showed its price")
        shot("level-limit")
        scrollTo(buy)
        buy.tap()
        bought(session, prefix + "endless")
        waitForAbsence(element("limit.screen"))
        waitForExistence(element("limit.flyOn"))
        tapCanvas()
        waitForAbsence(element("limit.flyOn"))
    }

    func testLandingKeepsTheFlight() throws {
        launch(bestScore: 17, ["-UITestRoute", "levelLimit"])
        waitForExistence(element("limit.screen"))
        let land = app.buttons["limit.land"]
        scrollTo(land)
        land.tap()
        waitForExistence(gameOver)
        XCTAssertEqual(app.staticTexts["gameOver.score"].label, "25")
        XCTAssertEqual(app.staticTexts["gameOver.best"].label, "25")
        XCTAssertEqual(element("gameOver.medal").value as? String, "medal_silver")
    }

    @MainActor
    func testRestoreBringsEndlessLevelsBack() async throws {
        let session = try store()
        try await session.buyProduct(identifier: prefix + "endless")
        launchShop("levelLimit")
        // Owned already, so the round is free to go on without asking.
        waitForExistence(element("limit.flyOn"))
        XCTAssertFalse(element("limit.screen").exists)
    }

    // MARK: Looks

    func testTryAPackThenBuyAndWearIt() throws {
        let session = try store()
        launchShop("looks")
        waitForExistence(element("looks.screen"))
        let coral = app.buttons["looks.item.map.coral"]
        scrollTo(coral)
        XCTAssertEqual(coral.value as? String, "Locked")
        coral.tap()
        waitForExistence(element("looks.trying"))
        let buy = app.buttons["looks.buyPack"]
        waitFor(buy, NSPredicate(format: "label CONTAINS %@", "1.99"), "showed its price")
        shot("looks-map")
        waitForHittable(buy)
        buy.tap()
        bought(session, prefix + "pack.coral")
        waitForValue(coral, "Yours")
        waitFor(coral, NSPredicate(format: "selected == true"), "was put on")
        waitForAbsence(buy)
        XCTAssertTrue(element("looks.shuffle").exists, "two maps can be shuffled")
    }

    func testEveryKindOfLookIsListed() {
        launch(bestScore: 0, ["-UITestRoute", "looks", "-UITestAccess", "trails"])
        waitForExistence(element("looks.screen"))
        for (kind, item) in [("bird", "bird.owl_midnight"), ("pipes", "pipes.candy"), ("trail", "trail.feathers"), ("fireworks", "fireworks.hearts"), ("map", "map.aurora")] {
            app.buttons["looks.kind.\(kind)"].tap()
            let tile = app.buttons["looks.item.\(item)"]
            waitForExistence(tile)
            XCTAssertEqual(tile.value as? String, kind == "trail" ? "Yours" : "Locked", item)
            shot("looks-\(kind)")
        }
        app.buttons["looks.close"].tap()
        waitForAbsence(element("looks.screen"))
        waitForHittable(app.buttons["hud.looksButton"])
    }

    func testLooksOpensFromTheGame() {
        launchToGetReady()
        app.buttons["hud.looksButton"].tap()
        waitForExistence(element("looks.screen"))
        XCTAssertEqual(canvas.value as? String, "ready", "the tap did not start a round")
    }

    // MARK: Plans

    func testPlansScreenSellsEverything() throws {
        let session = try store()
        launchShop("paywall")
        waitForExistence(app.buttons["SuiteOffer.\(prefix)everything"])
        waitForExistence(app.buttons["SuiteOffer.\(prefix)endless"])
        XCTAssertTrue(app.buttons["SuiteOffer.\(prefix)everything"].label.contains("14.99"))
        shot("plans-top")
        app.buttons["SuiteShowcaseBuy"].tap()
        bought(session, prefix + "everything")
        waitForAbsence(app.buttons["SuiteShowcaseBuy"])
    }

    func testPlansScreenSellsEndlessLevelsAlone() throws {
        let session = try store()
        launchShop("paywall")
        let endless = app.buttons["SuiteOffer.\(prefix)endless"]
        waitForHittable(endless)
        endless.tap()
        app.buttons["SuiteShowcaseBuy"].tap()
        bought(session, prefix + "endless")
    }

    /// Each pack can be bought on the plans screen, for the review pictures and the reviewer.
    func testPlansScreenListsEveryPack() throws {
        _ = try store()
        launchShop("paywall")
        waitForExistence(app.buttons["SuiteOffer.\(prefix)everything"])
        for pack in ["owlcolors", "aurora", "space"] {
            let tile = element("SuitePack.\(prefix)pack.\(pack)")
            scrollOnPlans(to: tile)
            shot("plans-\(pack)")
        }
    }

    func testMillerSuiteIsSoldHereToo() throws {
        let session = try store()
        launchShop("paywall")
        waitForExistence(app.buttons["SuiteOffer.\(prefix)everything"])
        let suite = element("SuiteBundle.suite")
        scrollOnPlans(to: suite)
        suite.tap()
        for (plan, price) in [("monthly", "14.99"), ("yearly", "119.99")] {
            let offer = app.buttons["SuiteOffer.\(prefix)suite.suite.\(plan)"]
            waitForExistence(offer)
            XCTAssertTrue(offer.label.contains(price), offer.label)
        }
        shot("plans-millersuite")
        app.buttons["SuiteOffer.\(prefix)suite.suite.monthly"].tap()
        waitForExistence(element("SuiteRenewalLine"))
        app.buttons["SuiteShowcaseBuy"].tap()
        bought(session, prefix + "suite.suite.monthly")
    }

    func testPlayerWonAndUltimate() throws {
        let session = try store()
        launchShop("paywall")
        waitForExistence(app.buttons["SuiteOffer.\(prefix)everything"])
        let ultimate = element("SuiteBundle.ultimate")
        scrollOnPlans(to: ultimate)
        shot("plans-bundles")
        ultimate.tap()
        for (plan, price) in [("monthly", "17.99"), ("yearly", "149.99"), ("lifetime", "499.99")] {
            let offer = app.buttons["SuiteOffer.\(prefix)suite.ultimate.\(plan)"]
            waitForExistence(offer)
            XCTAssertTrue(offer.label.contains(price), offer.label)
        }
        shot("plans-ultimate")
        app.buttons["SuiteShowcaseBack"].tap()
        let playerWon = element("SuiteBundle.playerwon")
        scrollOnPlans(to: playerWon)
        playerWon.tap()
        let monthly = app.buttons["SuiteOffer.\(prefix)suite.playerwon.monthly"]
        waitForHittable(monthly)
        XCTAssertTrue(app.buttons["SuiteOffer.\(prefix)suite.playerwon.yearly"].exists)
        shot("plans-playerwon")
        monthly.tap()
        waitForExistence(element("SuiteRenewalLine"))
        app.buttons["SuiteShowcaseBuy"].tap()
        bought(session, prefix + "suite.playerwon.monthly")
    }

    /// The support note, the free note and the links App Review looks for.
    func testPlansScreenHasTheSmallPrint() throws {
        _ = try store()
        launchShop("paywall")
        waitForExistence(app.buttons["SuiteShowcaseBuy"])
        waitForExistence(app.buttons["SuiteShowcaseRestore"])
        waitForExistence(app.buttons["SuiteRedeemOfferCode"])
        scrollTo(anyElement(labelContaining: "the app keeps working either way"))
        waitForExistence(element("SuiteShowcaseFree"))
    }

    @MainActor
    func testAPlayerWonMemberHasEverything() async throws {
        let session = try store()
        try await session.buyProduct(identifier: prefix + "suite.playerwon.yearly")
        launchShop("looks")
        waitForValue(app.buttons["looks.item.map.space"], "Yours")
        XCTAssertFalse(app.buttons["looks.seeAll"].exists)
    }

    func testTitleScreenLeadsToThePlans() {
        launch(bestScore: 0, [])
        let button = app.buttons["SuitePlansButton"]
        waitForHittable(button)
        XCTAssertEqual(button.label, "Packs and plans")
        shot("title-plans-button")
        button.tap()
        waitForExistence(element("SuiteShowcaseHeadline"))
    }

    func testAboutLeadsToThePlans() {
        launch(bestScore: 17, ["-UITestRoute", "about"])
        let row = app.buttons["about.plansRow"]
        waitForHittable(row)
        row.tap()
        waitForExistence(element("SuiteShowcaseHeadline"))
    }

    func testOwnersSeeAThankYou() {
        launch(bestScore: 17, ["-UITestRoute", "about", "-UITestAccess", "everything"])
        waitForExistence(element("about.everythingIsYours"))
    }
}
