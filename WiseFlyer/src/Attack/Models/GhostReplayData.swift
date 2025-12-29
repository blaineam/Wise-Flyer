//
//  GhostReplayData.swift
//  WiseFlyer
//
//  Compact ghost recording data for opponent replay visualization.
//  Optimized to fit within GKTurnBasedMatch's 64KB matchData limit.
//

import Foundation

/// A single snapshot of the bird's state at a point in time.
/// Uses compact Int16 types to minimize storage (estimated ~6 bytes per snapshot).
struct GhostSnapshot: Codable {
    /// Milliseconds from game start (max ~65 seconds which is plenty for typical games)
    let timestampMs: UInt16

    /// Normalized Y position scaled to Int16 range for compact storage
    /// Actual Y = (yPosition / Int16.max) * sceneHeight
    let yPosition: Int16

    /// True if a tap/flap occurred at this frame
    let didTap: Bool
}

/// Complete ghost replay data for one player's attempt.
/// At 15Hz sampling for 60 seconds = 900 snapshots = ~5.4KB uncompressed.
struct GhostReplayData: Codable {
    /// Data format version for future compatibility
    let version: UInt8

    /// Final score achieved before death
    let finalScore: Int

    /// Time from game start to death (in seconds)
    let deathTimestamp: TimeInterval

    /// Sequence of position/tap snapshots
    var snapshots: [GhostSnapshot]

    init(finalScore: Int, deathTimestamp: TimeInterval, snapshots: [GhostSnapshot]) {
        self.version = 1
        self.finalScore = finalScore
        self.deathTimestamp = deathTimestamp
        self.snapshots = snapshots
    }

    /// Compress the replay data for efficient storage in matchData
    func toCompressedData() throws -> Data {
        let encoder = JSONEncoder()
        let json = try encoder.encode(self)
        return try (json as NSData).compressed(using: .lzfse) as Data
    }

    /// Decompress replay data from matchData storage
    static func fromCompressedData(_ data: Data) throws -> GhostReplayData {
        let decompressed = try (data as NSData).decompressed(using: .lzfse) as Data
        return try JSONDecoder().decode(GhostReplayData.self, from: decompressed)
    }
}

/// Records bird positions during gameplay for ghost replay.
class GhostRecorder {
    private var snapshots: [GhostSnapshot] = []
    private var startTime: TimeInterval = 0
    private let sceneHeight: CGFloat
    private let sampleInterval: TimeInterval = 1.0 / 15.0  // 15 Hz sampling
    private var lastSampleTime: TimeInterval = 0

    init(sceneHeight: CGFloat) {
        self.sceneHeight = sceneHeight
    }

    /// Call this when gameplay starts
    func start(at time: TimeInterval) {
        startTime = time
        lastSampleTime = time
        snapshots = []
    }

    /// Record the current frame. Call this every update().
    /// - Parameters:
    ///   - time: Current game time
    ///   - birdY: Bird's Y position
    ///   - didTap: True if the player tapped this frame
    func recordFrame(at time: TimeInterval, birdY: CGFloat, didTap: Bool) {
        // Always record taps immediately for accurate replay
        // Sample position at fixed interval to keep data compact
        let shouldSample = didTap || (time - lastSampleTime >= sampleInterval)

        guard shouldSample else { return }

        lastSampleTime = time
        let elapsed = time - startTime

        // Cap at UInt16.max (~65 seconds)
        let timestampMs = UInt16(min(elapsed * 1000, Double(UInt16.max)))

        // Normalize Y position to Int16 range for compact storage
        let normalizedY = Int16((birdY / sceneHeight) * CGFloat(Int16.max))

        snapshots.append(GhostSnapshot(
            timestampMs: timestampMs,
            yPosition: normalizedY,
            didTap: didTap
        ))
    }

    /// Finalize and return the ghost replay data
    func finalize(score: Int, deathTime: TimeInterval) -> GhostReplayData {
        return GhostReplayData(
            finalScore: score,
            deathTimestamp: deathTime - startTime,
            snapshots: snapshots
        )
    }

    /// Reset for a new recording session
    func reset() {
        snapshots = []
        startTime = 0
        lastSampleTime = 0
    }
}
