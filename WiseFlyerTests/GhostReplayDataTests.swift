//
//  GhostReplayDataTests.swift
//  WiseFlyerTests
//
//  Tests for ghost replay recording and playback functionality.
//

import XCTest
@testable import WiseFlyer

class GhostSnapshotTests: XCTestCase {

    func testSnapshotInitialization() {
        let snapshot = GhostSnapshot(
            timestampMs: 1000,
            yPosition: 16383,
            didTap: true
        )

        XCTAssertEqual(snapshot.timestampMs, 1000)
        XCTAssertEqual(snapshot.yPosition, 16383)
        XCTAssertTrue(snapshot.didTap)
    }

    func testSnapshotMaxTimestamp() {
        let snapshot = GhostSnapshot(
            timestampMs: UInt16.max,
            yPosition: 0,
            didTap: false
        )

        XCTAssertEqual(snapshot.timestampMs, 65535, "Max timestamp should be ~65 seconds")
    }

    func testSnapshotNegativeYPosition() {
        let snapshot = GhostSnapshot(
            timestampMs: 0,
            yPosition: -16383,
            didTap: false
        )

        XCTAssertEqual(snapshot.yPosition, -16383, "Should support negative Y positions")
    }

    func testSnapshotCodable() throws {
        let original = GhostSnapshot(
            timestampMs: 5000,
            yPosition: 8192,
            didTap: true
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(original)

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(GhostSnapshot.self, from: data)

        XCTAssertEqual(decoded.timestampMs, original.timestampMs)
        XCTAssertEqual(decoded.yPosition, original.yPosition)
        XCTAssertEqual(decoded.didTap, original.didTap)
    }
}

class GhostReplayDataTests: XCTestCase {

    // MARK: - Initialization Tests

    func testReplayDataInitialization() {
        let replay = GhostReplayData(
            finalScore: 25,
            deathTimestamp: 45.5,
            snapshots: []
        )

        XCTAssertEqual(replay.version, 1, "Version should default to 1")
        XCTAssertEqual(replay.finalScore, 25)
        XCTAssertEqual(replay.deathTimestamp, 45.5, accuracy: 0.001)
        XCTAssertTrue(replay.snapshots.isEmpty)
    }

    func testReplayDataWithSnapshots() {
        let snapshots = [
            GhostSnapshot(timestampMs: 0, yPosition: 0, didTap: true),
            GhostSnapshot(timestampMs: 67, yPosition: 1000, didTap: false),
            GhostSnapshot(timestampMs: 133, yPosition: 800, didTap: true)
        ]

        let replay = GhostReplayData(
            finalScore: 10,
            deathTimestamp: 30.0,
            snapshots: snapshots
        )

        XCTAssertEqual(replay.snapshots.count, 3)
    }

    // MARK: - Compression Tests

    func testCompressionDecompression() throws {
        let snapshots = createTestSnapshots(count: 100)

        let original = GhostReplayData(
            finalScore: 42,
            deathTimestamp: 60.0,
            snapshots: snapshots
        )

        let compressed = try original.toCompressedData()
        let decompressed = try GhostReplayData.fromCompressedData(compressed)

        XCTAssertEqual(decompressed.version, original.version)
        XCTAssertEqual(decompressed.finalScore, original.finalScore)
        XCTAssertEqual(decompressed.deathTimestamp, original.deathTimestamp, accuracy: 0.001)
        XCTAssertEqual(decompressed.snapshots.count, original.snapshots.count)
    }

    func testCompressionReducesSize() throws {
        let snapshots = createTestSnapshots(count: 900)  // ~60 seconds at 15Hz

        let replay = GhostReplayData(
            finalScore: 50,
            deathTimestamp: 60.0,
            snapshots: snapshots
        )

        let encoder = JSONEncoder()
        let uncompressedData = try encoder.encode(replay)
        let compressedData = try replay.toCompressedData()

        XCTAssertLessThan(compressedData.count, uncompressedData.count,
                          "Compressed data should be smaller than uncompressed")
    }

    func testCompressedDataFitsInMatchDataLimit() throws {
        // 900 snapshots = 60 seconds at 15Hz (typical game)
        let snapshots = createTestSnapshots(count: 900)

        let replay = GhostReplayData(
            finalScore: 100,
            deathTimestamp: 60.0,
            snapshots: snapshots
        )

        let compressed = try replay.toCompressedData()

        // GameCenter matchData limit is 64KB
        let maxSize = 64 * 1024
        XCTAssertLessThan(compressed.count, maxSize,
                          "Compressed replay should fit within 64KB matchData limit. Actual: \(compressed.count) bytes")
    }

