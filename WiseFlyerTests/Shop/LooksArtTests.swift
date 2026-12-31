//
//  LooksArtTests.swift
//  WiseFlyerTests
//
//  Every look that is sold has its artwork, drawn to the size the game counts on.
//

import SpriteKit
import UIKit
import XCTest
@testable import WiseFlyer

final class LooksArtTests: XCTestCase {
    private func size(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> CGSize {
        try XCTUnwrap(UIImage(named: name), "\(name) is missing", file: file, line: line).size
    }

    private func looks(_ kind: LookKind) -> [String] { LookCatalog.packs(kind).flatMap(\.items).map(\.look) }

    func testBirdsHaveThreePosesOfTheOwlsSize() throws {
        for bird in looks(.bird) {
            let frames = FlightLook.birdFrames(bird)
            XCTAssertEqual(frames.count, 3)
            for frame in frames { XCTAssertEqual(try size(frame), FlightLook.birdSize, frame) }
        }
    }

    func testPipesKeepTheRectangle() throws {
        for pipes in looks(.pipes).filter({ $0 != Loadout.matchMap }) + looks(.map) {
            XCTAssertEqual(try size(FlightLook.pipeTop(pipes)), FlightLook.pipeSize, pipes)
            XCTAssertEqual(try size(FlightLook.pipeBottom(pipes)), FlightLook.pipeSize, pipes)
        }
    }

    func testMapsHaveEveryLayerAndTheSameFloorHeight() throws {
        for map in looks(.map) {
            XCTAssertEqual(try size(FlightLook.floor(map)).height, FlightLook.floorHeight, map)
            _ = try size("map_\(map)_sky")
            for layer in MapLayer.allCases { _ = try size(FlightLook.layer(layer, of: map)) }
            _ = try size("card_\(map)")
        }
    }

    func testTheShopsPicturesAreThere() throws {
        for name in ["art_everything", "art_everything_wide", "art_endless", "art_endless_wide", "art_moonrise", "art_startrail", "suiteicon_\(SuiteGate.bundleID)"] { _ = try size(name) }
        for texture in TrailArt.texture.values { _ = try size(texture) }
    }

    func testEveryTrailAndFireworkIsKnown() {
        XCTAssertEqual(Set(looks(.trail)), Set(TrailEffect.ids))
        XCTAssertEqual(Set(TrailArt.texture.keys), Set(TrailEffect.ids))
        for id in looks(.trail) { XCTAssertFalse(TrailEffect.emitters(id, speed: 3, scale: 1).isEmpty, id) }
        for id in looks(.fireworks) { XCTAssertNotNil(FireworkStyle.named(id).texture, id) }
        XCTAssertNil(FireworkStyle.named(FlightLook.original).texture)
    }

    func testMapsHaveWeather() {
        for map in looks(.map) { XCTAssertFalse(MapWeather.emitters(map, size: CGSize(width: 390, height: 844)).isEmpty, map) }
    }

    /// Bird, pipes and floor measure the same in every look, so no pack makes the game easier.
    func testNoLookChangesTheRules() {
        func scene(_ look: FlightLook) -> Scene {
            let scene = Scene(size: CGSize(width: 390, height: 844))
            scene.look = look
            scene.seededRandom = SeededRandom(seed: 7)
            scene.startGame()
            scene.bird?.startPlaying()
            return scene
        }
        let classic = scene(.classic)
        for map in looks(.map) {
            let other = scene(FlightLook(bird: "dragon", pipes: map, map: map, trail: "comet", fireworks: "hearts"))
            XCTAssertEqual(other.floor?.frame.height, classic.floor?.frame.height, map)
            XCTAssertEqual(other.OBSTACLE_INTERVAL_SPACE, classic.OBSTACLE_INTERVAL_SPACE, accuracy: 0.001, map)
            XCTAssertEqual(other.nbObstacles, classic.nbObstacles, map)
            for (a, b) in zip(other.topPipes + other.bottomPipes, classic.topPipes + classic.bottomPipes) {
                XCTAssertEqual(a.position.x, b.position.x, accuracy: 0.001, map)
                XCTAssertEqual(a.position.y, b.position.y, accuracy: 0.001, map)
                XCTAssertEqual(a.size, b.size, map)
            }
            XCTAssertEqual(other.bird?.size, classic.bird?.size, map)
            XCTAssertEqual(other.bird?.physicsBody?.area ?? 0, classic.bird?.physicsBody?.area ?? 1, accuracy: 0.0001, map)
        }
    }

    /// Every name and sentence of the shop is in the string catalog, in every language.
    func testShopWordsAreTranslated() throws {
        var keys = LookCatalog.packs.flatMap { [$0.title, $0.pitch] + $0.items.map(\.name) }
        keys += LookKind.allCases.map { LookCatalog.original($0).name }
        for language in ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in Set(keys) {
                XCTAssertNotEqual(bundle.localizedString(forKey: key, value: "missing", table: nil), "missing", "\(language): \(key)")
            }
        }
    }
}
