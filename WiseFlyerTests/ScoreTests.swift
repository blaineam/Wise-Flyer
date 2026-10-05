//
//  ScoreTests.swift
//  WiseFlyerTests
//
//  Tests for Score model and best score management.
//

import XCTest
@testable import WiseFlyer

class ScoreTests: XCTestCase {

    // MARK: - Setup & Teardown

    override func setUp() {
        super.setUp()
        // Clear UserDefaults before each test
        UserDefaults.standard.removeObject(forKey: "bestScore")
    }

    override func tearDown() {
        // Clean up after tests
        UserDefaults.standard.removeObject(forKey: "bestScore")
        Score.gameCenterBestScore = originalGameCenterBestScore
        super.tearDown()
    }

    private let originalGameCenterBestScore = Score.gameCenterBestScore

    /// Game Center off / unauthenticated: GameCenter.getBestScore reports 0.
    private func stubGameCenter(best: Int64) {
        Score.gameCenterBestScore = { completion in completion(best) }
    }

    // MARK: - bestScoreCache Tests

    func testBestScoreCacheReturnsZeroWhenNeverSet() {
        let score = Score.bestScoreCache()
        XCTAssertEqual(score, 0, "Best score should be 0 when never set")
    }

    func testBestScoreCacheReturnsStoredValue() {
        UserDefaults.standard.set(42, forKey: "bestScore")

        let score = Score.bestScoreCache()
        XCTAssertEqual(score, 42)
    }

    func testBestScoreCacheWithLargeValue() {
        UserDefaults.standard.set(999999, forKey: "bestScore")

        let score = Score.bestScoreCache()
        XCTAssertEqual(score, 999999)
    }

    // MARK: - setBestScore Tests

    func testSetBestScoreUpdatesUserDefaults() {
        Score.setBestScore(bestScore: 100)

        let stored = UserDefaults.standard.integer(forKey: "bestScore")
        XCTAssertEqual(stored, 100)
    }

    func testSetBestScoreOverwritesPreviousValue() {
        Score.setBestScore(bestScore: 50)
        Score.setBestScore(bestScore: 75)

        let stored = UserDefaults.standard.integer(forKey: "bestScore")
        XCTAssertEqual(stored, 75)
    }

    // MARK: - registerScore Tests

    func testRegisterScoreCallsCallbackOnNewBest() {
        let expectation = XCTestExpectation(description: "onNewBest callback called")
        var receivedScore: Int?

        // Set initial best score in UserDefaults
        UserDefaults.standard.set(10, forKey: "bestScore")

        Score.registerScore(25) { newBestScore in
            receivedScore = newBestScore
            expectation.fulfill()
        }

        // Note: This test may be flaky depending on GameCenter implementation
        // The actual callback depends on GameCenter.getBestScore
        wait(for: [expectation], timeout: 5.0)
        XCTAssertEqual(receivedScore, 25)
    }

    func testRegisterScoreDoesNotCallCallbackWhenNotBest() {
        let expectation = XCTestExpectation(description: "onNewBest should not be called")
        expectation.isInverted = true  // We expect this NOT to be fulfilled

        // Set a high best score
        UserDefaults.standard.set(100, forKey: "bestScore")

        Score.registerScore(50) { _ in
            expectation.fulfill()  // This should not happen
        }

        // Wait briefly - callback should not fire
        wait(for: [expectation], timeout: 2.0)
    }
    // MARK: - Game Center disabled regression (1.8.0 fix)

    func testBestScoreKeepsLocalBestWhenGameCenterReportsZero() {
        stubGameCenter(best: 0)
        UserDefaults.standard.set(40, forKey: "bestScore")

        var reported: Int?
        Score.bestScore { reported = $0 }

        XCTAssertEqual(reported, 40, "GC-off must not reset the best to 0")
        XCTAssertEqual(Score.bestScoreCache(), 40)
    }

    func testBestScoreAdoptsHigherGameCenterScore() {
        stubGameCenter(best: 63)
        UserDefaults.standard.set(40, forKey: "bestScore")

        var reported: Int?
        Score.bestScore { reported = $0 }

        XCTAssertEqual(reported, 63)
        XCTAssertEqual(Score.bestScoreCache(), 63, "a higher leaderboard best is cached locally")
    }

    func testLowerScoreWithGameCenterOffIsNotANewBest() {
        stubGameCenter(best: 0)
        UserDefaults.standard.set(40, forKey: "bestScore")

        var newBest: Int?
        Score.registerScore(30) { newBest = $0 }

        XCTAssertNil(newBest, "no false new-best when Game Center reports 0")
        XCTAssertEqual(Score.bestScoreCache(), 40, "a lower score must not overwrite the higher best")
    }

    func testEqualScoreIsNotANewBest() {
        stubGameCenter(best: 0)
        UserDefaults.standard.set(40, forKey: "bestScore")

        var newBest: Int?
        Score.registerScore(40) { newBest = $0 }

        XCTAssertNil(newBest)
        XCTAssertEqual(Score.bestScoreCache(), 40)
    }

    func testHigherScoreWithGameCenterOffIsANewBest() {
        stubGameCenter(best: 0)
        UserDefaults.standard.set(40, forKey: "bestScore")

        var newBest: Int?
        Score.registerScore(41) { newBest = $0 }

        XCTAssertEqual(newBest, 41)
        XCTAssertEqual(Score.bestScoreCache(), 41)
    }

    func testScoreBelowGameCenterBestIsNotANewBest() {
        stubGameCenter(best: 80)
        UserDefaults.standard.set(10, forKey: "bestScore")

        var newBest: Int?
        Score.registerScore(50) { newBest = $0 }

        XCTAssertNil(newBest)
        XCTAssertEqual(Score.bestScoreCache(), 80)
    }
}
