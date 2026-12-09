//
//  PortableAttackMatchHardeningTests.swift
//  WiseFlyerTests
//
//  PortableAttackMatch.decode(from:) is fed straight from an iMessage URL that
//  the OTHER player authored. These tests cover every decode path ("b"
//  binary, "c" compressed JSON, legacy base64 JSON, percent-encoded) and
//  hostile input: truncation at every byte, oversize length fields, absurd
//  counts, and invariant-violating states.
//

import XCTest
@testable import WiseFlyer

final class PortableAttackMatchHardeningTests: XCTestCase {

    // MARK: - Fixtures

    private func makeMatch(ghostInLastAttempt: Bool = false) -> PortableAttackMatch {
        let ghost = GhostReplayData(
            finalScore: 4,
            deathTimestamp: 3.5,
            snapshots: (0..<12).map { GhostSnapshot(timestampMs: UInt16($0 * 66), yPosition: Int16($0 * 1000), didTap: $0.isMultiple(of: 2)) }
        )
        return PortableAttackMatch(
            matchID: "11111111-2222-3333-4444-555555555555",
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            currentRoundNumber: 2,
            player1: PortablePlayer(playerID: "p1-device", displayName: "Ada", letters: [.A1]),
            player2: PortablePlayer(playerID: "p2-device", displayName: "Brendan"),
            rounds: [
                PortableRound(roundNumber: 1, seed: 77, attempts: [
                    PortableAttempt(playerID: "p2-device", score: 6, isComplete: true),
                    PortableAttempt(playerID: "p1-device", score: 6, isComplete: true)
                ], scoreToBeat: 6),
                PortableRound(roundNumber: 2, seed: 78, attempts: ghostInLastAttempt
                              ? [PortableAttempt(playerID: "p1-device", score: 4, ghostData: ghost, isComplete: true)]
                              : [PortableAttempt(playerID: "p1-device", score: 4, isComplete: true)],
                              scoreToBeat: 4)
            ],
            status: .active,
            currentTurnPlayerID: "p2-device"
        )
    }

    /// Raw (uncompressed) binary-v2 bytes behind a "b…" string.
    private func rawBinary(_ urlString: String) throws -> Data {
        XCTAssertTrue(urlString.hasPrefix("b"))
        let compressed = try XCTUnwrap(Data(base64Encoded: String(urlString.dropFirst())))
        return try (compressed as NSData).decompressed(using: .lzfse) as Data
    }

    private func binaryString(_ raw: Data) throws -> String {
        "b" + (try (raw as NSData).compressed(using: .lzfse) as Data).base64EncodedString()
    }

    private func compressedJSONString(_ match: PortableAttackMatch) throws -> String {
        let json = try JSONEncoder().encode(match)
        return "c" + (try (json as NSData).compressed(using: .lzfse) as Data).base64EncodedString()
    }

    private func assertSameMatch(_ a: PortableAttackMatch?, _ b: PortableAttackMatch,
                                 file: StaticString = #filePath, line: UInt = #line) {
        guard let a else { return XCTFail("decode returned nil", file: file, line: line) }
        XCTAssertEqual(a.matchID, b.matchID, file: file, line: line)
        XCTAssertEqual(a.currentRoundNumber, b.currentRoundNumber, file: file, line: line)
        XCTAssertEqual(a.currentTurnPlayerID, b.currentTurnPlayerID, file: file, line: line)
        XCTAssertEqual(a.player1.playerID, b.player1.playerID, file: file, line: line)
        XCTAssertEqual(a.player1.letters, b.player1.letters, file: file, line: line)
        XCTAssertEqual(a.player2?.displayName, b.player2?.displayName, file: file, line: line)
        XCTAssertEqual(a.rounds.map(\.roundNumber), b.rounds.map(\.roundNumber), file: file, line: line)
        XCTAssertEqual(a.rounds.map(\.seed), b.rounds.map(\.seed), file: file, line: line)
        XCTAssertEqual(a.rounds.flatMap { $0.attempts.map(\.score) }, b.rounds.flatMap { $0.attempts.map(\.score) }, file: file, line: line)
    }

