import Foundation

/// Race netcode (Swift port of `Tether/web/public/wiseflyer/wf-net.js` `Race`).
///
/// Every peer simulates the SAME seeded world locally; only taps cross the wire.
/// Each client re-simulates every opponent from their tap list (predicting "no
/// more taps", rewinding + replaying when a late tap arrives). When a peer dies
/// it sends `{frame, score, hash}`; receivers verify their own re-simulation hit
/// the identical state hash (`verified`).
struct RaceSession {
    struct Opponent {
        var game: WFSimGame
        var taps: Set<Int> = []
        var end: End?
        /// nil until the opponent's end message could be compared with our re-sim.
        var verified: Bool?
        /// The peer left the lobby: their run is frozen where our re-sim had it.
        var left = false
        var prevY: Double
        var prevScroll: Double
    }
    struct End: Equatable { let frame: Int; let score: Int; let hash: String }

    struct Row: Equatable, Identifiable {
        let id: Int          // peer id (-1 = me)
        var score: Int
        var dead: Bool
        var frame: Int
        var verified: Bool?
        var left: Bool
    }

    static let maxTapFrame = 1_000_000
    /// Hostile-peer bounds: a legitimate run is at most a few thousand taps, and a
    /// peer dies once. Without these a lobby member could grow memory and force
    /// an unbounded number of O(frame) re-simulations.
    static let maxTapsPerOpponent = 20_000

    let seed: UInt64
    private(set) var clock = 0
    private(set) var me: WFSimGame
    private(set) var myTaps: [Int] = []
    private(set) var myEnd: End?
    private(set) var opponents: [Int: Opponent] = [:]
    /// Shared-clock frame at which my bird died (nil while alive). The results wait is
    /// measured from here, in frames, so it is deterministic (no wall clock).
    private(set) var diedAtClock: Int?
    /// How long (60 Hz frames, ~10 s) to wait for opponents' end messages after I die
    /// before showing the results with those scores marked unconfirmed.
    static let settleTimeoutFrames = 600
    /// Render interpolation anchors for the local bird.
    private(set) var prevY: Double
    private(set) var prevScroll: Double
    /// Outgoing network messages produced by `tick` (tap / end), drained by the owner.
    private(set) var outbox: [RaceMsg] = []

    init(seed: UInt64) {
        self.seed = seed
        me = WFSimGame(seed: seed)
        prevY = me.y; prevScroll = me.scroll
    }

    mutating func drainOutbox() -> [RaceMsg] { defer { outbox.removeAll() }; return outbox }

    private func makeOpp() -> Opponent {
        let g = WFSimGame(seed: seed)
        return Opponent(game: g, prevY: g.y, prevScroll: g.scroll)
    }

    mutating func addOpponent(_ id: Int) { if opponents[id] == nil { opponents[id] = makeOpp() } }
    mutating func opponentLeft(_ id: Int) { opponents[id]?.left = true }

    /// Advance the shared clock one 60 Hz frame; `flap` is the local input.
    mutating func tick(flap: Bool) {
        clock += 1
        prevY = me.y; prevScroll = me.scroll
        if !me.dead {
            let f = Int(me.frame) + 1
            let ev = me.step(flap: flap)
            if me.dead && diedAtClock == nil { diedAtClock = clock }
            if flap { myTaps.append(f); outbox.append(.tap(frame: f)) }
            if ev & 4 != 0 {
                let e = End(frame: Int(me.frame), score: Int(me.score), hash: String(me.stateHash()))
                myEnd = e
                outbox.append(.end(frame: e.frame, score: e.score, hash: e.hash))
            }
        }
        for id in opponents.keys { advance(id) }
    }

