//
//  SceneMechanicsTests.swift
//  WiseFlyerTests
//
//  Solo-flap gameplay mechanics the existing SceneGameplayTests don't reach:
//  scoring when a pipe passes the owl, death on contact (delegate events,
//  no scoring after death, tap-to-restart), the HUD touch reservation that
//  keeps the (i)/ATTACK buttons from starting a round, and medal tiers.
//

import XCTest
import SpriteKit
@testable import WiseFlyer

/// Records SceneDelegate callbacks in order.
final class RecordingSceneDelegate: SceneDelegate {
    var events: [String] = []
    func eventStart() { events.append("start") }
    func eventPlay() { events.append("play") }
    func eventBirdDeath() { events.append("death") }
    func eventGameOver(score: Int) { events.append("gameOver(\(score))") }
    func rankingsView() -> UIButton { UIButton() }
}

/// A touch at a fixed point in whatever view asks.
final class FixedPointTouch: UITouch {
    let point: CGPoint
    init(_ point: CGPoint) { self.point = point; super.init() }
    override func location(in view: UIView?) -> CGPoint { point }
}

final class SceneMechanicsTests: XCTestCase {

    private func startedScene(size: CGSize = CGSize(width: 375, height: 667)) -> (Scene, RecordingSceneDelegate) {
        let scene = Scene(size: size)
        let delegate = RecordingSceneDelegate()
        scene.sceneDelegate = delegate
        scene.startGame()
        return (scene, delegate)
    }

    /// Slide pipe `index` so its centre is just left of the owl's centre.
    private func movePipePastBird(_ scene: Scene, index: Int = 0) {
        let bird = scene.bird!
        let pipe = scene.topPipes[index]
        let birdCentre = bird.position.x + bird.frame.size.width / 2
        pipe.position.x = birdCentre - pipe.frame.size.width / 2 - 5
    }

    // MARK: - Scoring

    func testPassingAPipeScoresOnce() {
        let (scene, _) = startedScene()
        XCTAssertEqual(scene.score, 0)
        scene.updateScore(10.0)
        XCTAssertEqual(scene.score, 0, "all pipes start right of the owl")

        movePipePastBird(scene)
        scene.updateScore(10.0)
        XCTAssertEqual(scene.score, 1)
        XCTAssertEqual(scene.scoreLabel.text, "1")

        // Same pipe still left of the owl on following frames: no double count.
        scene.updateScore(10.016)
        scene.updateScore(10.5)
        XCTAssertEqual(scene.score, 1)
    }

    func testScoreLabelShrinksAtDoubleDigits() {
        let (scene, _) = startedScene()
        XCTAssertEqual(scene.scoreLabel.fontSize, 400, "portrait single-digit size")
        movePipePastBird(scene)
        for i in 0..<10 { scene.updateScore(100.0 + Double(i) * 1.5) }
        XCTAssertEqual(scene.score, 10)
        XCTAssertEqual(scene.scoreLabel.text, "10")
        XCTAssertEqual(scene.scoreLabel.fontSize, 280)
    }

    func testStartGameResetsScoreAndLabel() {
        let (scene, _) = startedScene()
        movePipePastBird(scene)
        scene.updateScore(5)
        XCTAssertEqual(scene.score, 1)
        scene.startGame()
        XCTAssertEqual(scene.score, 0)
        XCTAssertEqual(scene.scoreLabel.text, "0")
    }

    // MARK: - Death

    func testContactKillsOwlAndReportsDeathThenGameOverWithScore() {
        let (scene, delegate) = startedScene()
        movePipePastBird(scene)
        scene.updateScore(3)
        delegate.events.removeAll()

        scene.didBegin(SKPhysicsContact())

        XCTAssertTrue(scene.birdDeath)
        XCTAssertEqual(delegate.events, ["death", "gameOver(1)"])
    }

    func testSecondContactAfterDeathIsIgnored() {
        let (scene, delegate) = startedScene()
        scene.didBegin(SKPhysicsContact())
        scene.didBegin(SKPhysicsContact())
        XCTAssertEqual(delegate.events.filter { $0 == "death" }.count, 1)
        XCTAssertEqual(delegate.events.filter { $0.hasPrefix("gameOver") }.count, 1)
    }