    // MARK: - Decode paths

    func testCompressedJSONPathDecodes() throws {
        let match = makeMatch(ghostInLastAttempt: true)
        let decoded = PortableAttackMatch.decode(from: try compressedJSONString(match))
        assertSameMatch(decoded, match)
        XCTAssertEqual(decoded?.rounds[1].attempts[0].ghostData?.snapshots.count, 12, "c path keeps every ghost frame")
    }

    func testLegacyBase64JSONPathDecodes() throws {
        let match = makeMatch()
        let legacy = try JSONEncoder().encode(match).base64EncodedString()
        assertSameMatch(PortableAttackMatch.decode(from: legacy), match)
    }

    func testPercentEncodedBinaryDecodes() throws {
        // Whether the base64 holds "+", "/" or "=" depends on the compressor's
        // exact output, so vary the opponent's name (deterministically) until
        // it does; otherwise the test would prove nothing about escaping.
        var match = makeMatch(ghostInLastAttempt: true)
        var encoded = try XCTUnwrap(match.encodeToURLString())
        var suffix = 0
        while !encoded.contains(where: { "+/=".contains($0) }) && suffix < 64 {
            suffix += 1
            match.player2 = PortablePlayer(playerID: "p2-device", displayName: "Brendan\(suffix)")
            encoded = try XCTUnwrap(match.encodeToURLString())
        }
        let escaped = try XCTUnwrap(encoded.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        XCTAssertNotEqual(escaped, encoded, "fixture must actually contain escapable base64 characters")
        assertSameMatch(PortableAttackMatch.decode(from: escaped), match)
    }

    func testBinaryRoundtripDownsamplesGhostToEveryThirdFrame() throws {
        let match = makeMatch(ghostInLastAttempt: true)
        let decoded = PortableAttackMatch.decode(from: try XCTUnwrap(match.encodeToURLString()))
        let ghost = try XCTUnwrap(decoded?.rounds[1].attempts[0].ghostData)
        XCTAssertEqual(ghost.snapshots.count, 4, "frames 0,3,6,9 of 12")
        XCTAssertEqual(ghost.snapshots.map(\.timestampMs), [0, 198, 396, 594])
        XCTAssertEqual(ghost.snapshots.map(\.yPosition), [0, 3000, 6000, 9000])
        XCTAssertEqual(ghost.snapshots.map(\.didTap), [true, false, true, false])
        XCTAssertEqual(ghost.finalScore, 4)
        XCTAssertEqual(ghost.deathTimestamp, 3.5, accuracy: 0.0001)
    }

    func testGhostOnlyKeptForCurrentRound() throws {
        var match = makeMatch(ghostInLastAttempt: true)
        // Give the old round a ghost too — it must be dropped to save URL space.
        match.rounds[0].attempts[0].ghostData = GhostReplayData(finalScore: 6, deathTimestamp: 1, snapshots: [])
        let decoded = PortableAttackMatch.decode(from: try XCTUnwrap(match.encodeToURLString()))
        XCTAssertNil(decoded?.rounds[0].attempts[0].ghostData)
        XCTAssertNotNil(decoded?.rounds[1].attempts[0].ghostData)
    }

    // MARK: - Malformed input

    func testGarbageAndMalformedEnvelopesReturnNil() {
        for input in ["", "b", "c", "b!!!!", "c!!!!", "%ZZ", "b%ZZ", "bAAAA", "cAAAA",
                      "not-base64-at-all", Data("{}".utf8).base64EncodedString()] {
            XCTAssertNil(PortableAttackMatch.decode(from: input), "accepted \(input.debugDescription)")
        }
    }

    func testWrongBinaryVersionIsRejected() throws {
        var raw = try rawBinary(try XCTUnwrap(makeMatch().encodeToURLString()))
        raw[0] = 3
        XCTAssertNil(PortableAttackMatch.decode(from: try binaryString(raw)))
    }

    func testTruncationAtEveryByteIsRejectedWithoutCrashing() throws {
        let raw = try rawBinary(try XCTUnwrap(makeMatch().encodeToURLString()))
        XCTAssertNotNil(PortableAttackMatch.decode(from: try binaryString(raw)), "control: untruncated decodes")
        for length in 1..<raw.count {
            let decoded = PortableAttackMatch.decode(from: try binaryString(raw.prefix(length)))
            XCTAssertNil(decoded, "prefix of \(length)/\(raw.count) bytes decoded")
        }
    }

    func testTruncationInsideTrailingGhostNeverYieldsAPartialGhost() throws {
        let match = makeMatch(ghostInLastAttempt: true)
        let raw = try rawBinary(try XCTUnwrap(match.encodeToURLString()))
        for length in 1..<raw.count {
            guard let decoded = PortableAttackMatch.decode(from: try binaryString(raw.prefix(length))) else { continue }
            // A truncated ghost may be dropped, but never half-decoded.
            if let ghost = decoded.rounds.last?.attempts.last?.ghostData {
                XCTAssertEqual(ghost.snapshots.count, 4, "partial ghost at prefix \(length)")
            }
        }
    }

    func testOversizedStringLengthIsRejected() {
        var raw = Data([2, 200])               // version 2, matchID claims 200 bytes…
        raw.append(Data("short".utf8))         // …but only 5 follow
        XCTAssertNil(PortableAttackMatch.decode(from: try! binaryString(raw)))
    }

    func testAbsurdRoundCountIsRejected() throws {
        var raw = try rawBinary(try XCTUnwrap(makeMatch().encodeToURLString()))
        let roundCountOffset = try roundCountByteOffset(in: raw)
        XCTAssertEqual(raw[roundCountOffset], 2, "fixture sanity: two rounds")
        raw[roundCountOffset] = 255
        XCTAssertNil(PortableAttackMatch.decode(from: try binaryString(raw)))
    }

    func testAbsurdLetterCountIsClampedToSix() throws {
        var raw = try rawBinary(try XCTUnwrap(makeMatch().encodeToURLString()))
        let offset = try player1LetterCountOffset(in: raw)
        XCTAssertEqual(raw[offset], 1, "fixture sanity: player1 has one letter")
        raw[offset] = 200
        let decoded = try XCTUnwrap(PortableAttackMatch.decode(from: try binaryString(raw)))
        XCTAssertEqual(decoded.player1.letters, AttackLetter.sequence, "a peer cannot claim more than ATTACK")
        XCTAssertTrue(decoded.player1.hasLost)
    }

    // MARK: - Invariant validation (SECURITY_AUDIT #3 / #7)

    // validate() runs after every decode path (binary, compressed JSON, legacy JSON).

    func testDecodeRejectsNegativeScore() throws {
        var match = makeMatch()
        match.rounds[1].attempts[0].score = -5
        let decoded = PortableAttackMatch.decode(from: try XCTUnwrap(match.encodeToURLString()))
        XCTAssertNil(decoded)
    }

    func testDecodeRejectsMissingCurrentRound() throws {
        var match = makeMatch()
        match.currentRoundNumber = 9
        let decoded = PortableAttackMatch.decode(from: try compressedJSONString(match))
        XCTAssertNil(decoded)
    }

    func testDecodeRejectsThreeAttemptsInARound() throws {
        var match = makeMatch()
        match.rounds[0].attempts.append(PortableAttempt(playerID: "p3", score: 1, isComplete: true))
        let decoded = PortableAttackMatch.decode(from: try compressedJSONString(match))
        XCTAssertNil(decoded)
    }

    func testDecodeRejectsSevenLettersViaJSON() throws {
        var match = makeMatch()
        match.player1.letters = AttackLetter.sequence + [.K]
        let decoded = PortableAttackMatch.decode(from: try compressedJSONString(match))
        XCTAssertNil(decoded)
    }

    func testValidMatchPassesValidate() {
        XCTAssertTrue(makeMatch().validate())
        XCTAssertTrue(makeMatch(ghostInLastAttempt: true).validate())
    }

    func testValidateRejectsEmptyRoundsAndNonPositiveRound() {
        var m = makeMatch()
        m.currentRoundNumber = 0
        XCTAssertFalse(m.validate())
        // A fresh match (no rounds yet) is valid; a non-empty match whose current round is missing is not.
        m = makeMatch()
        m.currentRoundNumber = 99
        XCTAssertFalse(m.validate())
        m.rounds = []
        XCTAssertTrue(m.validate())
    }

    /// encodeToURLString traps on out-of-range integers / >255-byte strings, and
    /// decoded JSON is peer-authored: validate() must refuse what cannot round-trip.
    func testDecodeRejectsValuesTheBinaryEncoderCannotRepresent() throws {
        var m = makeMatch()
        m.rounds[1].attempts[0].score = Int(Int16.max) + 1
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))

