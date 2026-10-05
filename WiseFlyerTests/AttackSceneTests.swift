//
//  AttackSceneTests.swift
//  WiseFlyerTests
//
//  Attack challenge scene (seeded course, ghost recording, delegate events,
//  no solo-mode game-over on death) and GhostOwlNode replay/interpolation,
//  including peer-supplied replays that used to trap on UInt16/Int16
//  arithmetic.
//

import XCTest
import SpriteKit
@testable import WiseFlyer

final class RecordingAttackDelegate: AttackSceneDelegate {
    var events: [String] = []
    var completed: (score: Int, ghost: GhostReplayData)?
    var scoreChanges: [Int] = []
    func eventStart() { events.append("start") }
    func eventPlay() { events.append("play") }
    func eventBirdDeath() { events.append("death") }
    func eventGameOver(score: Int) { events.append("gameOver(\(score))") }
    func rankingsView() -> UIButton { UIButton() }
    func attackRoundComplete(score: Int, ghostData: GhostReplayData) { completed = (score, ghostData) }
    func attackScoreChanged(score: Int) { scoreChanges.append(score) }
}

final class AttackSceneTests: XCTestCase {

    private func replay(deathAt: TimeInterval = 4) -> GhostReplayData {
        GhostReplayData(finalScore: 3, deathTimestamp: deathAt, snapshots: [
            GhostSnapshot(timestampMs: 0, yPosition: 0, didTap: true),
            GhostSnapshot(timestampMs: 1000, yPosition: Int16.max, didTap: false)
        ])
    }

    private func makeScene(delegate: RecordingAttackDelegate) -> AttackScene {
        let scene = AttackScene(size: CGSize(width: 375, height: 667))
        scene.sceneDelegate = delegate
        scene.attackDelegate = delegate
        return scene
    }

    private func ghosts(in scene: SKScene) -> [GhostOwlNode] {
        scene.children.compactMap { $0 as? GhostOwlNode }
    }

    // MARK: - setupForChallenge

    func testSetupStoresSeedAndScoreToBeatWithoutGhostWhenSettingScore() {
        let delegate = RecordingAttackDelegate()
        let scene = makeScene(delegate: delegate)
        scene.setupForChallenge(seed: 42, opponentReplay: nil, scoreToBeat: nil)
        scene.startGame()
        XCTAssertNotNil(scene.seededRandom)
        XCTAssertNil(scene.scoreToBeat)
        XCTAssertTrue(ghosts(in: scene).isEmpty, "first player has no ghost to chase")
        XCTAssertTrue(scene.didBeatScore, "the score setter always 'beats' the empty target")
        XCTAssertFalse(scene.didTieScore)
    }

    func testSetupWithReplayAddsGhostAtOwlX() {
        let delegate = RecordingAttackDelegate()
        let scene = makeScene(delegate: delegate)
        scene.setupForChallenge(seed: 42, opponentReplay: replay(), scoreToBeat: 3)
        scene.startGame()
        let ghost = try? XCTUnwrap(ghosts(in: scene).first)
        XCTAssertEqual(ghosts(in: scene).count, 1)
        XCTAssertEqual(ghost?.position.x, scene.bird?.position.x)
        XCTAssertEqual(ghost?.finalScore, 3)
        XCTAssertEqual(scene.scoreToBeat, 3)
    }

    func testReSetupReplacesPreviousGhost() {
        let delegate = RecordingAttackDelegate()
        let scene = makeScene(delegate: delegate)
        scene.setupForChallenge(seed: 1, opponentReplay: replay(), scoreToBeat: 3)
        scene.startGame()
        scene.setupForChallenge(seed: 2, opponentReplay: nil, scoreToBeat: nil)
        scene.startGame()
        XCTAssertTrue(ghosts(in: scene).isEmpty, "next round (setting score) must not keep the old ghost")
    }

    func testSetupOnUnsizedSceneIsIgnored() {
        let scene = AttackScene(size: CGSize(width: 50, height: 50))
        scene.setupForChallenge(seed: 9, opponentReplay: nil, scoreToBeat: 5)
        XCTAssertNil(scene.seededRandom)
        XCTAssertNil(scene.scoreToBeat)
    }

    func testSameSeedGivesBothPlayersTheSameCourse() {
        let a = makeScene(delegate: RecordingAttackDelegate())
        let b = makeScene(delegate: RecordingAttackDelegate())
        a.setupForChallenge(seed: 31337, opponentReplay: nil, scoreToBeat: nil)
        b.setupForChallenge(seed: 31337, opponentReplay: replay(), scoreToBeat: 3)
        a.startGame(); b.startGame()
        XCTAssertEqual(a.bottomPipes.map(\.position.y), b.bottomPipes.map(\.position.y))
    }