    func testNoScoringAfterDeath() {
        let (scene, _) = startedScene()
        scene.bird?.startPlaying()
        scene.didBegin(SKPhysicsContact())
        movePipePastBird(scene)
        scene.update(50)
        scene.update(52)
        XCTAssertEqual(scene.score, 0, "update() must not score once the owl is dead")
    }

    func testUpdateWhileAliveScoresViaGameLoop() {
        let (scene, _) = startedScene()
        scene.bird?.startPlaying()
        movePipePastBird(scene)
        scene.update(50)
        XCTAssertEqual(scene.score, 1)
    }

    func testTapAfterDeathRestartsRound() {
        let (scene, delegate) = startedScene()
        scene.didBegin(SKPhysicsContact())
        delegate.events.removeAll()
        scene.touchesBegan([], with: nil)
        XCTAssertFalse(scene.birdDeath)
        XCTAssertEqual(delegate.events, ["start"])
    }

    func testTapWhileAliveFlapsAndReportsPlay() {
        let (scene, delegate) = startedScene()
        delegate.events.removeAll()
        XCTAssertNil(scene.bird?.physicsBody)
        scene.touchesBegan([], with: nil)
        XCTAssertNotNil(scene.bird?.physicsBody, "first tap gives the owl physics")
        XCTAssertEqual(delegate.events, ["play"])
    }

    // MARK: - HUD touch reservation (the (i)-button fix)

    private func presented() -> (Scene, RecordingSceneDelegate, SKView) {
        let (scene, delegate) = startedScene()
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        view.presentScene(scene)
        return (scene, delegate, view)
    }

    private let infoButton = CGRect(x: 315, y: 50, width: 44, height: 44)

    func testTouchInsideHUDRectIsReserved() {
        let (scene, _, view) = presented()
        scene.hudExclusionRects = [infoButton]
        XCTAssertTrue(scene.touchIsReservedForHUD([FixedPointTouch(CGPoint(x: 330, y: 70))]))
        XCTAssertFalse(scene.touchIsReservedForHUD([FixedPointTouch(CGPoint(x: 100, y: 400))]))
        XCTAssertFalse(scene.touchIsReservedForHUD([]))
        withExtendedLifetime(view) {}
    }

    func testNoRectsMeansNothingIsReserved() {
        let (scene, _, view) = presented()
        scene.hudExclusionRects = []
        XCTAssertFalse(scene.touchIsReservedForHUD([FixedPointTouch(CGPoint(x: 330, y: 70))]))
        withExtendedLifetime(view) {}
    }

    func testUnpresentedSceneReservesNothing() {
        let (scene, _) = startedScene()
        scene.hudExclusionRects = [infoButton]
        XCTAssertFalse(scene.touchIsReservedForHUD([FixedPointTouch(CGPoint(x: 330, y: 70))]))
    }

    func testTapOnInfoButtonDoesNotStartARound() {
        let (scene, delegate, view) = presented()
        scene.hudExclusionRects = [infoButton]
        delegate.events.removeAll()

        scene.touchesBegan([FixedPointTouch(CGPoint(x: 330, y: 70))], with: nil)
        XCTAssertNil(scene.bird?.physicsBody, "HUD tap must not flap")
        XCTAssertEqual(delegate.events, [], "HUD tap must not reach eventPlay")

        scene.touchesBegan([FixedPointTouch(CGPoint(x: 150, y: 400))], with: nil)
        XCTAssertEqual(delegate.events, ["play"], "a tap elsewhere still plays")
        withExtendedLifetime(view) {}
    }

    func testTapOnHUDAfterDeathDoesNotRestart() {
        let (scene, delegate, view) = presented()
        scene.hudExclusionRects = [infoButton]
        scene.didBegin(SKPhysicsContact())
        delegate.events.removeAll()
        scene.touchesBegan([FixedPointTouch(CGPoint(x: 330, y: 70))], with: nil)
        XCTAssertTrue(scene.birdDeath)
        XCTAssertEqual(delegate.events, [])
        withExtendedLifetime(view) {}
    }

    // MARK: - Medals

    func testMedalTierBoundaries() {
        let cases: [(Int, MedalTier)] = [
            (0, .none), (4, .none), (5, .bronze), (14, .bronze), (15, .silver),
            (29, .silver), (30, .gold), (49, .gold), (50, .platinum), (9999, .platinum), (-3, .none)
        ]
        for (score, tier) in cases {
            XCTAssertEqual(MedalTier.fromScore(score), tier, "score \(score)")
        }
    }
}