        m = makeMatch()
        m.rounds[1].scoreToBeat = Int(Int16.max) + 1
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))

        m = makeMatch()
        m.currentRoundNumber = Int(UInt16.max) + 1
        m.rounds[1] = PortableRound(roundNumber: m.currentRoundNumber, seed: 1)
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))

        m = makeMatch()
        m.player1 = PortablePlayer(playerID: String(repeating: "x", count: 256), displayName: "Ada")
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))

        m = makeMatch()
        m.rounds[1].attempts[0].ghostData = GhostReplayData(finalScore: Int(Int16.max) + 1, deathTimestamp: 1, snapshots: [])
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))

        m = makeMatch()
        m.rounds = (1...256).map { PortableRound(roundNumber: $0, seed: 1) }
        m.currentRoundNumber = 1
        XCTAssertNil(PortableAttackMatch.decode(from: try compressedJSONString(m)))
    }

    func testLimitValuesStillRoundTripThroughBinaryEncoder() throws {
        var m = makeMatch()
        m.rounds[1].attempts[0].score = Int(Int16.max)
        m.rounds[1].scoreToBeat = Int(Int16.max)
        m.player1 = PortablePlayer(playerID: String(repeating: "x", count: 255), displayName: "Ada")
        let decoded = PortableAttackMatch.decode(from: try compressedJSONString(m))
        XCTAssertNotNil(decoded)
        // Must not trap, and must decode again.
        XCTAssertNotNil(PortableAttackMatch.decode(from: try XCTUnwrap(decoded?.encodeToURLString())))
    }

    func testOversizedLinkIsRejectedBeforeDecoding() {
        let huge = "b" + String(repeating: "A", count: PortableAttackMatch.maxEncodedLength + 1)
        XCTAssertNil(PortableAttackMatch.decode(from: huge))
    }

    // MARK: - Byte-offset helpers (binary format v2)

    private func skipString(_ raw: Data, _ offset: inout Int) {
        offset += 1 + Int(raw[offset])
    }

    private func player1LetterCountOffset(in raw: Data) throws -> Int {
        var o = 1                 // version
        skipString(raw, &o)       // matchID
        o += 8 + 2 + 1            // createdAt, roundNum, status
        skipString(raw, &o)       // turn player
        skipString(raw, &o)       // p1 id
        skipString(raw, &o)       // p1 name
        return o
    }

    private func roundCountByteOffset(in raw: Data) throws -> Int {
        var o = try player1LetterCountOffset(in: raw) + 1
        XCTAssertEqual(raw[o], 1, "player2 present flag")
        o += 1
        skipString(raw, &o)       // p2 id
        skipString(raw, &o)       // p2 name
        o += 1                    // p2 letters
        return o
    }
}
