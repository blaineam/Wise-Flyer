import XCTest
import TetherKit
@testable import WiseFlyer

/// In-process stand-in for the Tether relay (same wire protocol as the Durable Object),
/// so `Lobby` / `GameChannel` / `RaceModel` run end-to-end without a network.
final class FakeRelay: Transport, @unchecked Sendable {
    final class Conn: TransportConnection, @unchecked Sendable {
        let incoming: AsyncStream<String>
        let cont: AsyncStream<String>.Continuation
        let id: Int
        weak var room: FakeRelay?
        init(id: Int, room: FakeRelay) {
            self.id = id; self.room = room
            var c: AsyncStream<String>.Continuation!
            incoming = AsyncStream(bufferingPolicy: .unbounded) { c = $0 }
            cont = c
        }
        func send(_ text: String) async throws { room?.receive(text, from: self) }
        func ping() async throws {}
        func close() { room?.drop(self) }
    }

    private let lock = NSLock()
    private(set) var conns: [Conn] = []
    private var names: [Int: String] = [:]

    func open(_ endpoint: URL) async throws -> TransportConnection { openSync() }

    private func openSync() -> TransportConnection {
        lock.lock(); defer { lock.unlock() }
        var id = 0
        while conns.contains(where: { $0.id == id }) { id += 1 }
        let c = Conn(id: id, room: self)
        names[id] = "P\(id)"
        let peers = (conns.map(\.id) + [id]).sorted().map { ["id": $0, "name": names[$0]!] as [String: Any] }
        let host = (conns.map(\.id) + [id]).min()!
        c.cont.yield(Self.enc(["t": "welcome", "id": id, "host": host, "peers": peers]))
        for o in conns { o.cont.yield(Self.enc(["t": "join", "peer": ["id": id, "name": names[id]!]])) }
        conns.append(c)
        return c
    }

    func conn(_ id: Int) -> Conn? { lock.lock(); defer { lock.unlock() }; return conns.first { $0.id == id } }
    func kill(_ c: Conn) { drop(c) }

    func drop(_ c: Conn) {
        lock.lock(); defer { lock.unlock() }
        guard conns.contains(where: { $0 === c }) else { return }
        conns.removeAll { $0 === c }
        c.cont.finish()
        let host = conns.map(\.id).min()
        for o in conns { o.cont.yield(Self.enc(["t": "leave", "id": c.id, "host": host as Any? ?? NSNull()])) }
    }

    func receive(_ text: String, from c: Conn) {
        lock.lock(); defer { lock.unlock() }
        guard let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return }
        switch o["t"] as? String {
        case "name":
            guard let n = o["name"] as? String else { return }
            names[c.id] = n
            for p in conns { p.cont.yield(Self.enc(["t": "rename", "id": c.id, "name": n])) }
        case "msg":
            let out = Self.enc(["t": "msg", "from": c.id, "data": o["data"] as Any])
            for p in conns where p !== c && (o["to"] as? Int).map({ $0 == p.id }) ?? true { p.cont.yield(out) }
        default: break
        }
    }

    static func enc(_ o: [String: Any]) -> String {
        String(data: try! JSONSerialization.data(withJSONObject: o, options: .fragmentsAllowed), encoding: .utf8)!
    }
}

@MainActor
final class RaceModelTests: XCTestCase {
    private let base = URL(string: "https://relay.test")!