    func testEmptyReplayCompression() throws {
        let replay = GhostReplayData(
            finalScore: 0,
            deathTimestamp: 0.1,
            snapshots: []
        )

        let compressed = try replay.toCompressedData()
        let decompressed = try GhostReplayData.fromCompressedData(compressed)

        XCTAssertEqual(decompressed.snapshots.count, 0)
        XCTAssertEqual(decompressed.finalScore, 0)
    }

    // MARK: - Codable Tests

    func testReplayDataCodable() throws {
        let original = GhostReplayData(
            finalScore: 33,
            deathTimestamp: 22.5,
            snapshots: [
                GhostSnapshot(timestampMs: 0, yPosition: 16000, didTap: true),
                GhostSnapshot(timestampMs: 1000, yPosition: 15000, didTap: false)
            ]
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(original)

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(GhostReplayData.self, from: data)

        XCTAssertEqual(decoded.version, original.version)
        XCTAssertEqual(decoded.finalScore, original.finalScore)
        XCTAssertEqual(decoded.snapshots.count, 2)
    }

    // MARK: - Helpers

    private func createTestSnapshots(count: Int) -> [GhostSnapshot] {
        var snapshots: [GhostSnapshot] = []
        let interval: UInt16 = 67  // ~15Hz

        for i in 0..<count {
            let timestamp = UInt16(min(Int(interval) * i, Int(UInt16.max)))
            let yPosition = Int16(sin(Double(i) * 0.1) * Double(Int16.max / 2))
            let didTap = i % 10 == 0  // Tap every ~10 frames

            snapshots.append(GhostSnapshot(
                timestampMs: timestamp,
                yPosition: yPosition,
                didTap: didTap
            ))
        }

        return snapshots
    }
}

class GhostRecorderTests: XCTestCase {

    // MARK: - Basic Recording Tests

    func testRecorderInitialization() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        XCTAssertNotNil(recorder)
    }

    func testRecorderStart() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        let result = recorder.finalize(score: 0, deathTime: 0.0)
        XCTAssertEqual(result.snapshots.count, 0, "Fresh recorder should have no snapshots")
    }

    func testRecordSingleFrame() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        // Record a tap (taps are always recorded)
        recorder.recordFrame(at: 0.0, birdY: 400, didTap: true)

