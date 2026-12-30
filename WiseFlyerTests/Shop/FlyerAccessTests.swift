//
//  FlyerAccessTests.swift
//  WiseFlyerTests
//
//  The free limit, who owns what, earlier buyers, and what the next round looks like.
//

import XCTest
@testable import WiseFlyer

final class FlyerAccessTests: XCTestCase {
    private func access(_ owned: [String] = [], paid: Bool = false, member: Bool = false, settled: Bool = true) -> FlyerAccess {
        FlyerAccess(owned: Set(owned), earlierBuyer: paid, member: member, settled: settled)
    }

    // MARK: The free limit

    func testFreePlayersFlyToLevel25() {
        XCTAssertEqual(access().levelLimit, 25)
    }

    func testEachWayToGetEndlessLevels() {
        XCTAssertNil(access([FlyerProduct.endless]).levelLimit)
        XCTAssertNil(access([FlyerProduct.everything]).levelLimit)
        XCTAssertNil(access(paid: true).levelLimit)
        XCTAssertNil(access(member: true).levelLimit)
    }

    func testPacksDoNotLiftTheLimit() {
        XCTAssertEqual(access(LookCatalog.packs.map(\.productID)).levelLimit, 25)
    }

    func testNobodyIsStoppedBeforeTheAppStoreHasAnswered() {
        XCTAssertNil(access(settled: false).levelLimit)
    }

    // MARK: Packs

    func testAPackUnlocksOnlyItself() {
        let a = access([FlyerProduct.pack("coral")])
        for pack in LookCatalog.packs { XCTAssertEqual(a.owns(pack), pack.id == "coral", pack.id) }
        XCTAssertFalse(a.hasEndless)
    }

    func testEverythingMembersAndEarlierBuyersOwnEveryPack() {
        // Also one that does not exist yet: they own it the day it is added.
        let later = LookPack("later", .map, title: "Later", pitch: "", [("later", "Later")])
        for a in [access([FlyerProduct.everything]), access(paid: true), access(member: true)] {
            for pack in LookCatalog.packs + [later] { XCTAssertTrue(a.owns(pack), pack.id) }
            XCTAssertFalse(a.hasMoreToBuy)
        }
        XCTAssertTrue(access().hasMoreToBuy)
    }

    func testTheClassicLookIsAlwaysFree() {
        for kind in LookKind.allCases { XCTAssertTrue(access().canUse(LookCatalog.original(kind)), kind.rawValue) }
    }

    func testAMapBringsItsPipes() {
        let a = access([FlyerProduct.pack("neon")])
        XCTAssertTrue(a.canUsePipes("neon"))
        XCTAssertFalse(a.canUsePipes("coral"))
        XCTAssertFalse(a.canUsePipes("candy"))
        XCTAssertTrue(access([FlyerProduct.pack("pipes")]).canUsePipes("candy"))
        XCTAssertFalse(access([FlyerProduct.pack("pipes")]).canUsePipes("neon"), "map pipes come with the map")
    }

    // MARK: The catalog

