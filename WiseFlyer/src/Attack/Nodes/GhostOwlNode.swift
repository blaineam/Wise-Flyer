//
//  GhostOwlNode.swift
//  WiseFlyer
//
//  Translucent ghost owl that replays an opponent's flight path
//  during Wise Flyer Attack challenges.
//

import Foundation
import SpriteKit

/// A ghost owl sprite that replays recorded flight data.
/// Displays as a translucent, slightly tinted version of the normal owl.
class GhostOwlNode: SKSpriteNode {

    // MARK: - Properties

    private let replayData: GhostReplayData
    private let sceneHeight: CGFloat
    private var currentSnapshotIndex: Int = 0
    private var startTime: TimeInterval = 0
    private var isPlaying: Bool = false
    private var hasFinished: Bool = false

    // MARK: - Initialization

    /// Create a ghost owl from replay data
    /// - Parameters:
    ///   - replayData: The recorded flight path to replay
    ///   - sceneHeight: Height of the scene for Y position denormalization
    ///   - deviceScale: Scale factor for device (1.0 for iPhone, 2.0 for iPad, 3.0 for Mac)
    init(replayData: GhostReplayData, sceneHeight: CGFloat, deviceScale: CGFloat = 1.0) {
        self.replayData = replayData
        self.sceneHeight = sceneHeight

        let texture = SKTexture(imageNamed: "bird_1")
        super.init(texture: texture, color: .clear, size: texture.size())

        setupAppearance(deviceScale: deviceScale)
        setupAnimation()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    // MARK: - Setup

    private func setupAppearance(deviceScale: CGFloat) {
        // Make translucent with cyan tint for ghost effect
        self.alpha = 0.4
        self.colorBlendFactor = 0.3
        self.color = .cyan

        // No physics - ghost doesn't collide
        self.physicsBody = nil

        // Behind the real bird (which has zPosition 100) but above background
        self.zPosition = 50

        // Scale for device
        if deviceScale > 1.0 {
            self.setScale(deviceScale)
        }
    }

    private func setupAnimation() {
        // Same flapping animation as BirdNode
        let birdTexture1 = SKTexture(imageNamed: "bird_1")
        let birdTexture2 = SKTexture(imageNamed: "bird_2")
        let birdTexture3 = SKTexture(imageNamed: "bird_3")

        birdTexture1.filteringMode = .nearest
        birdTexture2.filteringMode = .nearest
        birdTexture3.filteringMode = .nearest

        let flap = SKAction.animate(with: [birdTexture1, birdTexture2, birdTexture3], timePerFrame: 0.2)
        let flapForever = SKAction.repeatForever(flap)
        run(flapForever, withKey: "ghostFlap")
    }

    // MARK: - Replay Control

    /// Start replaying from the beginning
    /// - Parameter time: The current game time when replay should start
    func startReplay(at time: TimeInterval) {
        self.startTime = time
        self.currentSnapshotIndex = 0
        self.isPlaying = true
        self.hasFinished = false
        self.alpha = 0.4  // Ensure visible
    }

    /// Stop the replay
    func stopReplay() {
        isPlaying = false
    }

    /// Reset the ghost for a new replay
    func reset() {
        currentSnapshotIndex = 0
        startTime = 0
        isPlaying = false
        hasFinished = false
        alpha = 0.4
    }

    // MARK: - Update

    /// Update the ghost position based on elapsed time.
    /// Call this every frame from the scene's update() method.
    /// - Parameter currentTime: Current game time
    func update(_ currentTime: TimeInterval) {
        guard isPlaying, !hasFinished else { return }
        guard !replayData.snapshots.isEmpty else {
            hasFinished = true
            return
        }

        let elapsed = currentTime - startTime
        let elapsedMs = UInt16(min(elapsed * 1000, Double(UInt16.max)))

        // Check if ghost has died (past death timestamp)
        if elapsed >= replayData.deathTimestamp {
            fadeOutAndFinish()
            return
        }

        // Find the appropriate snapshot for current time
        while currentSnapshotIndex < replayData.snapshots.count - 1 {
            let nextSnapshot = replayData.snapshots[currentSnapshotIndex + 1]
            if nextSnapshot.timestampMs <= elapsedMs {
                currentSnapshotIndex += 1
            } else {
                break
            }
        }

        guard currentSnapshotIndex < replayData.snapshots.count else {
            fadeOutAndFinish()
            return
        }

        let snapshot = replayData.snapshots[currentSnapshotIndex]

        // Convert stored Y position back to scene coordinates
        let normalizedY = CGFloat(snapshot.yPosition) / CGFloat(Int16.max)
        var actualY = normalizedY * sceneHeight

        // Interpolate to next snapshot for smooth movement
        if currentSnapshotIndex < replayData.snapshots.count - 1 {
            let nextSnapshot = replayData.snapshots[currentSnapshotIndex + 1]
            let nextNormalizedY = CGFloat(nextSnapshot.yPosition) / CGFloat(Int16.max)
            let nextActualY = nextNormalizedY * sceneHeight

            let timeDiff = nextSnapshot.timestampMs - snapshot.timestampMs
            if timeDiff > 0 {
                let progress = CGFloat(elapsedMs - snapshot.timestampMs) / CGFloat(timeDiff)
                let clampedProgress = min(max(progress, 0), 1)
                actualY = actualY + (nextActualY - actualY) * clampedProgress
            }
        }

        self.position.y = actualY

        // Approximate rotation based on velocity
        updateRotation()

        // Visual feedback for taps (optional: could add particle effect)
        if snapshot.didTap {
            pulseForTap()
        }
    }

    // MARK: - Visual Effects

    private func updateRotation() {
        // Estimate velocity from position changes between snapshots
        if currentSnapshotIndex > 0 {
            let currentSnapshot = replayData.snapshots[currentSnapshotIndex]
            let prevSnapshot = replayData.snapshots[currentSnapshotIndex - 1]
            let velocityY = CGFloat(currentSnapshot.yPosition - prevSnapshot.yPosition)

            // Same rotation formula as BirdNode
            self.zRotation = CGFloat.pi * velocityY * 0.0001
        }
    }

    private func pulseForTap() {
        // Brief alpha pulse to show tap occurred
        let pulse = SKAction.sequence([
            SKAction.fadeAlpha(to: 0.6, duration: 0.05),
            SKAction.fadeAlpha(to: 0.4, duration: 0.1)
        ])
        run(pulse, withKey: "tapPulse")
    }

    private func fadeOutAndFinish() {
        guard !hasFinished else { return }
        hasFinished = true
        isPlaying = false

        // Fade out when ghost dies
        let fadeOut = SKAction.fadeOut(withDuration: 0.5)
        run(fadeOut)
    }

    // MARK: - Properties

    /// True if the ghost is currently playing back
    var isReplayActive: Bool {
        return isPlaying && !hasFinished
    }

    /// The final score achieved in this replay
    var finalScore: Int {
        return replayData.finalScore
    }
}