        let result = recorder.finalize(score: 1, deathTime: 1.0)
        XCTAssertEqual(result.snapshots.count, 1)
        XCTAssertTrue(result.snapshots[0].didTap)
    }

    func testRecordTapsAlwaysCaptured() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        // Record multiple rapid taps (faster than 15Hz sample rate)
        recorder.recordFrame(at: 0.00, birdY: 400, didTap: true)
        recorder.recordFrame(at: 0.01, birdY: 410, didTap: true)  // 10ms later
        recorder.recordFrame(at: 0.02, birdY: 420, didTap: true)  // 20ms later

        let result = recorder.finalize(score: 0, deathTime: 0.1)
        XCTAssertEqual(result.snapshots.count, 3, "All taps should be recorded regardless of sample rate")
    }

    func testRecordAt15HzSamplingRate() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        // Simulate 1 second of gameplay at 60fps (no taps)
        for i in 0..<60 {
            let time = Double(i) / 60.0
            recorder.recordFrame(at: time, birdY: 400, didTap: false)
        }

        let result = recorder.finalize(score: 5, deathTime: 1.0)

        // At 15Hz for 1 second, should have ~15 samples
        // Allow for some variance due to timing
        XCTAssertGreaterThanOrEqual(result.snapshots.count, 14)
        XCTAssertLessThanOrEqual(result.snapshots.count, 16)
    }

    // MARK: - Position Normalization Tests

    func testYPositionNormalization() {
        let sceneHeight: CGFloat = 800
        let recorder = GhostRecorder(sceneHeight: sceneHeight, floorHeight: 0)
        recorder.start(at: 0.0)

        // Record at center of screen
        recorder.recordFrame(at: 0.0, birdY: 400, didTap: true)

        let result = recorder.finalize(score: 0, deathTime: 0.1)
        let snapshot = result.snapshots[0]

        // Center should be approximately half of Int16.max
        let expectedY = Int16((400.0 / 800.0) * CGFloat(Int16.max))
        XCTAssertEqual(snapshot.yPosition, expectedY)
    }

    func testYPositionAtBottom() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        recorder.recordFrame(at: 0.0, birdY: 0, didTap: true)

        let result = recorder.finalize(score: 0, deathTime: 0.1)
        XCTAssertEqual(result.snapshots[0].yPosition, 0)
    }

    func testYPositionAtTop() {
        let sceneHeight: CGFloat = 800
        let recorder = GhostRecorder(sceneHeight: sceneHeight, floorHeight: 0)
        recorder.start(at: 0.0)

        recorder.recordFrame(at: 0.0, birdY: sceneHeight, didTap: true)

        let result = recorder.finalize(score: 0, deathTime: 0.1)
        XCTAssertEqual(result.snapshots[0].yPosition, Int16.max)
    }

    // MARK: - Timestamp Tests

    func testTimestampCalculation() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 100.0)  // Start at 100 seconds

        recorder.recordFrame(at: 101.5, birdY: 400, didTap: true)  // 1.5 seconds elapsed

        let result = recorder.finalize(score: 0, deathTime: 102.0)
        XCTAssertEqual(result.snapshots[0].timestampMs, 1500)
    }

    func testTimestampCapAtMax() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        // Record at 70 seconds (beyond UInt16.max milliseconds)
        recorder.recordFrame(at: 70.0, birdY: 400, didTap: true)

        let result = recorder.finalize(score: 0, deathTime: 70.0)
        XCTAssertEqual(result.snapshots[0].timestampMs, UInt16.max)
    }

    // MARK: - Finalize Tests

    func testFinalizeWithScore() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)
        recorder.recordFrame(at: 0.5, birdY: 400, didTap: true)

        let result = recorder.finalize(score: 42, deathTime: 1.0)

        XCTAssertEqual(result.finalScore, 42)
        XCTAssertEqual(result.deathTimestamp, 1.0, accuracy: 0.001)
    }

    func testFinalizeCalculatesDeathTimestamp() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 10.0)  // Game started at t=10
        recorder.recordFrame(at: 10.5, birdY: 400, didTap: true)

        let result = recorder.finalize(score: 5, deathTime: 25.0)  // Died at t=25

        XCTAssertEqual(result.deathTimestamp, 15.0, accuracy: 0.001, "Death timestamp should be relative to start")
    }

    // MARK: - Reset Tests

    func testReset() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)
        recorder.recordFrame(at: 0.5, birdY: 400, didTap: true)
        recorder.recordFrame(at: 1.0, birdY: 450, didTap: true)

        recorder.reset()

        let result = recorder.finalize(score: 0, deathTime: 0.0)
        XCTAssertEqual(result.snapshots.count, 0, "Reset should clear all snapshots")
    }

    func testStartAfterReset() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)

        // First recording session
        recorder.start(at: 0.0)
        recorder.recordFrame(at: 0.5, birdY: 400, didTap: true)

        // Reset and start new session
        recorder.reset()
        recorder.start(at: 100.0)
        recorder.recordFrame(at: 100.5, birdY: 300, didTap: true)

        let result = recorder.finalize(score: 10, deathTime: 101.0)

        XCTAssertEqual(result.snapshots.count, 1)
        XCTAssertEqual(result.snapshots[0].timestampMs, 500, "Timestamp should be relative to new start time")
    }

    // MARK: - Realistic Gameplay Simulation

    func testRealisticGameplayRecording() {
        let recorder = GhostRecorder(sceneHeight: 800, floorHeight: 0)
        recorder.start(at: 0.0)

        // Simulate 30 seconds of gameplay at 60fps with periodic taps
        var currentY: CGFloat = 400
        let gravity: CGFloat = -3
        let tapImpulse: CGFloat = 50

        for frame in 0..<1800 {  // 30 seconds at 60fps
            let time = Double(frame) / 60.0

            // Simulate bird physics
            currentY += gravity
            if currentY < 100 {
                currentY += tapImpulse  // Tap to stay alive
                recorder.recordFrame(at: time, birdY: currentY, didTap: true)
            } else {
                recorder.recordFrame(at: time, birdY: currentY, didTap: false)
            }

            currentY = max(0, min(currentY, 800))
        }

        let result = recorder.finalize(score: 25, deathTime: 30.0)

        // Verify reasonable snapshot count (15Hz * 30s + taps)
        XCTAssertGreaterThan(result.snapshots.count, 400, "Should have sufficient snapshots for 30s game")
        XCTAssertLessThan(result.snapshots.count, 2000, "Should not have excessive snapshots")
        XCTAssertEqual(result.deathTimestamp, 30.0, accuracy: 0.001)
    }
}