    func testBeatAndTieFlags() {
        let scene = makeScene(delegate: RecordingAttackDelegate())
        scene.setupForChallenge(seed: 1, opponentReplay: nil, scoreToBeat: 4)
        scene.score = 4
        XCTAssertFalse(scene.didBeatScore)
        XCTAssertTrue(scene.didTieScore)
        scene.score = 5
        XCTAssertTrue(scene.didBeatScore)
        XCTAssertFalse(scene.didTieScore)
        XCTAssertEqual(scene.currentScore, 5)
        XCTAssertTrue(scene.challengeStateDescription.contains("4"))
        scene.scoreToBeat = nil
        XCTAssertFalse(scene.challengeStateDescription.isEmpty)
        XCTAssertFalse(scene.challengeStateDescription.contains("4"))
    }

    // MARK: - Recording & delegate events

    func testGameplayRecordsGhostAndReportsRoundOnDeath() throws {
        let delegate = RecordingAttackDelegate()
        let scene = makeScene(delegate: delegate)
        scene.setupForChallenge(seed: 5, opponentReplay: nil, scoreToBeat: nil)
        scene.startGame()
        XCTAssertFalse(scene.isActivelyPlaying)

        scene.touchesBegan([], with: nil)            // first flap starts play
        XCTAssertTrue(delegate.events.contains("play"))
        let t0 = CACurrentMediaTime()
        for frame in 0..<30 { scene.update(t0 + Double(frame) / 60.0) }
        XCTAssertTrue(scene.isActivelyPlaying)

        let partial = scene.captureGhostData()
        XCTAssertFalse(partial.snapshots.isEmpty, "recording runs during play")
        XCTAssertTrue(partial.snapshots[0].didTap, "the starting flap is recorded")
        XCTAssertEqual(partial.snapshots[0].timestampMs, 0)

        delegate.events.removeAll()
        scene.didBegin(SKPhysicsContact())

        XCTAssertTrue(scene.birdDeath)
        XCTAssertFalse(scene.isActivelyPlaying)
        XCTAssertEqual(delegate.events, ["death"], "Attack death must not run the solo game-over/leaderboard path")
        let completed = try XCTUnwrap(delegate.completed)
        XCTAssertEqual(completed.score, 0)
        XCTAssertEqual(completed.ghost.finalScore, 0)
        XCTAssertFalse(completed.ghost.snapshots.isEmpty)
    }

    func testScoreChangeIsReportedToAttackDelegate() {
        let delegate = RecordingAttackDelegate()
        let scene = makeScene(delegate: delegate)
        scene.setupForChallenge(seed: 5, opponentReplay: nil, scoreToBeat: nil)
        scene.startGame()
        let bird = scene.bird!
        let pipe = scene.topPipes[0]
        pipe.position.x = bird.position.x - pipe.frame.width
        scene.updateScore(10)
        scene.updateScore(10.2)
        XCTAssertEqual(delegate.scoreChanges, [1])
    }

    func testCaptureGhostDataBeforeStartIsEmpty() {
        let scene = makeScene(delegate: RecordingAttackDelegate())
        scene.score = 2
        let data = scene.captureGhostData()
        XCTAssertEqual(data.finalScore, 2)
        XCTAssertTrue(data.snapshots.isEmpty)
        XCTAssertEqual(data.deathTimestamp, 0)
    }

    func testCelebrateMatchWinSchedulesFireworks() {
        let scene = makeScene(delegate: RecordingAttackDelegate())
        scene.startGame()
        XCTAssertFalse(scene.hasActions())
        scene.celebrateMatchWin()
        XCTAssertTrue(scene.hasActions(), "platinum celebration schedules firework bursts")
    }
}

final class GhostOwlNodeTests: XCTestCase {

    private let sceneHeight: CGFloat = 600
    private let floorHeight: CGFloat = 100

    private func node(_ snaps: [GhostSnapshot], death: TimeInterval = 5) -> GhostOwlNode {
        GhostOwlNode(replayData: GhostReplayData(finalScore: 7, deathTimestamp: death, snapshots: snaps),
                     sceneHeight: sceneHeight, floorHeight: floorHeight)
    }