    func testProductIDs() {
        XCTAssertEqual(FlyerProduct.all.count, 14)
        XCTAssertEqual(Set(FlyerProduct.all).count, 14)
        XCTAssertEqual(FlyerProduct.all.first, "com.cenode.TechyOwlFlyer.everything")
        for id in FlyerProduct.all {
            XCTAssertTrue(id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" }, id)
        }
    }

    func testLooksAreUniqueAndKnownToTheArtwork() {
        let items = LookCatalog.packs.flatMap(\.items)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        XCTAssertEqual(LookCatalog.packs.filter { Set($0.items.map(\.kind)).count != 1 }.count, 0)
    }

    // MARK: Earlier buyers

    func testAClearAnswerWins() {
        for remembered in [nil, true, false] as [Bool?] {
            for before in [true, false] {
                XCTAssertTrue(EarlierBuyer.decide(.yes, remembered: remembered, hadGameBefore: before) == (true, true))
                XCTAssertTrue(EarlierBuyer.decide(.no, remembered: remembered, hadGameBefore: before) == (false, true))
            }
        }
    }

    func testOfflineKeepsTheLastAnswer() {
        XCTAssertTrue(EarlierBuyer.decide(.unknown, remembered: true, hadGameBefore: false) == (true, true))
        XCTAssertTrue(EarlierBuyer.decide(.unknown, remembered: false, hadGameBefore: true) == (false, true))
    }

    func testOfflineAfterTheUpdateNeverLocksOutSomeoneWhoWasHere() {
        XCTAssertTrue(EarlierBuyer.decide(.unknown, remembered: nil, hadGameBefore: true) == (true, false))
        XCTAssertTrue(EarlierBuyer.decide(.unknown, remembered: nil, hadGameBefore: false) == (false, false))
    }
}

final class LoadoutTests: XCTestCase {
    private func item(_ kind: LookKind, _ look: String) -> LookItem {
        LookCatalog.packs(kind).flatMap(\.items).first { $0.look == look } ?? LookCatalog.original(kind)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "flyer.tests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    private func everything() -> FlyerAccess { FlyerAccess(owned: [FlyerProduct.everything], settled: true) }

    func testDefaultIsTheClassicLook() {
        XCTAssertEqual(Loadout().look(), .classic)
    }

    func testPipesFollowTheMapUnlessChosen() {
        var l = Loadout()
        l.map = "coral"
        XCTAssertEqual(l.look().pipes, "coral")
        l.pipes = "candy"
        XCTAssertEqual(l.look().pipes, "candy")
    }

    func testLocksReturnToClassicOneByOne() {
        var l = Loadout()
        l.map = "coral"; l.bird = "phoenix"; l.pipes = "candy"; l.trail = "comet"; l.fireworks = "hearts"
        let a = FlyerAccess(owned: [FlyerProduct.pack("mythic"), FlyerProduct.pack("trails")], settled: true)
        XCTAssertEqual(l.allowed(a).look(), FlightLook(bird: "phoenix", trail: "comet"))
        XCTAssertEqual(l.allowed(everything()), l)
        XCTAssertEqual(l.allowed(FlyerAccess(settled: true)).look(), .classic)
    }

    func testShuffleUsesOnlyOwnedMapsAndNeverRepeats() {
        var l = Loadout()
        l.shuffleMaps = true
        let a = FlyerAccess(owned: [FlyerProduct.pack("coral"), FlyerProduct.pack("space")], settled: true)
        XCTAssertEqual(Loadout.playableMaps(a), ["classic", "coral", "space"])
        var last: String?, seen: Set<String> = [], seed = 7
        for _ in 0..<200 {
            let look = l.nextLook(a, lastMap: last) { n in seed = (seed &* 1_103_515_245 &+ 12_345) & 0x7fff_ffff; return (seed >> 8) % n }
            XCTAssertNotEqual(look.map, last)
            XCTAssertEqual(look.pipes, look.map, "matching pipes follow a shuffled map")
            last = look.map; seen.insert(look.map)
        }
        XCTAssertEqual(seen, ["classic", "coral", "space"])
    }

    func testShuffleWithNoPacksStaysOnTheFreeMap() {
        var l = Loadout()
        l.shuffleMaps = true
        XCTAssertEqual(l.nextLook(FlyerAccess(settled: true), lastMap: "classic") { _ in 0 }.map, "classic")
    }

    func testOldSavedChoicesStillLoad() throws {
        let l = try JSONDecoder().decode(Loadout.self, from: Data(#"{"bird":"puffin","future":1}"#.utf8))
        XCTAssertEqual(l.bird, "puffin")
        XCTAssertEqual(l.map, "classic")
        XCTAssertEqual(l.pipes, Loadout.matchMap)
    }

    // MARK: Hangar

    func testChoicesAreKept() {
        let d = freshDefaults()
        let hangar = Hangar(defaults: d)
        hangar.update(owned: [FlyerProduct.everything])
        hangar.choose(item(.bird, "robo"))
        hangar.shuffleMaps(true)
        let again = Hangar(defaults: d)
        XCTAssertEqual(again.loadout.bird, "robo")
        XCTAssertTrue(again.loadout.shuffleMaps)
        XCTAssertEqual(again.nextLook().bird, "classic", "a choice needs its pack each time")
    }

    func testChoosingAMapEndsTheShuffle() {
        let hangar = Hangar(defaults: freshDefaults())
        hangar.update(owned: [FlyerProduct.everything])
        hangar.shuffleMaps(true)
        XCTAssertFalse(hangar.isChosen(LookCatalog.original(.map)))
        hangar.choose(item(.map, "mesa"))
        XCTAssertFalse(hangar.loadout.shuffleMaps)
        XCTAssertTrue(hangar.isChosen(item(.map, "mesa")))
        XCTAssertEqual(hangar.nextLook().map, "mesa")
    }

    func testANewPlayerIsLimitedOnlyOnceTheStoreHasAnswered() {
        let d = freshDefaults()
        Hangar.noteFirstLaunch(defaults: d)
        let hangar = Hangar(defaults: d)
        XCTAssertNil(hangar.access.levelLimit)
        hangar.settleEarlierBuyer(.no)
        XCTAssertEqual(hangar.access.levelLimit, 25)
        XCTAssertEqual(Hangar(defaults: d).access.levelLimit, 25, "the answer is remembered offline")
    }

    func testSomeoneWhoPaidKeepsEverythingOffline() {
        let d = freshDefaults()
        d.set(31, forKey: "bestScore")
        Hangar.noteFirstLaunch(defaults: d)
        let hangar = Hangar(defaults: d)
        XCTAssertTrue(hangar.access.hasEverything, "played here before, the App Store not reached yet")
        hangar.settleEarlierBuyer(.yes)
        XCTAssertTrue(Hangar(defaults: d).access.hasEverything)
    }

    func testTheFirstLaunchIsNotedOnce() {
        let d = freshDefaults()
        Hangar.noteFirstLaunch(defaults: d)
        d.set(12, forKey: "bestScore")
        Hangar.noteFirstLaunch(defaults: d)
        XCTAssertFalse(Hangar(defaults: d).access.earlierBuyer, "a best score made in the free version proves nothing")
    }
}