    private mutating func advance(_ id: Int) {
        guard var o = opponents[id] else { return }
        o.prevY = o.game.y; o.prevScroll = o.game.scroll
        if !o.left || o.end != nil {
            let limit = o.end.map(\.frame) ?? clock
            let target = min(clock, limit)
            while !o.game.dead && Int(o.game.frame) < target {
                o.game.step(flap: o.taps.contains(Int(o.game.frame) + 1))
            }
        }
        if let e = o.end, Int(o.game.frame) >= e.frame, o.verified == nil {
            o.verified = o.game.dead && Int(o.game.frame) == e.frame && Int(o.game.score) == e.score
                && String(o.game.stateHash()) == e.hash
        }
        opponents[id] = o
    }

    private mutating func rebuild(_ id: Int) {
        guard var o = opponents[id] else { return }
        let target = Int(o.game.frame)
        o.game = WFSimGame(seed: seed)
        o.verified = nil
        while !o.game.dead && Int(o.game.frame) < target {
            o.game.step(flap: o.taps.contains(Int(o.game.frame) + 1))
        }
        o.prevY = o.game.y; o.prevScroll = o.game.scroll
        opponents[id] = o
    }

    /// Feed a relay message (`from` = peer id).
    mutating func receive(from: Int, _ m: RaceMsg) {
        switch m {
        case .tap(let f):
            guard f > 0, f < Self.maxTapFrame else { return }
            addOpponent(from)
            guard opponents[from]?.taps.contains(f) == false,
                  (opponents[from]?.taps.count ?? 0) < Self.maxTapsPerOpponent else { return }
            opponents[from]?.taps.insert(f)
            if let o = opponents[from], f <= Int(o.game.frame) { rebuild(from) }   // late tap: rewind + replay
            advance(from)
        case .end(let f, let score, let hash):
            guard f > 0, f < Self.maxTapFrame else { return }
            addOpponent(from)
            guard opponents[from]?.end == nil else { return }   // first end wins; repeats would force re-sims
            opponents[from]?.end = End(frame: f, score: score, hash: hash)
            if let o = opponents[from], Int(o.game.frame) > f { rebuild(from) }
            opponents[from]?.verified = nil
            advance(from)
        case .start, .unknown: break
        }
    }

    /// Re-announce our run after a reconnect (everything the others may have missed).
    func resendMessages() -> [RaceMsg] {
        var out = myTaps.map { RaceMsg.tap(frame: $0) }
        if let e = myEnd { out.append(.end(frame: e.frame, score: e.score, hash: e.hash)) }
        return out
    }

    /// Standings: higher score wins; equal score → later death wins. `over` once everyone
    /// present has died (or left).
    func rows(myId: Int) -> [Row] {
        var rows = [Row(id: myId, score: Int(me.score), dead: me.dead, frame: Int(me.frame), verified: nil, left: false)]
        for (id, o) in opponents {
            rows.append(Row(id: id, score: Int(o.game.score), dead: o.game.dead || (o.left && o.end == nil),
                            frame: Int(o.game.frame), verified: o.verified, left: o.left))
        }
        rows.sort { ($0.score, $0.frame, -$0.id) > ($1.score, $1.frame, -$1.id) }
        return rows
    }

    func isOver(myId: Int) -> Bool { rows(myId: myId).allSatisfy(\.dead) }

    /// Every opponent still in the race has reported its end AND our re-simulation of it
    /// has been checked against that report (an opponent who left without ending needs
    /// nothing). Until then a score shown for it is only our PREDICTION from the taps seen
    /// so far (a late tap or end message can still change it).
    var allOpponentsConfirmed: Bool {
        opponents.values.allSatisfy { o in
            (o.left && o.end == nil) || (o.end != nil && o.verified != nil)
        }
    }

    /// I died and have waited the bounded time for opponents' reports.
    var settleTimedOut: Bool {
        guard let d = diedAtClock else { return false }
        return clock - d >= Self.settleTimeoutFrames
    }

    /// Results may be shown: everyone is dead AND either every score is confirmed or the
    /// bounded wait has elapsed (those scores then stay `verified == nil` = unconfirmed).
    func isFinal(myId: Int) -> Bool {
        isOver(myId: myId) && (allOpponentsConfirmed || settleTimedOut)
    }
}
