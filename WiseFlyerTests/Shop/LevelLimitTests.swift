//
//  LevelLimitTests.swift
//  WiseFlyerTests
//
//  The round that stops at the last free level: it waits in mid-air, flies on
//  from the same spot once endless levels are there, or lands with its score.
//

import SpriteKit
import XCTest
@testable import WiseFlyer

private final class LimitDelegate: SceneDelegate {
    var events: [String] = []
    func eventStart() { events.append("start") }
    func eventPlay() { events.append("play") }
    func eventBirdDeath() { events.append("death") }
    func eventGameOver(score: Int) { events.append("gameOver(\(score))") }
    func eventLevelLimit(score: Int) { events.append("limit(\(score))") }
    func rankingsView() -> UIButton { UIButton() }
}

final class LevelLimitTests: XCTestCase {
    private func playing(at score: Int, limit: Int?) -> (Scene, LimitDelegate) {
        let scene = Scene(size: CGSize(width: 390, height: 844))
        let delegate = LimitDelegate()
        scene.sceneDelegate = delegate
        scene.levelLimit = { limit }
        scene.startGame()
        scene.bird?.startPlaying()
        scene.score = score
        delegate.events = []
        return (scene, delegate)
    }

    /// The next pipe is just behind the bird's middle, so the level counts.
    private func passAPipe(_ scene: Scene, at time: TimeInterval = 100) {
        let bird = scene.bird!, pipe = scene.topPipes[0]
        let x = bird.position.x + bird.frame.width / 2 - pipe.frame.width / 2 - 5
        pipe.position.x = x
        scene.bottomPipes[0].position.x = x
        scene.update(time)
    }

    private func flyClear(_ scene: Scene) {
        for i in 1...60 where scene.hold == .approaching { scene.update(100 + Double(i) / 60) }
    }

    func testTheRoundWaitsOnceTheBirdIsClearOfThePipes() {
        let (scene, delegate) = playing(at: 24, limit: 25)
        passAPipe(scene)
        XCTAssertEqual(scene.score, 25)
        XCTAssertEqual(scene.hold, .approaching)
        XCTAssertEqual(delegate.events, [])
        flyClear(scene)
        XCTAssertEqual(scene.hold, .held)
        XCTAssertEqual(delegate.events, ["limit(25)"])
        XCTAssertEqual(scene.physicsWorld.speed, 0)
        XCTAssertFalse(scene.birdDeath)
    }

    func testNothingMovesAndTapsDoNothingWhileHeld() {
        let (scene, delegate) = playing(at: 24, limit: 25)
        passAPipe(scene); flyClear(scene)
        let pipes = scene.topPipes.map(\.position), bird = scene.bird?.position
        for i in 0..<30 { scene.update(200 + Double(i) * 2) }
        scene.touchesBegan([], with: nil)
        XCTAssertEqual(scene.topPipes.map(\.position), pipes)
        XCTAssertEqual(scene.bird?.position, bird)
        XCTAssertEqual(scene.score, 25)
        XCTAssertEqual(delegate.events, ["limit(25)"])
    }

    func testUnlockingFliesOnFromTheSameSpotWithTheNextTap() {
        let (scene, delegate) = playing(at: 24, limit: 25)
        passAPipe(scene); flyClear(scene)
        let bird = scene.bird?.position
        scene.levelLimit = { nil }
        XCTAssertTrue(scene.scoreLabel.isHidden, "the card says the level while the round is held")
        scene.armResume()
        XCTAssertEqual(scene.hold, .ready)
        XCTAssertFalse(scene.scoreLabel.isHidden)
        scene.update(300)
        XCTAssertEqual(scene.bird?.position, bird, "still waiting for the tap")
        scene.touchesBegan([], with: nil)
        XCTAssertEqual(scene.hold, .none)
        XCTAssertEqual(scene.physicsWorld.speed, 1)
        XCTAssertEqual(delegate.events, ["limit(25)", "play"])
        passAPipe(scene, at: 400)
        XCTAssertEqual(scene.score, 26)
        XCTAssertEqual(scene.hold, .none)
    }

    func testLandingEndsTheRoundWithItsScore() {
        let (scene, delegate) = playing(at: 24, limit: 25)
        passAPipe(scene); flyClear(scene)
        scene.landAtLimit()
        XCTAssertFalse(scene.scoreLabel.isHidden)
        XCTAssertEqual(delegate.events, ["limit(25)", "death", "gameOver(25)"])
        XCTAssertTrue(scene.birdDeath)
        scene.touchesBegan([], with: nil)
        XCTAssertEqual(delegate.events.last, "start")
        XCTAssertEqual(scene.physicsWorld.speed, 1)
        XCTAssertEqual(scene.hold, .none)
    }

    func testNoLimitNoStop() {
        let (scene, delegate) = playing(at: 24, limit: nil)
        passAPipe(scene); flyClear(scene)
        XCTAssertEqual(scene.score, 25)
        XCTAssertEqual(scene.hold, .none)
        XCTAssertEqual(delegate.events, [])
    }

    func testACrashBeforeTheHoldIsACrash() {
        let (scene, delegate) = playing(at: 24, limit: 25)
        passAPipe(scene)
        scene.didBegin(SKPhysicsContact())
        XCTAssertEqual(delegate.events, ["death", "gameOver(25)"])
        scene.update(500)
        XCTAssertEqual(delegate.events.count, 2, "a crashed round is not held")
    }

    func testAttackHasNoLimit() {
        XCTAssertNil(AttackScene(size: CGSize(width: 390, height: 844)).levelLimit)
    }

    // MARK: The screen behind it

    func testTheGameShowsTheOfferKeepsTheScoreAndFliesOn() {
        let saved = UserDefaults.standard.object(forKey: "bestScore")
        defer { UserDefaults.standard.set(saved, forKey: "bestScore") }
        UserDefaults.standard.set(3, forKey: "bestScore")
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.stageLevelLimit()
        XCTAssertEqual(vm.heldLevel, 25)
        XCTAssertEqual(vm.phase, .held)
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "bestScore"), 25)
        vm.liftLevelLimit()
        XCTAssertNil(vm.heldLevel)
        XCTAssertTrue(vm.showFlyOn)
        vm.scene.touchesBegan([], with: nil)
        XCTAssertFalse(vm.showFlyOn)
        XCTAssertEqual(vm.phase, .playing)
    }

    func testLandingFromTheOfferShowsTheResult() {
        let saved = UserDefaults.standard.object(forKey: "bestScore")
        defer { UserDefaults.standard.set(saved, forKey: "bestScore") }
        let vm = GameViewModel()
        vm.updateSceneSize(CGSize(width: 390, height: 844))
        vm.stageLevelLimit()
        vm.landAtLimit()
        XCTAssertNil(vm.heldLevel)
        XCTAssertEqual(vm.phase, .gameOver)
        XCTAssertTrue(vm.showGameOver)
        XCTAssertEqual(vm.currentScore, 25)
        XCTAssertEqual(vm.medalImage, "medal_silver")
    }
}
