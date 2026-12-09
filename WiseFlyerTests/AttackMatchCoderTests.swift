//
//  AttackMatchCoderTests.swift
//  WiseFlyerTests
//
//  Game Center Attack match-data codec: JSON + LZFSE + HMAC signing, the
//  64 KB GKTurnBasedMatch cap, post-decode validation, and the cross-device
//  (opponent's keychain key) decode path.
//

import XCTest
@testable import WiseFlyer

final class AttackMatchCoderTests: XCTestCase {

    private let hmacKeychainKey = "WiseFlyerHMACKey"
    private var savedKey: Data?

    override func setUp() {
        super.setUp()
        savedKey = SecureStorage.getData(forKey: hmacKeychainKey)
    }

    override func tearDown() {
        // Restore the host's signing key so other suites keep verifying.
        if let key = savedKey {
            _ = SecureStorage.setData(key, forKey: hmacKeychainKey)
        } else {
            SecureStorage.removeValue(forKey: hmacKeychainKey)
        }
        super.tearDown()
    }

    // MARK: - Fixtures

    private func ghost(score: Int, frames: Int = 30) -> GhostReplayData {
        let snaps = (0..<frames).map {
            GhostSnapshot(timestampMs: UInt16($0 * 66), yPosition: Int16($0 * 300 - 4000), didTap: $0 % 4 == 0)
        }
        return GhostReplayData(finalScore: score, deathTimestamp: Double(frames) * 0.066, snapshots: snaps)
    }

    private func makeMatch() -> AttackMatch {
        let created = Date(timeIntervalSince1970: 1_750_000_000)
        let round1 = AttackRound(
            roundNumber: 1,
            seed: 0xDEAD_BEEF_CAFE_F00D,
            attempts: [
                RoundAttempt(playerID: "G:alice", score: 12, ghostData: ghost(score: 12),
                             timestamp: created.addingTimeInterval(60), isComplete: true),
                RoundAttempt(playerID: "G:bob", score: 9, ghostData: ghost(score: 9),
                             timestamp: created.addingTimeInterval(120), isComplete: true)
            ],
            scoreToBeat: 12
        )
        let round2 = AttackRound(roundNumber: 2, seed: 42, attempts: [], scoreToBeat: nil)
        return AttackMatch(
            matchID: "match-123",
            createdAt: created,
            currentRoundNumber: 2,
            players: [
                AttackPlayer(playerID: "G:alice", displayName: "Alice", letters: [], isCurrentTurn: false),
                AttackPlayer(playerID: "G:bob", displayName: "Bob", letters: [.A1], isCurrentTurn: true)
            ],
            rounds: [round1, round2],
            status: .active
        )
    }

