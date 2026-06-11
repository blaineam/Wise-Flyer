//
//  PortableAttackMatchTests.swift
//  WiseFlyerTests
//
//  Hermetic tests for the platform-agnostic Attack match model — turn
//  logic, letter assignment, round/loser resolution, the compact binary
//  iMessage serialization (encodeToURLString/decode), and HMAC match-data
//  signing. PortableAttackMatch (649 executable lines) and
//  MatchDataSigning were 0% covered before these.
//

import XCTest
@testable import WiseFlyer

class PortableAttackMatchTests: XCTestCase {

    private func makeMatch(withPlayer2: Bool = true) -> PortableAttackMatch {
        PortableAttackMatch(
            matchID: "11111111-2222-3333-4444-555555555555",
            player1: PortablePlayer(playerID: "p1", displayName: "Ada"),
            player2: withPlayer2 ? PortablePlayer(playerID: "p2", displayName: "Brendan") : nil,
            currentTurnPlayerID: "p1"
        )
    }

    private func makeGhost(score: Int) -> GhostReplayData {
        var snapshots: [GhostSnapshot] = []
        for i in 0..<20 {
            let ts = UInt16(i * 66)
            let y = Int16(i * 100)
            let tap = (i % 3 == 0)
            snapshots.append(GhostSnapshot(timestampMs: ts, yPosition: y, didTap: tap))
        }
        return GhostReplayData(finalScore: score, deathTimestamp: 12.5, snapshots: snapshots)
    }

    // MARK: - Turn logic

    func testTurnLogicAcrossARound() {
        var match = makeMatch()
        match.startNewRound(firstPlayerID: "p1")
        XCTAssertEqual(match.currentRoundNumber, 2)
        XCTAssertEqual(match.rounds.count, 1)

        // Empty round: only the designated first player may act.
        XCTAssertTrue(match.isPlayerTurn("p1"))
        XCTAssertFalse(match.isPlayerTurn("p2"))

        // p1 submits a complete attempt: turn flips to p2.
        var round = match.rounds[0]
        round.attempts.append(PortableAttempt(playerID: "p1", score: 10, isComplete: true))
        match.rounds[0] = round
        XCTAssertFalse(match.isPlayerTurn("p1"), "p1 already submitted")
        XCTAssertTrue(match.isPlayerTurn("p2"))

        // p2 also submits: nobody's turn until a new round starts.
        round.attempts.append(PortableAttempt(playerID: "p2", score: 7, isComplete: true))
        match.rounds[0] = round
        XCTAssertFalse(match.isPlayerTurn("p1"))
        XCTAssertFalse(match.isPlayerTurn("p2"))

        // Loser of the round is the lower score; ties have no loser.
        XCTAssertEqual(match.rounds[0].loserPlayerID(), "p2")
        XCTAssertEqual(match.rounds[0].attempt(for: "p1")?.score, 10)
    }

    func testPlayerAndOpponentLookup() {
        let match = makeMatch()
        XCTAssertEqual(match.player(for: "p1")?.displayName, "Ada")
        XCTAssertEqual(match.opponent(for: "p1")?.playerID, "p2")
        XCTAssertEqual(match.opponent(for: "p2")?.playerID, "p1")
        XCTAssertNil(match.player(for: "nobody"))
        XCTAssertNil(match.opponent(for: "nobody"))
    }

    // MARK: - Letters + match end

    func testAssignLetterProgressionEndsMatch() {
        var match = makeMatch()

        // Letters accumulate in the canonical A-T-T-A-C-K order.
        match.assignLetter(to: "p1")
        match.assignLetter(to: "p1")
        XCTAssertEqual(match.player1.letters, Array(AttackLetter.sequence.prefix(2)))
        XCTAssertEqual(match.player1.letterCount, 2)
        XCTAssertFalse(match.player1.hasLost)

        match.checkForMatchEnd()
        XCTAssertEqual(match.status, .active)

        // Spell the rest: player1 has lost, match completes.
        for _ in 2..<AttackLetter.sequence.count { match.assignLetter(to: "p1") }
        XCTAssertTrue(match.player1.hasLost)
        // Overflow assignment must not exceed the sequence.
        match.assignLetter(to: "p1")
        XCTAssertEqual(match.player1.letterCount, AttackLetter.sequence.count)

        match.checkForMatchEnd()
        XCTAssertEqual(match.status, .completed)

        // player2 letters route independently.
        match.assignLetter(to: "p2")
        XCTAssertEqual(match.player2?.letters, [AttackLetter.sequence[0]])
    }