    /// Poll the main actor until `cond` holds (or ~4 s pass).
    private func eventually(_ what: String = "", _ cond: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<400 {
            if cond() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("timed out waiting for \(what)", file: file, line: line)
    }

    private func makePair() async -> (relay: FakeRelay, host: RaceModel, guest: RaceModel) {
        let relay = FakeRelay()
        let h = RaceModel(displayName: "Hosty", baseURL: base, lobby: Lobby(baseURL: base, displayName: "Hosty", transport: relay))
        let g = RaceModel(displayName: "Guesty", baseURL: base, lobby: Lobby(baseURL: base, displayName: "Guesty", transport: relay))
        let okH = await h.lobby.join(code: "ABCD")
        let okG = await g.lobby.join(code: "ABCD")
        XCTAssertTrue(okH && okG)
        h.begin(); g.begin()
        await eventually("both peers visible") { h.lobby.peers.count == 2 && g.lobby.peers.count == 2 }
        return (relay, h, g)
    }

    // MARK: statics

    func testRelayURLDefaultsAndReadsInfoPlist() {
        XCTAssertEqual(RaceModel.relayURL(bundle: Bundle(for: RaceModelTests.self)), RaceModel.defaultRelay)
        XCTAssertEqual(RaceModel.relayURL().host, "tether-relay.wemiller.workers.dev")
    }

    /// The invite link must open the Wise Flyer web page, not the relay's root (the Tri-Add page).
    func testInviteLinkPointsAtTheWiseFlyerPage() {
        let m = RaceModel(displayName: "Ada", baseURL: URL(string: "https://relay.test")!)
        XCTAssertEqual(m.lobby.invitePath, "/wiseflyer/")
        XCTAssertEqual(Lobby.inviteURL(base: URL(string: "https://relay.test")!, code: "ABCD", path: m.lobby.invitePath)?.absoluteString,
                       "https://relay.test/wiseflyer/?c=ABCD")
    }

    func testCleanNameTrimsTruncatesAndNeverEmpty() {
        XCTAssertEqual(RaceModel.cleanName("  Ada  "), "Ada")
        XCTAssertEqual(RaceModel.cleanName(String(repeating: "x", count: 40)).count, 16)
        XCTAssertFalse(RaceModel.cleanName("   ").isEmpty)
        XCTAssertEqual(RaceModel.localPlayerName(), "")   // Game Center is not authenticated under test
    }

    func testPaletteIsStableAndYellowFree() {
        let m = RaceModel(displayName: "A", baseURL: base, lobby: Lobby(baseURL: base, displayName: "A", transport: FakeRelay()))
        XCTAssertEqual(m.color(forPeer: 0), 0)
        XCTAssertEqual(m.color(forPeer: RaceModel.palette.count + 2), 2)
        XCTAssertEqual(m.color(forPeer: -5), 0)
        for c in RaceModel.palette { XCTAssertFalse(c.r > 0.85 && c.g > 0.7 && c.b < 0.4, "no yellow/gold") }
        XCTAssertFalse(m.iWon)
    }

    // MARK: start / handle

    func testHostStartBroadcastsSeedAndBothEnterRacing() async {
        let (_, h, g) = await makePair()
        XCTAssertTrue(h.lobby.isHost)
        XCTAssertFalse(g.lobby.isHost)
        g.hostStart()                                   // guests cannot start
        XCTAssertEqual(g.phase, .lobby)
        h.hostStart()
        XCTAssertEqual(h.phase, .racing)
        XCTAssertEqual(h.raceNumber, 1)
        await eventually("guest racing") { g.phase == .racing }
        XCTAssertEqual(h.seed, g.seed)
        XCTAssertNotNil(h.seed)
        XCTAssertEqual(h.standings.count, 2)
        XCTAssertEqual(h.standings.first { $0.isMe }?.name, "Hosty")
        XCTAssertEqual(h.standings.first { !$0.isMe }?.name, "Guesty")
        XCTAssertTrue(h.countdownEnd > Date())
    }

    func testHandleIgnoresStartFromNonHostAndBadSeed() async {
        let (_, h, g) = await makePair()
        // `h` (id 0) is host; a start claiming to be from the guest (id 1) is not honoured.
        h.handle(from: 1, .start(seed: "123"))
        XCTAssertEqual(h.phase, .lobby)
        g.handle(from: 0, .start(seed: "not-a-number"))
        XCTAssertEqual(g.phase, .lobby)
        g.handle(from: 0, .unknown("zzz"))
        XCTAssertEqual(g.phase, .lobby)
        g.handle(from: 0, .tap(frame: 3))               // taps before a race are dropped
        XCTAssertNil(g.session)
        g.handle(from: 0, .start(seed: "42"))
        XCTAssertEqual(g.phase, .racing)
        XCTAssertEqual(g.seed, 42)
    }

    func testTickIsNoOpOutsideRace() async {
        let (_, h, _) = await makePair()
        h.tick(flap: true)
        XCTAssertNil(h.session)
        XCTAssertEqual(h.phase, .lobby)
    }

    // MARK: full race

    /// True once `to` has received every tap and the end message `from` has produced so far.
    /// Messages travel through unstructured `Task`s and async streams, so without this a
    /// peer can finish its re-simulation before the other's taps arrive (wrong score, and a
    /// frozen clock so the end hash is never verified): the original flake.
    private func hasDelivered(from: RaceModel, to: RaceModel) -> Bool {
        guard let src = from.session, let id = from.lobby.myId else { return true }
        guard let opp = to.session?.opponents[id] else { return false }
        return opp.taps == Set(src.myTaps) && (src.myEnd == nil || opp.end == src.myEnd)
    }

    /// Wait for the actual state change (delivery), yielding rather than sleeping; the
    /// timed poll in `eventually` is only the failure bound.
    private func settle(_ h: RaceModel, _ g: RaceModel, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<20_000 {
            if hasDelivered(from: h, to: g) && hasDelivered(from: g, to: h) { return }
            await Task.yield()
        }
        await eventually("messages delivered", { hasDelivered(from: h, to: g) && hasDelivered(from: g, to: h) },
                         file: file, line: line)
    }

    func testRaceRunsToResultsAndScoreboardsAgree() async {
        let (_, h, g) = await makePair()
        h.hostStart()
        await eventually("guest racing") { g.phase == .racing }
        // Host flaps on a cadence; guest never taps and drops to the floor. Every frame is
        // followed by waiting for both peers to have received each other's messages, so
        // delivery order no longer depends on scheduling.
        var f = 0
        while (h.phase == .racing || g.phase == .racing) && f < 3000 {
            f += 1
            h.tick(flap: f % 22 == 1)
            g.tick(flap: f == 1)   // one tap starts the sim, then it falls
            await settle(h, g)
        }
        // Both must finish (the guest dies first; host keeps its clock via idle ticks).
        for _ in 0..<2000 where h.phase == .racing || g.phase == .racing {
            h.idleTick(); g.idleTick(); await settle(h, g)
        }
        await eventually("results") { h.phase == .results && g.phase == .results }
        let hs = h.standings.map { [$0.score, $0.dead ? 1 : 0] }
        XCTAssertEqual(h.standings.count, 2)
        XCTAssertEqual(g.standings.count, 2)
        // Everyone sees the same score for the same player id.
        for row in h.standings {
            let other = g.standings.first { $0.name == row.name }
            XCTAssertEqual(other?.score, row.score, "score of \(row.name) (\(hs))")
        }
        XCTAssertTrue(h.standings.allSatisfy(\.dead))
        // No desync warning for the remote run on either side.
        await eventually("end hashes verified") {
            h.standings.first { !$0.isMe }?.verified != nil && g.standings.first { !$0.isMe }?.verified != nil
        }
        XCTAssertEqual(h.standings.first { !$0.isMe }?.verified, true)
        XCTAssertEqual(g.standings.first { !$0.isMe }?.verified, true)
        XCTAssertEqual(h.iWon, h.standings.first?.isMe == true)
    }

    /// Host (id 0) dies at once while guest (id 1) really flies on. Nothing is delivered
    /// through the relay: the guest's true messages are injected directly, so ordering and
    /// timing are fully controlled (no sleeps, no scheduling dependence).
    private func lateOpponent(_ h: RaceModel) -> (msgs: [RaceMsg], endFrame: Int, endScore: Int)? {
        guard let seed = h.seed else { return nil }
        var b = RaceSession(seed: seed)
        var msgs: [RaceMsg] = []
        for f in 1...3000 {
            b.tick(flap: f % 22 == 1); msgs += b.drainOutbox()
            if b.me.dead { break }
        }
        guard case .end(let f, let sc, _)? = msgs.last else { return nil }
        return (msgs, f, sc)
    }

    func testResultsWaitForTheOpponentsEndThenShowTheRealScore() async throws {
        let (_, h, _) = await makePair()
        h.hostStart()
        let b = try XCTUnwrap(lateOpponent(h))
        h.handle(from: 1, b.msgs[0])                             // only its first tap got through
        h.tick(flap: true)
        for _ in 0..<400 where h.standings.first(where: \.isMe)?.dead != true { h.tick(flap: false) }
        for _ in 0..<5 { h.tick(flap: false) }
        XCTAssertEqual(h.phase, .racing, "the opponent only LOOKS dead (its taps are late): not final")
        for m in b.msgs.dropFirst() { h.handle(from: 1, m) }     // the rest: late taps + late end
        for _ in 0..<(b.endFrame + 5) where h.phase == .racing { h.tick(flap: false) }
        XCTAssertEqual(h.phase, .results)
        let row = try XCTUnwrap(h.standings.first { !$0.isMe })
        XCTAssertEqual(row.verified, true)
        XCTAssertEqual(row.score, b.endScore)
    }

    func testResultsAfterTheBoundedWaitAreMarkedUnconfirmed() async throws {
        let (_, h, _) = await makePair()
        h.hostStart()
        let b = try XCTUnwrap(lateOpponent(h))
        h.handle(from: 1, b.msgs[0])                             // first tap only; the rest never arrives
        h.tick(flap: true)
        for _ in 0..<(RaceSession.settleTimeoutFrames + 400) where h.phase == .racing { h.tick(flap: false) }
        XCTAssertEqual(h.phase, .results, "an opponent that never reports cannot hold the results forever")
        let row = try XCTUnwrap(h.standings.first { !$0.isMe })
        XCTAssertNil(row.verified, "never shown as verified")
    }

    func testPlayAgainStartsNewRaceNumber() async {
        let (_, h, g) = await makePair()
        h.hostStart()
        await eventually("racing") { g.phase == .racing }
        h.hostStart()
        await eventually("second race") { g.raceNumber == 2 }
        XCTAssertEqual(h.raceNumber, 2)
        XCTAssertEqual(h.seed, g.seed)
    }

    // MARK: roster / host migration / reconnect

    func testHostLeavingMigratesHostAndMarksPeerLeft() async {
        let (relay, h, g) = await makePair()
        h.hostStart()
        await eventually("racing") { g.phase == .racing }
        guard let hostConn = relay.conn(0) else { return XCTFail("no host conn") }
        relay.kill(hostConn)
        await eventually("guest becomes host") { g.lobby.isHost && g.lobby.peers.count == 1 }
        g.rosterChanged()
        let row = g.standings.first { !$0.isMe }
        XCTAssertEqual(row?.left, true)
        // With the only opponent gone and nothing finished, my own death ends the race.
        g.tick(flap: true)                              // the sim only starts on the first flap
        for _ in 0..<2000 where g.phase == .racing { g.idleTick() }
        XCTAssertEqual(g.phase, .results)
        // The new host can run it again.
        g.hostStart()
        XCTAssertEqual(g.phase, .racing)
        XCTAssertEqual(g.raceNumber, 2)
    }

    func testRosterChangedWithoutSessionIsNoOp() async {
        let (_, h, _) = await makePair()
        h.rosterChanged()
        XCTAssertTrue(h.standings.isEmpty)
    }

    func testLateJoinerGetsAnOpponentSlot() async {
        let (relay, h, _) = await makePair()
        h.hostStart()
        let third = RaceModel(displayName: "Third", baseURL: base, lobby: Lobby(baseURL: base, displayName: "Third", transport: relay))
        _ = await third.lobby.join(code: "ABCD")
        await eventually("3 peers") { h.lobby.peers.count == 3 }
        h.rosterChanged()
        XCTAssertEqual(h.standings.count, 3)
    }

    func testConnectionChangedResendsRunOnlyWhileRacing() async {
        let (_, h, g) = await makePair()
        h.connectionChanged()                           // lobby phase: nothing to resend
        h.hostStart()
        await eventually("racing") { g.phase == .racing }
        for i in 1...60 { h.tick(flap: i % 20 == 1); if i % 10 == 0 { await Task.yield() } }
        h.connectionChanged()                           // re-announces taps (must not crash or alter state)
        XCTAssertEqual(h.phase, .racing)
        XCTAssertEqual(h.session?.myTaps.count, 3)
    }

    // MARK: leave

    func testLeaveResetsEverything() async {
        let (_, h, g) = await makePair()
        h.hostStart()
        await eventually("racing") { g.phase == .racing }
        await g.leave()
        XCTAssertEqual(g.phase, .lobby)
        XCTAssertNil(g.session)
        XCTAssertTrue(g.standings.isEmpty)
        XCTAssertNil(g.lobby.code)
        await h.leave()
        XCTAssertEqual(h.phase, .lobby)
    }

    func testBeginIsIdempotent() async {
        let (_, h, _) = await makePair()
        h.begin(); h.begin()
        h.hostStart()
        XCTAssertEqual(h.raceNumber, 1)
    }
}
