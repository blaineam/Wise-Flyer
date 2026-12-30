//
//  MapBackdrop.swift
//  WiseFlyer
//
//  A map from a pack: a still sky, three layers that scroll at their own speeds,
//  and its weather. It stands in for the classic scrolling background.
//

import SpriteKit
import UIKit

final class MapBackdrop: SKScrollingNode {
    private struct Strip {
        let tiles: [SKSpriteNode]
        let tileWidth: CGFloat
        let speed: CGFloat
    }

    private var strips: [Strip] = []
    private var reach: CGFloat = 0
    private var scrolled: CGFloat = 0
    /// Points per frame the pipes move; the layers follow at a share of it.
    var worldSpeed: CGFloat = 0

    /// - Parameters:
    ///   - size: the field to fill, with the scene's extra height on top.
    ///   - reach: how far the map continues to the left and right of the field.
    static func make(map: String, size: CGSize, reach: CGFloat = 0) -> MapBackdrop {
        let node = MapBackdrop(color: .clear, size: size)
        node.anchorPoint = .zero
        node.reach = reach
        let scale = size.height / FlightLook.mapHeight

        // The sky stands still. Mirrored copies on both sides cover very wide windows.
        let sky = LookTexture.crisp("map_\(map)_sky")
        let skyWidth = sky.size().width * scale
        for side in -1...1 {
            let part = SKSpriteNode(texture: sky, size: CGSize(width: skyWidth, height: size.height))
            part.anchorPoint = CGPoint(x: 0.5, y: 0)
            part.position = CGPoint(x: size.width / 2 + CGFloat(side) * (skyWidth - 1), y: 0)
            if side != 0 { part.xScale = -1 }
            part.zPosition = -50
            node.addChild(part)
        }

        for (index, layer) in MapLayer.allCases.enumerated() {
            let texture = LookTexture.crisp(FlightLook.layer(layer, of: map))
            let tile = CGSize(width: texture.size().width * scale, height: texture.size().height * scale)
            guard tile.width > 1 else { continue }
            let count = Int(ceil((size.width + reach * 2) / tile.width)) + 1
            let tiles = (0..<count).map { _ -> SKSpriteNode in
                // Half a point of overlap hides the seam between scaled tiles.
                let part = SKSpriteNode(texture: texture, size: CGSize(width: tile.width + 0.5, height: tile.height))
                part.anchorPoint = .zero
                part.zPosition = -49 + CGFloat(index)
                node.addChild(part)
                return part
            }
            node.strips.append(Strip(tiles: tiles, tileWidth: tile.width, speed: layer.speed))
        }

        for emitter in MapWeather.emitters(map, size: size) {
            emitter.zPosition = -40
            node.addChild(emitter)
        }
        node.place(scroll: 0)
        return node
    }

    override func update(_ currentTime: TimeInterval) {
        scrolled += worldSpeed
        place(scroll: scrolled)
    }

    /// Lays the layers out for a distance flown.
    func place(scroll: CGFloat) {
        for strip in strips {
            let offset = (scroll * strip.speed).truncatingRemainder(dividingBy: strip.tileWidth)
            for (i, tile) in strip.tiles.enumerated() {
                tile.position = CGPoint(x: CGFloat(i) * strip.tileWidth - offset - reach, y: 0)
            }
        }
    }
}

enum MapInk {
    /// The big score in the background is white at 20 percent. A bright daytime map needs a dark one.
    static func score(_ map: String) -> UIColor {
        map == "cloud" ? UIColor(look: 0x1B2F86) : .white
    }

    /// Shows only if the view is dragged past the scene's edge.
    static func edge(_ map: String) -> UIColor {
        switch map {
        case "aurora": UIColor(look: 0x080A34)
        case "coral": UIColor(look: 0x7FF0F5)
        case "neon": UIColor(look: 0x0D0730)
        case "mesa": UIColor(look: 0x1F1660)
        case "cloud": UIColor(look: 0x2A6FE8)
        case "space": UIColor(look: 0x04021A)
        default: UIColor(red: 0.31, green: 0.63, blue: 0.79, alpha: 1.0)
        }
    }

    /// Fill below the floor on tall or narrow screens in a race.
    static func ground(_ map: String) -> UIColor {
        switch map {
        case "aurora": UIColor(look: 0x28469C)
        case "coral": UIColor(look: 0x8F5CB0)
        case "neon": UIColor(look: 0x0B0426)
        case "mesa": UIColor(look: 0x5E2062)
        case "cloud": UIColor(look: 0x9D9DF0)
        case "space": UIColor(look: 0x1F1A5C)
        default: UIColor(red: 0.87, green: 0.84, blue: 0.58, alpha: 1)
        }
    }
}