    /// Legacy (pre-signing) on-the-wire form: LZFSE-compressed JSON, no HMAC.
    private func unsignedPayload(_ match: AttackMatch) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let json = try encoder.encode(match)
        return try (json as NSData).compressed(using: .lzfse) as Data
    }

    private func assertInvalidState(_ match: AttackMatch, file: StaticString = #filePath, line: UInt = #line) throws {
        let payload = try unsignedPayload(match)
        XCTAssertThrowsError(try AttackMatchCoder.decode(payload), file: file, line: line) { error in
            guard case AttackMatchCoderError.invalidMatchState = error else {
                return XCTFail("expected invalidMatchState, got \(error)", file: file, line: line)
            }
        }
        // The signed path must apply the same validation.
        let signed = try AttackMatchCoder.encode(match)
        XCTAssertThrowsError(try AttackMatchCoder.decode(signed), file: file, line: line)
        XCTAssertFalse(AttackMatchCoder.isValidMatchData(signed), file: file, line: line)
    }

    // MARK: - Roundtrip

    func testEncodeDecodeRoundtripPreservesEverything() throws {
        let original = makeMatch()
        let data = try AttackMatchCoder.encode(original)
        let decoded = try AttackMatchCoder.decode(data)

        XCTAssertEqual(decoded.matchID, "match-123")
        XCTAssertEqual(decoded.createdAt.timeIntervalSince1970, original.createdAt.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(decoded.currentRoundNumber, 2)
        XCTAssertEqual(decoded.status, .active)
        XCTAssertEqual(decoded.players.map(\.playerID), ["G:alice", "G:bob"])
        XCTAssertEqual(decoded.players.map(\.displayName), ["Alice", "Bob"])
        XCTAssertEqual(decoded.players[1].letters, [.A1])
        XCTAssertEqual(decoded.players.map(\.isCurrentTurn), [false, true])
        XCTAssertEqual(decoded.rounds.count, 2)
        XCTAssertEqual(decoded.rounds[0].seed, 0xDEAD_BEEF_CAFE_F00D)
        XCTAssertEqual(decoded.rounds[0].scoreToBeat, 12)
        XCTAssertEqual(decoded.rounds[0].attempts.map(\.score), [12, 9])
        XCTAssertEqual(decoded.rounds[0].loserPlayerID(), "G:bob")
        let ghost = try XCTUnwrap(decoded.rounds[0].attempts[0].ghostData)
        XCTAssertEqual(ghost.finalScore, 12)
        XCTAssertEqual(ghost.snapshots.count, 30)
        XCTAssertEqual(ghost.snapshots[5].timestampMs, 330)
        XCTAssertEqual(ghost.snapshots[5].yPosition, -2500)
        XCTAssertEqual(ghost.snapshots.filter(\.didTap).count, 8)
        XCTAssertNil(decoded.rounds[1].scoreToBeat)
        XCTAssertTrue(decoded.rounds[1].attempts.isEmpty)
    }

    func testEncodedDataIsSignedNotPlainCompressedJSON() throws {
        let match = makeMatch()
        let signed = try AttackMatchCoder.encode(match)
        let verifiedPayload = try XCTUnwrap(MatchDataSigning.verify(signed), "encode() output must carry a valid HMAC")
        // The verified payload is the LZFSE-compressed JSON.
        let json = try (verifiedPayload as NSData).decompressed(using: .lzfse) as Data
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: json) as? [String: Any])
    }

    func testLegacyUnsignedDataStillDecodes() throws {
        let decoded = try AttackMatchCoder.decode(try unsignedPayload(makeMatch()))
        XCTAssertEqual(decoded.matchID, "match-123")
        XCTAssertEqual(decoded.rounds.count, 2)
    }

    // MARK: - Tamper rejection

    func testTamperedPayloadByteIsRejected() throws {
        var data = try AttackMatchCoder.encode(makeMatch())
        // Flip a byte inside the compressed payload (past the 32-byte HMAC).
        data[40] ^= 0xFF
        XCTAssertNil(MatchDataSigning.verify(data))
        XCTAssertThrowsError(try AttackMatchCoder.decode(data))
        XCTAssertFalse(AttackMatchCoder.isValidMatchData(data))
    }

    /// The tag is per-device, so a tag this device cannot verify is NOT a reason
    /// to reject (that is exactly what the opponent's data looks like); the
    /// payload still has to decompress, parse and validate.
    func testUnverifiableTagStillDecodesThePayload() throws {
        var data = try AttackMatchCoder.encode(makeMatch())
        data[3] ^= 0x01
        XCTAssertNil(MatchDataSigning.verify(data))
        XCTAssertEqual(try AttackMatchCoder.decode(data).matchID, "match-123")
    }

    // MARK: - Post-decode validation

    func testRejectsZeroCurrentRoundNumber() throws {
        var match = makeMatch()
        match.currentRoundNumber = 0
        try assertInvalidState(match)
    }

    func testRejectsEmptyRounds() throws {
        var match = makeMatch()
        match.rounds = []
        match.currentRoundNumber = 1
        try assertInvalidState(match)
    }

    func testRejectsCurrentRoundMissingFromRounds() throws {
        var match = makeMatch()
        match.currentRoundNumber = 7
        try assertInvalidState(match)
    }

    func testRejectsRoundWithThreeAttempts() throws {
        var match = makeMatch()
        match.rounds[0].attempts.append(
            RoundAttempt(playerID: "G:mallory", score: 1, ghostData: nil, timestamp: Date(), isComplete: true))
        try assertInvalidState(match)
    }

    func testRejectsSevenLetters() throws {
        var match = makeMatch()
        match.players[0].letters = AttackLetter.sequence + [.K]
        try assertInvalidState(match)
    }

    func testRejectsNegativeScore() throws {
        var match = makeMatch()
        match.rounds[0].attempts[1].score = -1
        try assertInvalidState(match)
    }

    func testAcceptsMatchAtLetterLimit() throws {
        var match = makeMatch()
        match.players[0].letters = AttackLetter.sequence
        match.status = .completed
        let decoded = try AttackMatchCoder.decode(try AttackMatchCoder.encode(match))
        XCTAssertEqual(decoded.players[0].letters.count, 6)
        XCTAssertEqual(decoded.loser()?.playerID, "G:alice")
        XCTAssertEqual(decoded.winner()?.playerID, "G:bob")
    }

    // MARK: - Size cap

    private func oversizedMatch() -> AttackMatch {
        var match = makeMatch()
        // ~30k pseudo-random snapshots compress far beyond 64 KB.
        let rng = SeededRandom(seed: 99)
        let snaps = (0..<30_000).map { _ in
            GhostSnapshot(timestampMs: UInt16(rng.nextInt(min: 0, max: 65_000)),
                          yPosition: Int16(rng.nextInt(min: -30_000, max: 30_000)),
                          didTap: rng.nextBool())
        }
        match.rounds[0].attempts[0].ghostData = GhostReplayData(finalScore: 12, deathTimestamp: 60, snapshots: snaps)
        return match
    }

    func testOversizedMatchThrowsDataTooLarge() {
        XCTAssertThrowsError(try AttackMatchCoder.encode(oversizedMatch())) { error in
            guard case AttackMatchCoderError.dataTooLarge(let size) = error else {
                return XCTFail("expected dataTooLarge, got \(error)")
            }
            XCTAssertGreaterThan(size, 64_000)
        }
        XCTAssertEqual(AttackMatchCoder.estimateSize(oversizedMatch()), 0)
    }

    func testOversizedInputIsRejectedBeforeDecompression() {
        let blob = Data(repeating: 0xAB, count: 70_000)
        XCTAssertThrowsError(try AttackMatchCoder.decode(blob)) { error in
            guard case AttackMatchCoderError.dataTooLarge(let size) = error else {
                return XCTFail("expected dataTooLarge, got \(error)")
            }
            XCTAssertEqual(size, 70_000)
        }
    }

    // MARK: - isValidMatchData / estimateSize

    func testIsValidMatchData() throws {
        XCTAssertFalse(AttackMatchCoder.isValidMatchData(Data()))
        XCTAssertFalse(AttackMatchCoder.isValidMatchData(Data("not a match at all, just text".utf8)))
        XCTAssertFalse(AttackMatchCoder.isValidMatchData(Data(repeating: 7, count: 33)))
        XCTAssertTrue(AttackMatchCoder.isValidMatchData(try AttackMatchCoder.encode(makeMatch())))
    }

    func testEstimateSizeMatchesEncodedLength() throws {
        let match = makeMatch()
        let estimate = AttackMatchCoder.estimateSize(match)
        XCTAssertGreaterThan(estimate, 32, "signed output is at least the HMAC plus payload")
        XCTAssertLessThanOrEqual(estimate, 64_000)
        // JSONEncoder key order is not stable run-to-run, so compressed sizes
        // wobble by well over 20% (observed 816 vs 1111 bytes for the same
        // match); the estimate must still be within a factor of two.
        let actual = try AttackMatchCoder.encode(match).count
        XCTAssertGreaterThan(Double(estimate), Double(actual) * 0.5)
        XCTAssertLessThan(Double(estimate), Double(actual) * 2.0)
    }

    func testErrorDescriptionsAreInformative() {
        XCTAssertTrue(AttackMatchCoderError.dataTooLarge(70_000).errorDescription?.contains("70000") ?? false)
        XCTAssertNotNil(AttackMatchCoderError.invalidSignature.errorDescription)
        XCTAssertTrue(AttackMatchCoderError.invalidMatchState("why").errorDescription?.contains("why") ?? false)
    }

    // MARK: - Cross-device (the opponent decodes with THEIR keychain key)

    /// GKTurnBasedMatch.matchData is written on one device and read on the
    /// opponent's. MatchDataSigning keys are random per device (keychain), so
    /// the opponent can never verify the HMAC; decode() then falls back to the
    /// "legacy unsigned" path but hands it the HMAC-PREFIXED bytes, which are
    /// not valid LZFSE. Net effect: every Game Center Attack turn sent by the
    /// other player fails to decode.
    func testOpponentDeviceCanDecodeMatchData() throws {
        let match = makeMatch()
        let fromSender = try AttackMatchCoder.encode(match)

        // Simulate the opponent's device: a different, freshly generated key.
        SecureStorage.removeValue(forKey: hmacKeychainKey)
        _ = MatchDataSigning.sign(Data([1, 2, 3])) // forces a new key into the keychain
        XCTAssertNil(MatchDataSigning.verify(fromSender), "precondition: a different key cannot verify")

        let decoded = try? AttackMatchCoder.decode(fromSender)
        XCTAssertEqual(decoded?.matchID, "match-123")
    }
}
