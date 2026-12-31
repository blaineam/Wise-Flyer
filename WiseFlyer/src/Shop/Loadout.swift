//
//  Loadout.swift
//  WiseFlyer
//
//  What the player picked, and what that turns into for the next round.
//

import Foundation
import Observation

struct Loadout: Codable, Equatable, Sendable {
    /// Pipes: the ones that belong to the map being played.
    static let matchMap = "match"
    static let noTrail = "none"

    var map = FlightLook.original
    /// A different map every round, from the ones the player has.
    var shuffleMaps = false
    var bird = FlightLook.original
    var pipes = matchMap
    var trail = noTrail
    var fireworks = FlightLook.original

    init() {}

    /// Fields added later fall back to their defaults instead of losing the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        map = try c.decodeIfPresent(String.self, forKey: .map) ?? map
        shuffleMaps = try c.decodeIfPresent(Bool.self, forKey: .shuffleMaps) ?? shuffleMaps
        bird = try c.decodeIfPresent(String.self, forKey: .bird) ?? bird
        pipes = try c.decodeIfPresent(String.self, forKey: .pipes) ?? pipes
        trail = try c.decodeIfPresent(String.self, forKey: .trail) ?? trail
        fireworks = try c.decodeIfPresent(String.self, forKey: .fireworks) ?? fireworks
    }

    subscript(_ kind: LookKind) -> String {
        get {
            switch kind {
            case .map: map
            case .bird: bird
            case .pipes: pipes
            case .trail: trail
            case .fireworks: fireworks
            }
        }
        set {
            switch kind {
            case .map: map = newValue
            case .bird: bird = newValue
            case .pipes: pipes = newValue
            case .trail: trail = newValue
            case .fireworks: fireworks = newValue
            }
        }
    }

    /// The look itself, with no question of who owns what (the shop's preview uses this).
    func look(map: String? = nil) -> FlightLook {
        let map = map ?? self.map
        return FlightLook(bird: bird, pipes: pipes == Self.matchMap ? map : pipes, map: map,
                          trail: trail == Self.noTrail ? nil : trail, fireworks: fireworks)
    }

    /// The same choices with everything the player no longer has set back to the classic look.
    func allowed(_ access: FlyerAccess) -> Loadout {
        var l = self
        for kind in LookKind.allCases where kind != .pipes {
            if !access.canUse(LookItem(kind: kind, look: l[kind], name: Self.name(kind, l[kind]))) { l[kind] = LookCatalog.original(kind).look }
        }
        if !access.canUsePipes(l.pipes) { l.pipes = Self.matchMap }
        return l
    }

    private static func name(_ kind: LookKind, _ look: String) -> String {
        LookCatalog.packs(kind).flatMap(\.items).first { $0.look == look }?.name
            ?? (LookCatalog.original(kind).look == look ? LookCatalog.original(kind).name : "")
    }

    /// Maps the player can fly, the classic one first.
    static func playableMaps(_ access: FlyerAccess) -> [String] {
        [FlightLook.original] + LookCatalog.maps.filter(access.owns).map { $0.items[0].look }
    }

    /// - Parameters:
    ///   - lastMap: the map of the round before, which a shuffle does not repeat.
    ///   - pick: a random index below the given count.
    func nextLook(_ access: FlyerAccess, lastMap: String?, pick: (Int) -> Int) -> FlightLook {
        let mine = allowed(access)
        guard mine.shuffleMaps else { return mine.look() }
        let maps = Self.playableMaps(access)
        let fresh = maps.count > 1 ? maps.filter { $0 != lastMap } : maps
        return mine.look(map: fresh[pick(fresh.count)])
    }
}

/// The one place the game asks what the next round looks like and how far it may go.
/// Used on the main thread only.
@Observable
final class Hangar: @unchecked Sendable {
    static let shared = Hangar(defaults: AppDefaults.store)

    private(set) var access: FlyerAccess
    private(set) var loadout: Loadout

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastMap: String?
    @ObservationIgnored var pick: (Int) -> Int = { Int.random(in: 0..<$0) }

    private enum Key {
        static let loadout = "flyer.loadout"
        static let earlierBuyer = "flyer.earlierBuyer"
        static let hadGameBefore = "flyer.hadGameBefore"
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        loadout = defaults.data(forKey: Key.loadout).flatMap { try? JSONDecoder().decode(Loadout.self, from: $0) } ?? Loadout()
        access = FlyerAccess()
        settleEarlierBuyer(.unknown)
    }

    // MARK: Choices

    func choose(_ item: LookItem) {
        loadout[item.kind] = item.look
        if item.kind == .map { loadout.shuffleMaps = false }
        save()
    }

    func shuffleMaps(_ on: Bool) {
        loadout.shuffleMaps = on
        save()
    }

    func isChosen(_ item: LookItem) -> Bool {
        let mine = loadout.allowed(access)
        if item.kind == .map && mine.shuffleMaps { return false }
        return mine[item.kind] == item.look
    }

    private func save() { defaults.set(try? JSONEncoder().encode(loadout), forKey: Key.loadout) }

    // MARK: The next round

    func nextLook() -> FlightLook {
        let look = loadout.nextLook(access, lastMap: lastMap, pick: pick)
        lastMap = look.map
        return look
    }

    // MARK: Ownership

    func update(owned: Set<String>? = nil, member: Bool? = nil) {
        if let owned { access.owned = owned }
        if let member { access.member = member }
    }

    func settleEarlierBuyer(_ answer: EarlierBuyer.StoreAnswer) {
        let remembered = defaults.object(forKey: Key.earlierBuyer) as? Bool
        let result = EarlierBuyer.decide(answer, remembered: remembered, hadGameBefore: defaults.bool(forKey: Key.hadGameBefore))
        access.earlierBuyer = result.paid
        access.settled = result.settled
        if answer != .unknown { defaults.set(result.paid, forKey: Key.earlierBuyer) }
    }

    /// For UI tests: this player never had the game before it was free.
    static func markNewPlayer(defaults: UserDefaults) { defaults.set(false, forKey: Key.hadGameBefore) }

    /// First thing at the first launch of a version that knows about packs: was
    /// the game already played here? Runs before anything counts this launch.
    static func noteFirstLaunch(defaults: UserDefaults) {
        guard defaults.object(forKey: Key.hadGameBefore) == nil else { return }
        let played = defaults.object(forKey: "bestScore") != nil || defaults.integer(forKey: "AppStoreRating_LaunchCount") > 0
        defaults.set(played, forKey: Key.hadGameBefore)
    }
}
