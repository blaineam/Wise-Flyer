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
protocol AttackSceneDelegate: AnyObject, SceneDelegate {
    /// Called when the player completes their attempt (dies)
    func attackRoundComplete(score: Int, ghostData: GhostReplayData)

    /// Called when player passes a gate (score increments) - for progress saving
    func attackScoreChanged(score: Int)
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

    // MARK: - Lifecycle

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        // Ensure scene is not paused when it appears
        self.isPaused = false
        // Set preferred frame rate for smooth gameplay
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true
        #if DEBUG
        print("🎮 AttackScene moved to view, isPaused: \(self.isPaused)")
        #endif
    }

    /// Preload textures and audio to avoid lag on first frame
    static func preloadAssets(completion: @escaping () -> Void) {
        let textureNames = [
            "bird_1", "bird_2", "bird_3",
            "pipe_top", "pipe_bottom",
            "floor", "back", "get_ready", "taptap"
        ]
        let textures = textureNames.map { SKTexture(imageNamed: $0) }

        // Preload textures
        SKTexture.preload(textures) {
            // Preload audio by creating (but not running) sound actions
            _ = SKAction.playSoundFileNamed("flap.mp3", waitForCompletion: false)
            _ = SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false)
            completion()
        }
    }

    @available(*, deprecated, renamed: "preloadAssets")
    static func preloadTextures(completion: @escaping () -> Void) {
        preloadAssets(completion: completion)
    }

    // MARK: - Setup

    /// Configure the scene for a challenge round
    /// - Parameters:
    ///   - seed: The seed for deterministic pipe generation
    ///   - opponentReplay: Optional ghost replay data from opponent
    ///   - scoreToBeat: Score to beat (nil if going first in round)
    func setupForChallenge(seed: UInt64, opponentReplay: GhostReplayData?, scoreToBeat: Int?) {
        // Validate scene size before setup
        guard self.frame.height > 100, self.frame.width > 100 else {
            #if DEBUG
            print("⚠️ Attack scene frame invalid for setup: \(self.frame.size)")
            #endif
            return
        }

        // Set up seeded random for deterministic pipes
        self.seededRandom = SeededRandom(seed: seed)
        self.scoreToBeat = scoreToBeat

        // Clear any existing ghost from previous round
        opponentGhost?.removeFromParent()
        opponentGhost = nil

        // Set up opponent ghost if we have replay data for THIS round
        if let replay = opponentReplay {
            // Use floor height for proper playable area calculation
            let floorH = self.floor?.frame.size.height ?? 0
            // Use 1.0 scale if forcePhoneScale is set (iMessage on iPad)
            let ghostScale = forcePhoneScale ? 1.0 : deviceScale
            opponentGhost = GhostOwlNode(
                replayData: replay,
                sceneHeight: self.frame.height,
                floorHeight: floorH,
                deviceScale: ghostScale
            )
            #if DEBUG
            print("👻 Ghost configured for replay (floorHeight: \(floorH))")
            #endif
        } else {
            #if DEBUG
            print("👻 No ghost for this round (setting score)")
            #endif
        }

        #if DEBUG
        print("🎯 Attack scene configured - Seed: \(seed), Score to beat: \(scoreToBeat ?? -1), Frame: \(self.frame.size)")
        #endif
    }

    // MARK: - Game Lifecycle

    override func startGame() {
        // Validate scene has proper size before starting
        guard self.frame.height > 100, self.frame.width > 100 else {
            #if DEBUG
            print("⚠️ Attack scene cannot start - invalid frame: \(self.frame.size)")
            #endif
            return
        }

        // Reset attack-specific state
        isPlayingGame = false
        gameplayStartTime = 0
        pendingTap = false

        // Call parent to set up the scene first (creates floor)
        super.startGame()

        // Reset ghost recorder with floor height for proper normalization
        let floorH = self.floor?.frame.size.height ?? 0
        ghostRecorder = GhostRecorder(sceneHeight: self.frame.height, floorHeight: floorH)
        #if DEBUG
        print("🎬 Ghost recorder initialized (sceneHeight: \(self.frame.height), floorHeight: \(floorH))")
        #endif

        // Add opponent ghost to scene if available
        if let ghost = opponentGhost {
            // Position ghost at same X as bird
            if let birdX = bird?.position.x {
                ghost.position = CGPoint(x: birdX, y: self.frame.midY)
            }
            ghost.reset()
            addChild(ghost)
            #if DEBUG
            print("👻 Opponent ghost added to scene")
            #endif
        }
    }

    // MARK: - Touch Handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Track tap for ghost recording
        pendingTap = true

        // Call parent touch handling
        super.touchesBegan(touches, with: event)
    }

    // MARK: - Score Tracking

    override func updateScore(_ currentTime: TimeInterval) {
        let previousScore = score
        super.updateScore(currentTime)
        // Notify delegate if score changed (gate passed)
        if score > previousScore {
            attackDelegate?.attackScoreChanged(score: score)
        }
    }

    // MARK: - Update Loop

    override func update(_ currentTime: TimeInterval) {
        // Call parent update first
        super.update(currentTime)

        // Skip if game is over
        guard !birdDeath else { return }

        // Detect when gameplay starts (bird gets physics body)
        if !isPlayingGame, bird?.physicsBody != nil {
            isPlayingGame = true
            gameplayStartTime = currentTime
            ghostRecorder?.start(at: currentTime)
            opponentGhost?.startReplay(at: currentTime)
            #if DEBUG
            print("🎮 Attack gameplay started")
            #endif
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
        // Handle death in Attack mode WITHOUT fireworks (fireworks only at match end)
        if !birdDeath {
            let ghostData = ghostRecorder?.finalize(score: score, deathTime: CACurrentMediaTime())

            // Handle death ourselves to avoid fireworks from parent class
            birdDeath = true
            run(SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false))
            #if DEBUG
            print("🎮 Attack: Bird died with score: \(score)")
            #endif

            // Don't register score or show fireworks - Attack mode handles scoring differently
            // Fireworks will be shown at match end by the result view

            // Notify scene delegate (for UI updates)
            sceneDelegate?.eventBirdDeath()

            // Notify attack delegate with results
            if let data = ghostData {
                #if DEBUG
                print("💀 Attack round complete - Score: \(score)")
                #endif
                attackDelegate?.attackRoundComplete(score: score, ghostData: data)
            }
        }
    }

    // MARK: - Celebrations

    /// Trigger fireworks celebration for match win
    /// Only shows fireworks for winners - losers don't get fireworks
    func celebrateMatchWin() {
        FireworksNode.createFireworksCelebration(for: .platinum, in: self)
        #if DEBUG
        print("🎆 Attack match WIN celebration!")
        #endif
    }

    // MARK: - UI Helpers

    /// Get a summary string for the current challenge state
    var challengeStateDescription: String {
        if let target = scoreToBeat {
            return String(localized: "Beat: \(target)")
        } else {
            return String(localized: "Set the score!")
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

    /// Current score (exposed for forfeit handling)
    var currentScore: Int { score }

    /// Whether the player is actively playing (has started but not died)
    var isActivelyPlaying: Bool { isPlayingGame && !birdDeath }

    /// Capture current ghost data for forfeit (partial game)
    func captureGhostData() -> GhostReplayData {
        if let data = ghostRecorder?.finalize(score: score, deathTime: CACurrentMediaTime()) {
            return data
        }
        // Return empty ghost data if no recorder
        return GhostReplayData(finalScore: score, deathTimestamp: 0, snapshots: [])
    }
}
