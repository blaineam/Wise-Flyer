//
//  PipeGeneratorTests.swift
//  WiseFlyerTests
//
//  The shared, ratio-based pipe-gap generator and physics sizing. Both
//  Attack players must see the same course for the same seed, gaps must
//  always be passable, and consecutive gaps move at most +25% / -35% of the
//  valid range.
//

import XCTest
@testable import WiseFlyer

final class PipeGeneratorTests: XCTestCase {

    private let sceneHeight: CGFloat = 812
    private let floorHeight: CGFloat = 112
    private var gap: CGFloat { GamePhysics.gapSize() }
    private var minPipe: CGFloat { GamePhysics.minPipeHeight() }
    private var minY: CGFloat { floorHeight + minPipe }
    private var maxY: CGFloat { sceneHeight - gap - minPipe }

    private func ratio(_ y: CGFloat) -> CGFloat { (y - minY) / (maxY - minY) }

    // MARK: - GamePhysics sizing

    func testGapAndMinPipeScaleWithBirdHeight() {
        XCTAssertEqual(GamePhysics.gapSize(), 162, accuracy: 0.0001, "18pt bird × 9")
        XCTAssertEqual(GamePhysics.minPipeHeight(), 27, accuracy: 0.0001, "18pt bird × 1.5")
        XCTAssertEqual(GamePhysics.gapSize(birdHeight: 36), 324, accuracy: 0.0001)
        XCTAssertEqual(GamePhysics.minPipeHeight(birdHeight: 36), 54, accuracy: 0.0001)
    }

    // MARK: - Bounds

    func testSeededGapsAlwaysStayInsidePassableRange() {
        let generator = PipeGenerator(seed: 123_456)
        for i in 0..<10_000 {
            let y = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
            XCTAssertGreaterThanOrEqual(y, minY - 0.001, "draw \(i) below floor + min pipe")
            XCTAssertLessThanOrEqual(y, maxY + 0.001, "draw \(i) leaves no visible top pipe")
            if y < minY - 0.001 || y > maxY + 0.001 { return }
        }
    }

    func testUnseededGapsAlsoStayInRange() {
        let generator = PipeGenerator(seed: nil)
        for _ in 0..<2_000 {
            let y = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
            XCTAssertTrue((minY - 0.001)...(maxY + 0.001) ~= y)
        }
    }

    // MARK: - Asymmetric variance

    func testConsecutiveGapsRespectUpAndDownVariance() {
        let generator = PipeGenerator(seed: 987)
        var previous = ratio(generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight))
        var sawUp = false, sawDown = false
        for i in 0..<5_000 {
            let current = ratio(generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight))
            let delta = current - previous
            XCTAssertLessThanOrEqual(delta, GamePhysics.pipeUpVarianceRatio + 0.0001, "step \(i) climbed too far")
            XCTAssertGreaterThanOrEqual(delta, -GamePhysics.pipeDownVarianceRatio - 0.0001, "step \(i) dropped too far")
            if delta > 0.15 { sawUp = true }
            if delta < -0.25 { sawDown = true }
            previous = current
        }
        XCTAssertTrue(sawUp && sawDown, "variance window is actually used in both directions")
    }

    func testDrawsMatchTheDocumentedFormulaExactly() {
        // Mirror the generator with an identically seeded RNG.
        let seed: UInt64 = 2024
        let generator = PipeGenerator(seed: seed)
        let mirror = SeededRandom(seed: seed)

        let first = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
        let r1 = mirror.nextCGFloat(min: 0, max: 1)
        XCTAssertEqual(first, minY + r1 * (maxY - minY), accuracy: 0.0001)

        let second = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
        let lo = max(0, r1 - 0.35), hi = min(1, r1 + 0.25)
        let r2 = lo + mirror.nextCGFloat(min: 0, max: 1) * (hi - lo)
        XCTAssertEqual(second, minY + r2 * (maxY - minY), accuracy: 0.0001)
    }

    // MARK: - Determinism & reset

    func testSameSeedProducesSameCourse() {
        let a = PipeGenerator(seed: 42), b = PipeGenerator(seed: 42), c = PipeGenerator(seed: 43)
        let seqA = (0..<50).map { _ in a.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight) }
        let seqB = (0..<50).map { _ in b.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight) }
        let seqC = (0..<50).map { _ in c.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight) }
        XCTAssertEqual(seqA, seqB)
        XCTAssertNotEqual(seqA, seqC)
    }

    func testSameSeedSameRatiosOnDifferentScreenSizes() {
        // Cross-device fairness: an iPhone and an iPad get the same normalized course.
        let phone = PipeGenerator(seed: 7), pad = PipeGenerator(seed: 7)
        for _ in 0..<20 {
            let yPhone = phone.nextGapPosition(sceneHeight: 812, floorHeight: 112)
            let yPad = pad.nextGapPosition(sceneHeight: 1366, floorHeight: 112)
            let rPhone = (yPhone - (112 + minPipe)) / (812 - gap - minPipe - (112 + minPipe))
            let rPad = (yPad - (112 + minPipe)) / (1366 - gap - minPipe - (112 + minPipe))
            XCTAssertEqual(rPhone, rPad, accuracy: 0.0001)
        }
    }

    func testResetMakesNextDrawUnconstrainedAgain() {
        let seed: UInt64 = 555
        let generator = PipeGenerator(seed: seed)
        let mirror = SeededRandom(seed: seed)

        _ = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
        _ = mirror.nextCGFloat(min: 0, max: 1)
        generator.reset()

        // After reset the draw uses the full range (first-pipe rule), not the
        // ±variance window around the previous gap.
        let afterReset = generator.nextGapPosition(sceneHeight: sceneHeight, floorHeight: floorHeight)
        let r = mirror.nextCGFloat(min: 0, max: 1)
        XCTAssertEqual(afterReset, minY + r * (maxY - minY), accuracy: 0.0001)
    }

    // MARK: - Degenerate scene

    func testTooSmallSceneFallsBackToCentredGap() {
        let generator = PipeGenerator(seed: 1)
        let y = generator.nextGapPosition(sceneHeight: 300, floorHeight: 100)
        // Range is negative (100 + 27 .. 300 - 162 - 27), so centre the gap.
        let centre: CGFloat = 100 + (300 - 100) / 2
        XCTAssertEqual(y, centre - gap / 2, accuracy: 0.0001)
        XCTAssertEqual(generator.nextGapPosition(sceneHeight: 300, floorHeight: 100), y, accuracy: 0.0001, "stable fallback")
    }

    func testExplicitGapAndMinPipeOverrides() {
        let generator = PipeGenerator(seed: 9)
        for _ in 0..<200 {
            let y = generator.nextGapPosition(sceneHeight: 1000, floorHeight: 0, gapSize: 400, minPipeHeight: 100)
            XCTAssertGreaterThanOrEqual(y, 100 - 0.001)
            XCTAssertLessThanOrEqual(y, 1000 - 400 - 100 + 0.001)
        }
    }
}