    // MARK: - Binary serialization roundtrip

    func testBinaryEncodeDecodeRoundtripPreservesMatch() throws {
        var match = makeMatch()
        match.assignLetter(to: "p1")
        match.assignLetter(to: "p2")
        match.startNewRound(firstPlayerID: "p2")
        var round = match.rounds[0]
        round.attempts.append(PortableAttempt(
            playerID: "p2", score: 42, ghostData: makeGhost(score: 42), isComplete: true))
        round.attempts.append(PortableAttempt(
            playerID: "p1", score: 17, ghostData: makeGhost(score: 17), isComplete: true))
        match.rounds[0] = round

        let encoded = try XCTUnwrap(match.encodeToURLString(), "Encoding must succeed")
        let decoded = try XCTUnwrap(PortableAttackMatch.decode(from: encoded), "Decoding must succeed")

        XCTAssertEqual(decoded.matchID, match.matchID)
        XCTAssertEqual(decoded.currentRoundNumber, match.currentRoundNumber)
        XCTAssertEqual(decoded.currentTurnPlayerID, "p2")
        XCTAssertEqual(decoded.player1.playerID, "p1")
        XCTAssertEqual(decoded.player1.displayName, "Ada")
        XCTAssertEqual(decoded.player1.letters, match.player1.letters)
        XCTAssertEqual(decoded.player2?.playerID, "p2")
        XCTAssertEqual(decoded.player2?.letters, match.player2?.letters)
        XCTAssertEqual(decoded.rounds.count, 1)
        let dr = try XCTUnwrap(decoded.rounds.first)
        XCTAssertEqual(dr.roundNumber, match.rounds[0].roundNumber)
        XCTAssertEqual(dr.seed, match.rounds[0].seed)
        XCTAssertEqual(dr.attempts.map(\.score), [42, 17])
        XCTAssertEqual(dr.attempts.map(\.isComplete), [true, true])
        let ghost = try XCTUnwrap(dr.attempts[0].ghostData)
        XCTAssertEqual(ghost.finalScore, 42)
        // The binary encoder downsamples ghosts to every 3rd frame by design
        // (20 source snapshots -> indices 0,3,...,18 = 7 survive).
        XCTAssertEqual(ghost.snapshots.count, 7)
        XCTAssertTrue(ghost.snapshots.allSatisfy(\.didTap),
                      "Source taps land on every 3rd frame, exactly the sampled ones")
        XCTAssertEqual(ghost.snapshots.map(\.yPosition), [0, 300, 600, 900, 1200, 1500, 1800])
        // Garbage input must decode to nil, not crash.
        XCTAssertNil(PortableAttackMatch.decode(from: "definitely-not-base64!!"))
    }

    func testEncodeWithoutPlayer2Roundtrips() throws {
        let match = makeMatch(withPlayer2: false)
        let encoded = try XCTUnwrap(match.encodeToURLString())
        let decoded = try XCTUnwrap(PortableAttackMatch.decode(from: encoded))
        XCTAssertNil(decoded.player2)
        XCTAssertEqual(decoded.player1.playerID, "p1")
    }

    // MARK: - HMAC signing

    func testMatchDataSigningRoundtripAndTamperRejection() {
        let payload = Data("attack match state v2".utf8)

        let signed = MatchDataSigning.sign(payload)
        XCTAssertEqual(signed.count, payload.count + 32, "32-byte HMAC prefix")
        XCTAssertEqual(MatchDataSigning.verify(signed), payload)

        // Flip one payload byte: verification must fail.
        var tampered = signed
        tampered[signed.count - 1] ^= 0x01
        XCTAssertNil(MatchDataSigning.verify(tampered))

        // Flip one HMAC byte: verification must fail.
        var badMac = signed
        badMac[0] ^= 0x01
        XCTAssertNil(MatchDataSigning.verify(badMac))

        // Too-short blobs are rejected outright.
        XCTAssertNil(MatchDataSigning.verify(Data(count: 32)))
    }
}
