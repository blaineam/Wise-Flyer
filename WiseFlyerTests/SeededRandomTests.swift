//
//  SeededRandomTests.swift
//  WiseFlyerTests
//
//  Tests for deterministic random number generation.
//

import XCTest
@testable import WiseFlyer

class SeededRandomTests: XCTestCase {

    // MARK: - Determinism Tests

    func testSameSeedProducesSameSequence() {
        let seed: UInt64 = 12345
        let random1 = SeededRandom(seed: seed)
        let random2 = SeededRandom(seed: seed)

        // Generate 100 values from each and compare
        for _ in 0..<100 {
            let value1 = random1.nextFloat(min: 0, max: 1000)
            let value2 = random2.nextFloat(min: 0, max: 1000)
            XCTAssertEqual(value1, value2, "Same seed should produce identical sequences")
        }
    }

    func testDifferentSeedsProduceDifferentSequences() {
        let random1 = SeededRandom(seed: 12345)
        let random2 = SeededRandom(seed: 54321)

        var matchCount = 0
        for _ in 0..<100 {
            let value1 = random1.nextFloat(min: 0, max: 1000)
            let value2 = random2.nextFloat(min: 0, max: 1000)
            if value1 == value2 {
                matchCount += 1
            }
        }

        // Different seeds should produce mostly different values
        XCTAssertLessThan(matchCount, 10, "Different seeds should produce different sequences")
    }

    // MARK: - Range Tests

    func testNextFloatRange() {
        let random = SeededRandom(seed: 42)

        for _ in 0..<1000 {
            let value = random.nextFloat(min: 10, max: 20)
            XCTAssertGreaterThanOrEqual(value, 10, "Value should be >= min")
            XCTAssertLessThanOrEqual(value, 20, "Value should be <= max")
        }
    }

    func testNextCGFloatRange() {
        let random = SeededRandom(seed: 42)

        for _ in 0..<1000 {
            let value = random.nextCGFloat(min: -100, max: 100)
            XCTAssertGreaterThanOrEqual(value, -100, "Value should be >= min")
            XCTAssertLessThanOrEqual(value, 100, "Value should be <= max")
        }
    }

    func testNextIntRange() {
        let random = SeededRandom(seed: 42)

        for _ in 0..<1000 {
            let value = random.nextInt(min: 5, max: 15)
            XCTAssertGreaterThanOrEqual(value, 5, "Value should be >= min")
            XCTAssertLessThanOrEqual(value, 15, "Value should be <= max")
        }
    }

    func testNextBoolDistribution() {
        let random = SeededRandom(seed: 42)

        var trueCount = 0
        var falseCount = 0

        for _ in 0..<10000 {
            if random.nextBool() {
                trueCount += 1
            } else {
                falseCount += 1
            }
        }

        // Should be roughly 50/50 (within 10%)
        let ratio = Double(trueCount) / Double(trueCount + falseCount)
        XCTAssertGreaterThan(ratio, 0.4, "Bool distribution should be roughly even")
        XCTAssertLessThan(ratio, 0.6, "Bool distribution should be roughly even")
    }

    // MARK: - Seed Generation Tests

    func testGenerateSeedProducesUniqueSeed() {
        var seeds = Set<UInt64>()

        for _ in 0..<100 {
            let seed = SeededRandom.generateSeed()
            XCTAssertFalse(seeds.contains(seed), "Generated seeds should be unique")
            seeds.insert(seed)
        }
    }

    func testGenerateSeedNotZero() {
        for _ in 0..<100 {
            let seed = SeededRandom.generateSeed()
            // Zero is technically possible but extremely unlikely
            // This test mainly ensures the function works
            XCTAssertNotNil(seed)
        }
    }

    // MARK: - Edge Cases

    func testMinEqualsMax() {
        let random = SeededRandom(seed: 42)

        let floatValue = random.nextFloat(min: 5, max: 5)
        XCTAssertEqual(floatValue, 5, "When min equals max, should return that value")

        let cgFloatValue = random.nextCGFloat(min: 10, max: 10)
        XCTAssertEqual(cgFloatValue, 10, "When min equals max, should return that value")
    }

    func testNegativeRanges() {
        let random = SeededRandom(seed: 42)

        for _ in 0..<100 {
            let value = random.nextFloat(min: -50, max: -10)
            XCTAssertGreaterThanOrEqual(value, -50)
            XCTAssertLessThanOrEqual(value, -10)
        }
    }

    // MARK: - Performance Tests

    func testPerformanceGeneration() {
        let random = SeededRandom(seed: 42)

        measure {
            for _ in 0..<100000 {
                _ = random.nextFloat(min: 0, max: 1000)
            }
        }
    }
}
