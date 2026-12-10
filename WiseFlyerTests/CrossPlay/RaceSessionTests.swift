import XCTest
@testable import WiseFlyer

final class RaceWireTests: XCTestCase {
    private func json(_ m: RaceMsg) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(m)) as? [String: Any])
    }

    func testEncodesTheWebWireFormat() throws {
        XCTAssertEqual(try json(.start(seed: "18446744073709551615")) as NSDictionary, ["k": "wf-start", "seed": "18446744073709551615"])
        XCTAssertEqual(try json(.tap(frame: 12)) as NSDictionary, ["k": "wf-tap", "f": 12])
        XCTAssertEqual(try json(.end(frame: 90, score: 3, hash: "77")) as NSDictionary, ["k": "wf-end", "f": 90, "score": 3, "hash": "77"])
    }

    func testDecodesWebMessagesIncludingExtraFields() throws {
        let dec = JSONDecoder()
        XCTAssertEqual(try dec.decode(RaceMsg.self, from: Data(#"{"k":"wf-start","seed":"42","w":390,"h":844}"#.utf8)), .start(seed: "42"))
        XCTAssertEqual(try dec.decode(RaceMsg.self, from: Data(#"{"k":"wf-tap","f":7}"#.utf8)), .tap(frame: 7))
        XCTAssertEqual(try dec.decode(RaceMsg.self, from: Data(#"{"k":"wf-end","f":9,"score":2,"hash":"5"}"#.utf8)), .end(frame: 9, score: 2, hash: "5"))
        XCTAssertEqual(try dec.decode(RaceMsg.self, from: Data(#"{"k":"result","index":1}"#.utf8)), .unknown("result"))
    }

    func testSeedParsingRejectsNonU64() {
        XCTAssertEqual(RaceMsg.parseSeed("18446744073709551615"), UInt64.max)
        XCTAssertNil(RaceMsg.parseSeed("18446744073709551616"))
        XCTAssertNil(RaceMsg.parseSeed("-1")); XCTAssertNil(RaceMsg.parseSeed("abc")); XCTAssertNil(RaceMsg.parseSeed(""))
    }
}

final class RaceSessionTests: XCTestCase {
    /// Deterministic flap script: a flap every `period` frames.
    private func run(_ s: inout RaceSession, frames: Int, period: Int) -> [RaceMsg] {
        var out: [RaceMsg] = []
        for f in 1...frames {
            s.tick(flap: f % period == 1)
            out += s.drainOutbox()
            if s.me.dead { break }
        }
        return out
    }

    func testTwoPeersAgreeOnScoreAndHashWithLateTaps() {
        let seed: UInt64 = 0xDEADBEEFCAFEF00D
        var a = RaceSession(seed: seed), b = RaceSession(seed: seed)
        a.addOpponent(2); b.addOpponent(1)
        var queue: [RaceMsg] = []   // A's messages delivered to B only after A has finished (worst-case lateness)
        for f in 1...3000 {
            a.tick(flap: f % 24 == 1)
            queue += a.drainOutbox()
            b.tick(flap: f % 31 == 1)
            for m in b.drainOutbox() { a.receive(from: 2, m) }
            if a.me.dead && b.me.dead { break }
        }
        for m in queue { b.receive(from: 1, m) }       // everything arrives late → rewind + replay
        for _ in 0..<10 { a.tick(flap: false); b.tick(flap: false) }
        XCTAssertTrue(a.me.dead && b.me.dead)
        XCTAssertEqual(a.opponents[2]?.game.score, b.me.score)
        XCTAssertEqual(b.opponents[1]?.game.score, a.me.score)
        XCTAssertEqual(a.opponents[2]?.verified, true)
        XCTAssertEqual(b.opponents[1]?.verified, true, "B's re-simulation of A must hash-match A's wf-end")
        XCTAssertEqual(a.rows(myId: 1).map(\.score), b.rows(myId: 2).map(\.score))
    }

    func testTamperedEndHashIsFlagged() {
        var a = RaceSession(seed: 5), b = RaceSession(seed: 5)
        b.addOpponent(1)
        var msgs = run(&a, frames: 2000, period: 25)
        guard case .end(let f, let s, _)? = msgs.last else { return XCTFail("run should end in death") }
        msgs[msgs.count - 1] = .end(frame: f, score: s, hash: "1")
        for m in msgs { b.receive(from: 1, m) }
        for _ in 0..<(f + 5) { b.tick(flap: false) }
        XCTAssertEqual(b.opponents[1]?.verified, false)
    }

    func testStandingsOrderByScoreThenLaterDeath() {
        var a = RaceSession(seed: 9)
        a.addOpponent(2)
        _ = run(&a, frames: 2000, period: 25)
        let rows = a.rows(myId: 1)
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[0].score >= rows[1].score)
    }

    func testLeavingOpponentCountsAsFinished() {
        var a = RaceSession(seed: 3)
        a.addOpponent(2)
        a.opponentLeft(2)
        _ = run(&a, frames: 2000, period: 25)
        XCTAssertTrue(a.isOver(myId: 1), "a departed peer must not hold the results screen hostage")
    }

    func testRejectsAbsurdTapFrames() {
        var a = RaceSession(seed: 3)
        a.receive(from: 2, .tap(frame: 0)); a.receive(from: 2, .tap(frame: -4)); a.receive(from: 2, .tap(frame: 5_000_000))
        XCTAssertTrue(a.opponents.isEmpty)
    }

    func testPerOpponentTapCapBoundsAHostilePeer() {
        var a = RaceSession(seed: 3)
        for f in 1...(RaceSession.maxTapsPerOpponent + 500) { a.receive(from: 2, .tap(frame: f)) }
        XCTAssertEqual(a.opponents[2]?.taps.count, RaceSession.maxTapsPerOpponent)
        // A different peer is unaffected by the cap.
        a.receive(from: 3, .tap(frame: 1))
        XCTAssertEqual(a.opponents[3]?.taps.count, 1)
    }

    func testFirstEndWinsAndRepeatsAreIgnored() {
        var a = RaceSession(seed: 3)
        a.receive(from: 2, .end(frame: 10, score: 1, hash: "1"))
        a.receive(from: 2, .end(frame: 20, score: 9, hash: "2"))
        XCTAssertEqual(a.opponents[2]?.end, RaceSession.End(frame: 10, score: 1, hash: "1"))
    }

    func testResendCoversEveryTapAndTheEnd() {
        var a = RaceSession(seed: 11)
        let sent = run(&a, frames: 2000, period: 25)
        XCTAssertEqual(a.resendMessages(), sent)
    }

    // MARK: results wait for opponents' reports (late tap / late end / timeout)

    /// "Me" (id 1) dies quickly; opponent id 2 really flies longer, but only its FIRST tap has
    /// arrived, so my prediction has it falling to its death. Returns me, and the opponent's
    /// full true message stream (taps then end), which the test delivers LATE.
    private func lateScenario(seed: UInt64 = 0xC0FFEE) -> (me: RaceSession, theirs: [RaceMsg], end: RaceSession.End) {
        var opp = RaceSession(seed: seed)
        let theirs = run(&opp, frames: 3000, period: 22)
        guard case .end(let f, let sc, let h)? = theirs.last else { fatalError("opponent run must end in death") }
        var me = RaceSession(seed: seed)
        me.addOpponent(2)
        me.receive(from: 2, theirs[0])                    // only the first tap got through
        // I flap once and die.
        for f in 1...3000 where !me.me.dead { me.tick(flap: f == 1) }
        for _ in 0..<5 { me.tick(flap: false) }
        return (me, theirs, RaceSession.End(frame: f, score: sc, hash: h))
    }

    func testPredictedDeathIsNotFinalUntilOpponentReports() {
        let (me, theirs, end) = lateScenario()
        XCTAssertTrue(me.isOver(myId: 1), "predicted from the taps seen so far, the opponent looks dead")
        XCTAssertGreaterThan(end.frame, Int(me.me.frame) + 5, "scenario: the real opponent outlives the prediction")
        XCTAssertFalse(me.allOpponentsConfirmed)
        XCTAssertFalse(me.isFinal(myId: 1), "a predicted score must not become the final result")
        XCTAssertNil(me.rows(myId: 1).first { $0.id == 2 }?.verified)
        XCTAssertFalse(theirs.isEmpty)
    }

    func testLateTapsThenLateEndSettleWithTheRealScore() {
        var (me, theirs, end) = lateScenario()
        let taps = theirs.filter { if case .tap = $0 { return true } else { return false } }
        for m in taps { me.receive(from: 2, m) }          // late taps: rewind + replay
        for _ in 0..<(end.frame + 5) { me.tick(flap: false) }
        XCTAssertFalse(me.isFinal(myId: 1), "taps alone never confirm: the end report is still missing")
        me.receive(from: 2, .end(frame: end.frame, score: end.score, hash: end.hash))
        XCTAssertTrue(me.isFinal(myId: 1))
        let row = me.rows(myId: 1).first { $0.id == 2 }
        XCTAssertEqual(row?.verified, true)
        XCTAssertEqual(row?.score, end.score, "the final score is the opponent's real one, not the prediction")
    }

    func testLateEndWaitsForTheClockToReachTheEndFrame() {
        var (me, theirs, end) = lateScenario()
        for m in theirs.dropFirst() { me.receive(from: 2, m) }   // the rest, all late
        // The shared clock must reach the opponent's end frame before its run is checked.
        while me.clock < end.frame - 1 { XCTAssertFalse(me.isFinal(myId: 1)); me.tick(flap: false) }
        XCTAssertFalse(me.isFinal(myId: 1))
        me.tick(flap: false)
        XCTAssertTrue(me.isFinal(myId: 1))
        XCTAssertEqual(me.rows(myId: 1).first { $0.id == 2 }?.verified, true)
    }

    func testTimeoutShowsResultsButNeverMarksThePredictionVerified() {
        var (me, _, _) = lateScenario()
        let died = try! XCTUnwrap(me.diedAtClock)
        while me.clock - died < RaceSession.settleTimeoutFrames - 1 {
            XCTAssertFalse(me.isFinal(myId: 1))
            me.tick(flap: false)
        }
        XCTAssertFalse(me.isFinal(myId: 1), "one frame before the bound")
        me.tick(flap: false)
        XCTAssertTrue(me.settleTimedOut)
        XCTAssertTrue(me.isFinal(myId: 1), "bounded wait elapsed")
        XCTAssertNil(me.rows(myId: 1).first { $0.id == 2 }?.verified, "unconfirmed, never presented as verified")
    }

    func testTimeoutIsNotArmedWhileIAmAlive() {
        var me = RaceSession(seed: 1)
        me.addOpponent(2)
        XCTAssertNil(me.diedAtClock)
        XCTAssertFalse(me.settleTimedOut)
        XCTAssertFalse(me.isFinal(myId: 1))
    }

    func testOpponentWhoLeftWithoutEndingDoesNotHoldResults() {
        var me = RaceSession(seed: 3)
        me.addOpponent(2); me.opponentLeft(2)
        for f in 1...3000 where !me.me.dead { me.tick(flap: f == 1) }
        XCTAssertTrue(me.allOpponentsConfirmed)
        XCTAssertTrue(me.isFinal(myId: 1))
    }

    func testTamperedEndSettlesAsDisagreeNotAsVerified() {
        var (me, theirs, end) = lateScenario()
        for m in theirs.dropFirst().dropLast() { me.receive(from: 2, m) }
        me.receive(from: 2, .end(frame: end.frame, score: end.score, hash: "1"))
        for _ in 0..<(end.frame + 5) { me.tick(flap: false) }
        XCTAssertTrue(me.isFinal(myId: 1))
        XCTAssertEqual(me.rows(myId: 1).first { $0.id == 2 }?.verified, false)
    }
}
