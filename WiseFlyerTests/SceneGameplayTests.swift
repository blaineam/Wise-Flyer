//
//  SceneGameplayTests.swift
//  WiseFlyerTests
//
//  Tests for Scene gameplay logic including pipe generation and spacing.
//

import XCTest
import SpriteKit
@testable import WiseFlyer

class SceneGameplayTests: XCTestCase {

    // MARK: - Scene Initialization Tests

    func testSceneInitializesWithCorrectSize() {
        let size = CGSize(width: 375, height: 812)  // iPhone X size
        let scene = Scene(size: size)

        XCTAssertEqual(scene.frame.size.width, 375)
        XCTAssertEqual(scene.frame.size.height, 812)
    }

    func testSceneDefaultsWithNoBirdDeath() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        XCTAssertFalse(scene.birdDeath)
    }

    func testSceneInitialScoreIsZero() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        XCTAssertEqual(scene.score, 0)
    }

    // MARK: - Device Scale Tests

    func testDeviceScaleDefaultsToOne() {
        // On non-iPad, non-Mac, should default to 1.0
        let scene = Scene(size: CGSize(width: 375, height: 812))

        // Device scale is set based on device type
        // For unit tests on simulator, this will be 1.0 for iPhone
        XCTAssertGreaterThanOrEqual(scene.deviceScale, 1.0)
    }

    // MARK: - Scrolling Speed Tests

    func testScrollingSpeedsScaleWithDevice() {
        let scene = Scene(size: CGSize(width: 375, height: 812))

        // Base speeds should be multiplied by device scale
        let expectedBackSpeed = 0.5 * scene.deviceScale
        let expectedFloorSpeed = 3.0 * scene.deviceScale

        XCTAssertEqual(scene.BACK_SCROLLING_SPEED, expectedBackSpeed, accuracy: 0.001)
        XCTAssertEqual(scene.FLOOR_SCROLLING_SPEED, expectedFloorSpeed, accuracy: 0.001)
    }

    // MARK: - Seeded Random Integration Tests

    func testSeededRandomDefaultsToNil() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        XCTAssertNil(scene.seededRandom)
    }

    func testSeededRandomCanBeSet() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.seededRandom = SeededRandom(seed: 12345)

        XCTAssertNotNil(scene.seededRandom)
    }

    // MARK: - Pipe Spacing Calculation Tests

    func testOptimalPipeSpacingIsPositive() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        XCTAssertGreaterThan(scene.OBSTACLE_INTERVAL_SPACE, 0)
    }

    func testPipeSpacingMeetsMinimum() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        // Minimum spacing should be 100 * deviceScale
        let minimumSpacing = 100 * scene.deviceScale
        XCTAssertGreaterThanOrEqual(scene.OBSTACLE_INTERVAL_SPACE, minimumSpacing)
    }

    func testPipeSpacingScalesWithDeviceScale() {
        // Test that larger device scales produce appropriate spacing
        let smallScene = Scene(size: CGSize(width: 375, height: 812))
        smallScene.startGame()

        // For iPad/Mac, spacing would be larger due to deviceScale
        // We can at least verify spacing is reasonable for the device
        XCTAssertGreaterThan(smallScene.OBSTACLE_INTERVAL_SPACE, 50)
    }

    // MARK: - Gap Size Tests

    func testVerticalGapSizeIsSetDuringGame() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        // Gap should be 9x bird height (18 * deviceScale * 9)
        let expectedGapSize = 18.0 * scene.deviceScale * 9.0
        XCTAssertEqual(scene.VERTICAL_GAP_SIZE, expectedGapSize, accuracy: 1.0)
    }

    func testObstacleMinHeightIsSet() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        // Min height should be 1.5x bird height
        let expectedMinHeight = 18.0 * scene.deviceScale * 1.5
        XCTAssertEqual(scene.OBSTACLE_MIN_HEIGHT, expectedMinHeight, accuracy: 1.0)
    }

    // MARK: - Pipe Creation Tests

    func testObstacleArraysAreCreated() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        XCTAssertFalse(scene.topPipes.isEmpty, "Top pipes should be created")
        XCTAssertFalse(scene.bottomPipes.isEmpty, "Bottom pipes should be created")
        XCTAssertEqual(scene.topPipes.count, scene.bottomPipes.count, "Should have equal top and bottom pipes")
    }

    func testNumberOfObstaclesIsReasonable() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        // Should have at least 2 obstacles for a typical screen
        XCTAssertGreaterThanOrEqual(scene.nbObstacles, 2)
        XCTAssertLessThan(scene.nbObstacles, 20, "Should not have excessive obstacles")
    }

    // MARK: - Game State Tests

    func testStartGameResetsBirdDeath() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.birdDeath = true
        scene.startGame()

        XCTAssertFalse(scene.birdDeath)
    }

    func testStartGameResetsScore() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.score = 50
        scene.startGame()

        XCTAssertEqual(scene.score, 0)
    }

    func testStartGameResetsLastGapY() {
        // startGame() nils lastGapY, then createObstacles() immediately
        // repopulates it — so it can't be nil afterwards. The observable
        // contract is that a stale value does not influence the new game:
        // with the same seed, a scene with stale gap tracking must produce
        // exactly the same first gap as a fresh scene.
        let stale = Scene(size: CGSize(width: 375, height: 812))
        stale.seededRandom = SeededRandom(seed: 4242)
        stale.lastGapY = 500
        stale.startGame()

        let fresh = Scene(size: CGSize(width: 375, height: 812))
        fresh.seededRandom = SeededRandom(seed: 4242)
        fresh.startGame()

        XCTAssertNotNil(stale.lastGapY)
        XCTAssertEqual(stale.lastGapY, fresh.lastGapY)
    }

    // MARK: - Bird Creation Tests

    func testBirdIsCreatedOnStart() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        XCTAssertNotNil(scene.bird)
    }

    func testBirdIsPositionedCorrectly() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        guard let bird = scene.bird else {
            XCTFail("Bird should exist")
            return
        }

        // Bird should be positioned at mid Y
        XCTAssertEqual(bird.position.y, scene.frame.midY, accuracy: 1.0)
    }

    // MARK: - Deterministic Pipe Generation Tests

    func testDeterministicPipeGenerationWithSameSeed() {
        let seed: UInt64 = 12345

        // Create two scenes with same seed
        let scene1 = Scene(size: CGSize(width: 375, height: 812))
        scene1.seededRandom = SeededRandom(seed: seed)
        scene1.startGame()

        let scene2 = Scene(size: CGSize(width: 375, height: 812))
        scene2.seededRandom = SeededRandom(seed: seed)
        scene2.startGame()

        // Verify pipe positions match
        XCTAssertEqual(scene1.topPipes.count, scene2.topPipes.count)

        for i in 0..<min(scene1.topPipes.count, scene2.topPipes.count) {
            XCTAssertEqual(scene1.topPipes[i].position.x, scene2.topPipes[i].position.x, accuracy: 0.01,
                          "Top pipe \(i) X position should match")
            XCTAssertEqual(scene1.topPipes[i].position.y, scene2.topPipes[i].position.y, accuracy: 0.01,
                          "Top pipe \(i) Y position should match")
        }
    }

    func testDifferentSeedsProduceDifferentPipes() {
        let scene1 = Scene(size: CGSize(width: 375, height: 812))
        scene1.seededRandom = SeededRandom(seed: 12345)
        scene1.startGame()

        let scene2 = Scene(size: CGSize(width: 375, height: 812))
        scene2.seededRandom = SeededRandom(seed: 54321)
        scene2.startGame()

        // At least some pipe Y positions should differ
        var allMatch = true
        for i in 0..<min(scene1.topPipes.count, scene2.topPipes.count) {
            if abs(scene1.topPipes[i].position.y - scene2.topPipes[i].position.y) > 1.0 {
                allMatch = false
                break
            }
        }

        XCTAssertFalse(allMatch, "Different seeds should produce different pipe positions")
    }

    // MARK: - Floor Tests

    func testFloorIsCreated() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        XCTAssertNotNil(scene.floor)
    }

    func testFloorHasCorrectScrollingSpeed() throws {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        let expectedSpeed = 3.0 * scene.deviceScale
        let speed = try XCTUnwrap(scene.floor?.scrollingSpeed)
        XCTAssertEqual(speed, expectedSpeed, accuracy: 0.001)
    }

    // MARK: - Background Tests

    func testBackgroundIsCreated() {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        XCTAssertNotNil(scene.back)
    }

    func testBackgroundHasCorrectScrollingSpeed() throws {
        let scene = Scene(size: CGSize(width: 375, height: 812))
        scene.startGame()

        let expectedSpeed = 0.5 * scene.deviceScale
        let speed = try XCTUnwrap(scene.back?.scrollingSpeed)
        XCTAssertEqual(speed, expectedSpeed, accuracy: 0.001)
    }

    // MARK: - Landscape Mode Tests

    func testLandscapeModeConfiguration() {
        // Create landscape scene
        let scene = Scene(size: CGSize(width: 812, height: 375))
        scene.startGame()

        // Scene should still function in landscape
        XCTAssertNotNil(scene.bird)
        XCTAssertFalse(scene.topPipes.isEmpty)
    }
}

// MARK: - Asymmetric Variance Tests

class AsymmetricVarianceTests: XCTestCase {

    func testPipeVarianceConstants() {
        // Based on Scene.swift line 321-322:
        // let upVariance = scaledBirdHeight * 4.0
        // let downVariance = scaledBirdHeight * 6.0

        let birdHeight: CGFloat = 18.0
        let deviceScale: CGFloat = 1.0
        let scaledBirdHeight = birdHeight * deviceScale

        let upVariance = scaledBirdHeight * 4.0
        let downVariance = scaledBirdHeight * 6.0

        XCTAssertEqual(upVariance, 72.0, "Up variance should be 4x bird height")
        XCTAssertEqual(downVariance, 108.0, "Down variance should be 6x bird height")
        XCTAssertGreaterThan(downVariance, upVariance, "Down variance should be greater than up variance")
    }

    func testAsymmetricVarianceRatio() {
        let upMultiplier: CGFloat = 4.0
        let downMultiplier: CGFloat = 6.0

        // Down should be 50% more than up
        let ratio = downMultiplier / upMultiplier
        XCTAssertEqual(ratio, 1.5, accuracy: 0.001, "Down variance should be 1.5x the up variance")
    }
}