    func testDoesNothingUntilReplayStarts() {
        let ghost = node([GhostSnapshot(timestampMs: 0, yPosition: Int16.max, didTap: false)])
        ghost.position.y = -1
        ghost.update(3)
        XCTAssertEqual(ghost.position.y, -1)
        XCTAssertFalse(ghost.isReplayActive)
        XCTAssertEqual(ghost.finalScore, 7)
    }

    func testInterpolatesBetweenSnapshotsInPlayableArea() {
        let ghost = node([
            GhostSnapshot(timestampMs: 0, yPosition: 0, didTap: false),
            GhostSnapshot(timestampMs: 1000, yPosition: Int16.max, didTap: false)
        ])
        ghost.startReplay(at: 10)
        XCTAssertTrue(ghost.isReplayActive)

        ghost.update(10)
        XCTAssertEqual(ghost.position.y, floorHeight, accuracy: 0.5, "y=0 is the floor top")
        ghost.update(10.5)
        XCTAssertEqual(ghost.position.y, floorHeight + 0.5 * (sceneHeight - floorHeight), accuracy: 1, "halfway")
        ghost.update(11.0)
        XCTAssertEqual(ghost.position.y, sceneHeight, accuracy: 0.5, "y=Int16.max is the scene top")
    }

    func testFinishesAtDeathTimestamp() {
        let ghost = node([GhostSnapshot(timestampMs: 0, yPosition: 100, didTap: false),
                          GhostSnapshot(timestampMs: 500, yPosition: 200, didTap: false)], death: 2)
        ghost.startReplay(at: 0)
        ghost.update(1.9)
        XCTAssertTrue(ghost.isReplayActive)
        ghost.update(2.0)
        XCTAssertFalse(ghost.isReplayActive)
        let frozen = ghost.position.y
        ghost.update(3)
        XCTAssertEqual(ghost.position.y, frozen, "finished ghosts stop moving")
    }

    func testEmptyReplayFinishesImmediately() {
        let ghost = node([])
        ghost.startReplay(at: 0)
        ghost.update(0.1)
        XCTAssertFalse(ghost.isReplayActive)
    }

    func testResetAndStopReplay() {
        let ghost = node([GhostSnapshot(timestampMs: 0, yPosition: 1, didTap: false)])
        ghost.startReplay(at: 0)
        ghost.stopReplay()
        XCTAssertFalse(ghost.isReplayActive)
        ghost.startReplay(at: 0)
        ghost.reset()
        XCTAssertFalse(ghost.isReplayActive)
        XCTAssertEqual(ghost.alpha, 0.2, accuracy: 0.001)
    }

    func testDeviceScaleEnlargesGhost() {
        let big = GhostOwlNode(replayData: GhostReplayData(finalScore: 0, deathTimestamp: 1, snapshots: []),
                               sceneHeight: 600, floorHeight: 100, deviceScale: 2)
        XCTAssertEqual(big.xScale, 2)
        XCTAssertNil(big.physicsBody, "the ghost never collides")
    }

    // MARK: - Peer-supplied replays (regressions for UInt16/Int16 traps)

    func testReplayWhoseFirstSnapshotStartsLateDoesNotCrash() {
        let ghost = node([
            GhostSnapshot(timestampMs: 500, yPosition: 1000, didTap: false),
            GhostSnapshot(timestampMs: 900, yPosition: 2000, didTap: false)
        ])
        ghost.startReplay(at: 0)
        ghost.update(0.1)    // elapsed 100 ms < first snapshot (500 ms)
        let expected = floorHeight + CGFloat(1000) / CGFloat(Int16.max) * (sceneHeight - floorHeight)
        XCTAssertEqual(ghost.position.y, expected, accuracy: 0.5, "holds at the first snapshot")
    }

    func testNonMonotonicTimestampsDoNotCrash() {
        let ghost = node([
            GhostSnapshot(timestampMs: 600, yPosition: 1000, didTap: false),
            GhostSnapshot(timestampMs: 400, yPosition: 3000, didTap: false)
        ])
        ghost.startReplay(at: 0)
        ghost.update(0.1)
        XCTAssertTrue(ghost.position.y.isFinite)
    }

    func testExtremeYJumpDoesNotOverflowRotation() {
        let ghost = node([
            GhostSnapshot(timestampMs: 0, yPosition: -16_383, didTap: false),
            GhostSnapshot(timestampMs: 10, yPosition: Int16.max, didTap: true)
        ])
        ghost.startReplay(at: 0)
        ghost.update(0.02)
        XCTAssertTrue(ghost.zRotation.isFinite)
        XCTAssertGreaterThan(ghost.zRotation, 0, "climbing tilts the ghost up")
    }
}
