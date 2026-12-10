import Foundation
import Combine
import Network
import GameKit
import TetherKit

/// Drives "Race friends by link": owns the TetherKit `Lobby`, the shared-integrator
/// `RaceSession`, and the phase machine (lobby → countdown → racing → results).
/// Classic mode and the Game Center / iMessage Attack flows are untouched.
@MainActor
final class RaceModel: ObservableObject {
    enum Phase: Equatable { case lobby, racing, results }

    /// One scoreboard line, with a display name resolved from the roster.
    struct Standing: Equatable, Identifiable {
        let id: Int
        let name: String
        let score: Int
        let dead: Bool
        let isMe: Bool
        let verified: Bool?
        let left: Bool
    }

    let lobby: Lobby
    @Published private(set) var phase: Phase = .lobby
    @Published private(set) var standings: [Standing] = []
    @Published private(set) var isOnline = true
    @Published private(set) var seed: UInt64?
    /// Bumped on each new race so the view can rebuild the scene.
    @Published private(set) var raceNumber = 0

    private(set) var session: RaceSession?
    private var channel: GameChannel<RaceMsg>?
    private var listener: Task<Void, Never>?
    private let monitor = NWPathMonitor()
    private var lastSignature = ""
    /// Local-start: wall clock when the countdown ends (the scene drives ticks after it).
    private(set) var countdownEnd: Date = .distantFuture

    static let countdownSeconds: TimeInterval = 3
    nonisolated static let defaultRelay = URL(string: "https://tether-relay.wemiller.workers.dev")!

    nonisolated static func relayURL(bundle: Bundle = .main) -> URL {
        (bundle.object(forInfoDictionaryKey: "TetherRelayURL") as? String).flatMap(URL.init(string:)) ?? defaultRelay
    }

    /// Web guests truncate names to 16 characters; match that, and never go empty.
    nonisolated static func cleanName(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? String(localized: "Player") : String(t.prefix(16))
    }

    nonisolated static func localPlayerName() -> String {
        GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.displayName : ""
    }

    init(displayName: String = RaceModel.localPlayerName(), baseURL: URL = RaceModel.relayURL(), lobby: Lobby? = nil) {
        self.lobby = lobby ?? Lobby(baseURL: baseURL, displayName: Self.cleanName(displayName), invitePath: "/wiseflyer/")   // the web guest page; "/" is the Tri-Add page
        monitor.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            Task { @MainActor in self?.isOnline = ok }
        }
        monitor.start(queue: DispatchQueue(label: "race.path"))
    }

    deinit { monitor.cancel(); listener?.cancel() }

    // MARK: lifecycle

    func begin() {
        guard listener == nil else { return }
        let ch = lobby.channel(RaceMsg.self)
        channel = ch
        listener = Task { @MainActor [weak self] in
            for await m in ch.incoming { self?.handle(from: m.from, m.message) }
        }
    }

    func leave() async {
        listener?.cancel(); listener = nil
        session = nil; standings = []
        await lobby.leave()
        phase = .lobby
    }

    // MARK: start

    /// Host taps Start / Play again: pick a seed, tell everyone, begin locally.
    func hostStart() {
        guard lobby.isHost, lobby.isConnected else { return }
        let s = UInt64.random(in: 1...UInt64.max)
        broadcast(.start(seed: String(s)))
        startRace(seed: s)
    }

    func startRace(seed s: UInt64) {
        var r = RaceSession(seed: s)
        for p in lobby.peers where p.id != lobby.myId { r.addOpponent(p.id) }
        session = r
        seed = s
        countdownEnd = Date().addingTimeInterval(Self.countdownSeconds)
        lastSignature = ""
        raceNumber += 1
        phase = .racing
        refreshStandings(force: true)
    }

    // MARK: per-frame (called by the scene)

    /// Advance one 60 Hz frame and ship any resulting messages.
    func tick(flap: Bool) {
        guard phase == .racing, var r = session else { return }
        r.tick(flap: flap)
        let out = r.drainOutbox()
        session = r
        for m in out { broadcast(m) }
        refreshStandings()
        evaluateFinish()
    }

    private func evaluateFinish() {
        guard phase == .racing, let r = session, r.me.dead else { return }
        if r.isFinal(myId: lobby.myId ?? -1) { phase = .results }
    }

    /// While dead and waiting for others, keep the clock running (their re-sims advance on it).
    func idleTick() { tick(flap: false) }

    // MARK: lobby signals

    func rosterChanged() {
        guard var r = session else { return }
        let ids = Set(lobby.peers.map(\.id))
        for id in r.opponents.keys where !ids.contains(id) { r.opponentLeft(id) }
        for id in ids where id != lobby.myId { r.addOpponent(id) }
        session = r
        refreshStandings(force: true)
        evaluateFinish()
    }

    func connectionChanged() {
        guard lobby.isConnected, phase == .racing, let r = session else { return }
        // After a reconnect re-announce our run so others' re-sims catch up.
        for m in r.resendMessages() { broadcast(m) }
    }

    // MARK: incoming

    func handle(from id: Int, _ m: RaceMsg) {
        switch m {
        case .start(let s):
            // Only the current host may start a race.
            guard id == lobby.hostId, let seed = RaceMsg.parseSeed(s) else { return }
            startRace(seed: seed)
        case .tap, .end:
            guard phase != .lobby, id != lobby.myId, var r = session else { return }
            r.receive(from: id, m)
            session = r
            refreshStandings()
            evaluateFinish()
        case .unknown: break
        }
    }

    private func broadcast(_ m: RaceMsg) {
        guard let channel else { return }
        Task { try? await channel.send(m) }
    }

    // MARK: derived

    private func refreshStandings(force: Bool = false) {
        guard let r = session else { return }
        let myId = lobby.myId ?? -1
        let rows = r.rows(myId: myId)
        let sig = rows.map { "\($0.id):\($0.score):\($0.dead):\($0.left):\(String(describing: $0.verified))" }.joined(separator: "|")
        guard force || sig != lastSignature else { return }
        lastSignature = sig
        standings = rows.map { row in
            let name = row.id == myId ? (lobby.me?.name ?? lobby.displayName)
                : (lobby.peers.first { $0.id == row.id }?.name ?? String(localized: "Player"))
            return Standing(id: row.id, name: name, score: row.score, dead: row.dead,
                            isMe: row.id == myId, verified: row.verified, left: row.left)
        }
    }

    func color(forPeer id: Int) -> Int { max(0, id) % Self.palette.count }

    /// No yellow/gold: coral, blue, purple, teal, pink, slate, orange, green.
    static let palette: [(r: Double, g: Double, b: Double)] = [
        (1.00, 0.42, 0.35), (0.23, 0.51, 0.96), (0.66, 0.33, 0.97), (0.08, 0.72, 0.65),
        (0.93, 0.28, 0.60), (0.39, 0.45, 0.55), (0.98, 0.45, 0.09), (0.13, 0.77, 0.37)]

    var iWon: Bool { standings.first?.isMe == true }
}
