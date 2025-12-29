//
//  AttackScene.swift
//  WiseFlyer
//
//  SpriteKit scene for Wise Flyer Attack challenge mode.
//  Extends the base Scene with ghost replay and recording.
//

import Foundation
import SpriteKit

/// Delegate for Attack scene events
protocol AttackSceneDelegate: SceneDelegate {
    /// Called when the player completes their attempt (dies)
    func attackRoundComplete(score: Int, ghostData: GhostReplayData)
}

/// Scene for Wise Flyer Attack challenge gameplay.
/// Supports deterministic pipe generation and ghost owl visualization.
class AttackScene: Scene {

    // MARK: - Properties

    /// Delegate for attack-specific events
    weak var attackDelegate: AttackSceneDelegate?

    /// Ghost owl showing opponent's flight path
    private var opponentGhost: GhostOwlNode?

    /// Score the player needs to beat (nil if going first)
    var scoreToBeat: Int?

    /// Records the player's flight for ghost replay
    private var ghostRecorder: GhostRecorder?

    /// Track when gameplay started for ghost recording
    private var gameplayStartTime: TimeInterval = 0

    /// Whether gameplay has started (bird has physics)
    private var isPlayingGame: Bool = false

    /// Track pending tap for ghost recording
    private var pendingTap: Bool = false

    // MARK: - Setup

    /// Configure the scene for a challenge round
    /// - Parameters:
    ///   - seed: The seed for deterministic pipe generation
    ///   - opponentReplay: Optional ghost replay data from opponent
    ///   - scoreToBeat: Score to beat (nil if going first in round)
    func setupForChallenge(seed: UInt64, opponentReplay: GhostReplayData?, scoreToBeat: Int?) {
        // Set up seeded random for deterministic pipes
        self.seededRandom = SeededRandom(seed: seed)
        self.scoreToBeat = scoreToBeat

        // Set up opponent ghost if we have replay data
        if let replay = opponentReplay {
            opponentGhost = GhostOwlNode(
                replayData: replay,
                sceneHeight: self.frame.height,
                deviceScale: deviceScale
            )
        }

        print("🎯 Attack scene configured - Seed: \(seed), Score to beat: \(scoreToBeat ?? -1)")
    }

    // MARK: - Game Lifecycle

    override func startGame() {
        // Reset attack-specific state
        isPlayingGame = false
        gameplayStartTime = 0
        pendingTap = false

        // Reset ghost recorder
        ghostRecorder = GhostRecorder(sceneHeight: self.frame.height)

        // Call parent to set up the scene
        super.startGame()

        // Add opponent ghost to scene if available
        if let ghost = opponentGhost {
            // Position ghost at same X as bird
            if let birdX = bird?.position.x {
                ghost.position = CGPoint(x: birdX, y: self.frame.midY)
            }
            ghost.reset()
            addChild(ghost)
            print("👻 Opponent ghost added to scene")
        }
    }

    // MARK: - Touch Handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Track tap for ghost recording
        pendingTap = true

        // Call parent touch handling
        super.touchesBegan(touches, with: event)
    }

    // MARK: - Update Loop

    override func update(_ currentTime: TimeInterval) {
        // Call parent update first
        super.update(currentTime)

        // Skip if game is over
        guard !birdDeath else { return }

        // Detect when gameplay starts (bird gets physics body)
        if !isPlayingGame, let birdPhysics = bird?.physicsBody {
            isPlayingGame = true
            gameplayStartTime = currentTime
            ghostRecorder?.start(at: currentTime)
            opponentGhost?.startReplay(at: currentTime)
            print("🎮 Attack gameplay started")
        }

        // Record ghost frame during gameplay
        if isPlayingGame, let birdY = bird?.position.y {
            ghostRecorder?.recordFrame(at: currentTime, birdY: birdY, didTap: pendingTap)
            pendingTap = false
        }

        // Update opponent ghost
        opponentGhost?.update(currentTime)
    }

    // MARK: - Collision Handling

    override func didBegin(_ contact: SKPhysicsContact) {
        // Capture ghost data before parent handles death
        if !birdDeath {
            let ghostData = ghostRecorder?.finalize(score: score, deathTime: CACurrentMediaTime())

            // Call parent to handle death (sets birdDeath = true, plays sounds, etc.)
            super.didBegin(contact)

            // Notify attack delegate with results
            if let data = ghostData {
                print("💀 Attack round complete - Score: \(score)")
                attackDelegate?.attackRoundComplete(score: score, ghostData: data)
            }
        }
    }

    // MARK: - UI Helpers

    /// Get a summary string for the current challenge state
    var challengeStateDescription: String {
        if let target = scoreToBeat {
            return "Beat: \(target)"
        } else {
            return "Set the score!"
        }
    }

    /// Whether the player beat the score (only valid after death)
    var didBeatScore: Bool {
        guard let target = scoreToBeat else { return true }  // First player always "beats"
        return score > target
    }

    /// Whether the player tied the score (only valid after death)
    var didTieScore: Bool {
        guard let target = scoreToBeat else { return false }
        return score == target
    }
}
