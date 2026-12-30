//
//  LookEffects.swift
//  WiseFlyer
//
//  Trails behind the bird, the weather of a map, and firework styles. All of it
//  is particles: nothing here has a physics body.
//

import SpriteKit
import UIKit

extension UIColor {
    /// 0xRRGGBB
    convenience init(look hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

enum LookTexture {
    /// The game's own art is drawn pixel by pixel, so it is enlarged without smoothing.
    static func crisp(_ name: String) -> SKTexture {
        let texture = SKTexture(imageNamed: name)
        texture.filteringMode = .nearest
        return texture
    }
}

// MARK: - Trails

/// The trail of one bird. It follows the bird's place but not its tilt, and its
/// particles stay in the world the bird flies through.
final class TrailNode: SKNode {
    static func make(_ id: String?, in world: SKNode, speed: CGFloat, scale: CGFloat) -> TrailNode? {
        guard let id else { return nil }
        let emitters = TrailEffect.emitters(id, speed: speed, scale: scale)
        guard !emitters.isEmpty else { return nil }
        let node = TrailNode()
        for emitter in emitters {
            emitter.position = CGPoint(x: emitter.position.x * scale, y: emitter.position.y * scale)
            emitter.targetNode = world
            node.addChild(emitter)
        }
        // Behind the bird and the pipes, in front of the map.
        node.zPosition = -1
        return node
    }
}

enum TrailEffect {
    static let ids = ["feathers", "stardust", "petals", "bubbles", "comet", "snow"]

    /// The particles that stream from the bird's tail. They drift back at the
    /// speed of the pipes, so the trail hangs in the air the bird flew through.
    /// - Parameter speed: points per frame the world moves.
    static func emitters(_ id: String, speed: CGFloat, scale: CGFloat) -> [SKEmitterNode] {
        let drift = speed * 60
        func base(_ texture: String, rate: CGFloat, life: CGFloat, size: CGFloat) -> SKEmitterNode {
            let e = SKEmitterNode()
            e.particleTexture = LookTexture.crisp(texture)
            e.particleBirthRate = rate
            e.particleLifetime = life
            e.particleScale = size * scale
            e.particleSpeed = drift
            e.emissionAngle = .pi
            e.emissionAngleRange = 0
            e.particleAlphaSpeed = -1 / life
            e.position = CGPoint(x: -16, y: 0)
            return e
        }
        func tint(_ e: SKEmitterNode, _ colors: [UInt32]) {
            e.particleColorBlendFactor = 1
            let steps = max(1, colors.count - 1)
            e.particleColorSequence = SKKeyframeSequence(keyframeValues: colors.map { UIColor(look: $0) },
                                                         times: colors.indices.map { NSNumber(value: Double($0) / Double(steps)) })
        }

        switch id {
        case "feathers":
            // Soft feathers that spin and sink.
            let e = base("fx_feather", rate: 12, life: 1.7, size: 0.75)
            e.particleScaleRange = 0.35 * scale
            e.particlePositionRange = CGVector(dx: 6, dy: 14 * scale)
            e.particleRotationRange = .pi * 2
            e.particleRotationSpeed = 1.4
            e.yAcceleration = -30 * scale
            e.particleSpeedRange = 24 * scale
            e.emissionAngleRange = 0.3
            tint(e, [0xFFFFFF, 0xE3ECFF, 0xB9C9F5])
            return [e]
        case "stardust":
            let stars = base("fx_star", rate: 26, life: 0.9, size: 0.55)
            stars.particleScaleRange = 0.4 * scale
            stars.particlePositionRange = CGVector(dx: 4, dy: 16 * scale)
            stars.particleRotationRange = .pi
            stars.particleRotationSpeed = 2
            tint(stars, [0xFFFFFF, 0xFF9AD8, 0x8F7BFF])
            let sparks = base("fx_spark", rate: 22, life: 0.6, size: 0.4)
            sparks.particlePositionRange = CGVector(dx: 4, dy: 20 * scale)
            tint(sparks, [0xFFFFFF, 0x7DE3FF])
            return [stars, sparks]
        case "petals":
            let e = base("fx_petal", rate: 15, life: 1.5, size: 0.6)
            e.particleScaleRange = 0.3 * scale
            e.particlePositionRange = CGVector(dx: 4, dy: 14 * scale)
            e.particleRotationRange = .pi * 2
            e.particleRotationSpeed = 3
            e.yAcceleration = -46 * scale
            e.particleSpeedRange = 30 * scale
            e.emissionAngleRange = 0.35
            tint(e, [0xFFE3EE, 0xFF9EC4, 0xFF6FA3])
            return [e]
        case "bubbles":
            let e = base("fx_ring", rate: 13, life: 1.4, size: 0.55)
            e.particleScaleRange = 0.5 * scale
            e.particlePositionRange = CGVector(dx: 4, dy: 14 * scale)
            e.yAcceleration = 60 * scale
            e.emissionAngleRange = 0.3
            tint(e, [0xFFFFFF, 0xA9F1FF, 0x5FC8FF])
            return [e]
        case "comet":
            let tail = base("fx_glow", rate: 90, life: 0.55, size: 1.5)
            tail.particleScaleSpeed = -2.4 * scale
            tail.particlePositionRange = CGVector(dx: 2, dy: 5 * scale)
            tail.particleBlendMode = .add
            tint(tail, [0xFFE9DC, 0xFF8A5C, 0xFF3D77, 0x7A1D9F])
            let embers = base("fx_dot", rate: 24, life: 0.9, size: 0.22)
            embers.particlePositionRange = CGVector(dx: 4, dy: 12 * scale)
            embers.emissionAngleRange = 0.5
            embers.particleSpeedRange = 60 * scale
            tint(embers, [0xFFFFFF, 0xFF8A5C])
            return [tail, embers]
        case "snow":
            let e = base("fx_flake", rate: 14, life: 1.5, size: 0.7)
            e.particleScaleRange = 0.45 * scale
            e.particlePositionRange = CGVector(dx: 6, dy: 16 * scale)
            e.particleRotationRange = .pi * 2
            e.particleRotationSpeed = 1.8
            e.yAcceleration = -18 * scale
            e.particleSpeedRange = 26 * scale
            e.emissionAngleRange = 0.28
            tint(e, [0xFFFFFF, 0xD9F1FF, 0x9FD4FF])
            return [e]
        default:
            return []
        }
    }
}

// MARK: - Weather

enum MapWeather {
    /// Snow, bubbles, petals and the like, drifting across the whole field.
    static func emitters(_ map: String, size: CGSize) -> [SKEmitterNode] {
        func field(_ texture: String, rate: CGFloat, life: CGFloat, size s: CGFloat, color: UInt32, alpha: CGFloat) -> SKEmitterNode {
            let e = SKEmitterNode()
            e.particleTexture = LookTexture.crisp(texture)
            // More room, more particles; the count per area stays the same.
            e.particleBirthRate = rate * max(1, size.width / 400)
            e.particleLifetime = life
            e.particleScale = s
            e.particleScaleRange = s * 0.8
            e.particleAlpha = alpha
            e.particleAlphaRange = alpha * 0.5
            e.particleColor = UIColor(look: color)
            e.particleColorBlendFactor = 1
            e.particleColorSequence = nil
            return e
        }
        let e: SKEmitterNode
        switch map {
        case "aurora":
            e = field("fx_dot", rate: 11, life: 12, size: 0.26, color: 0xFFFFFF, alpha: 0.85)
            e.position = CGPoint(x: size.width * 0.75, y: size.height + 10)
            e.particlePositionRange = CGVector(dx: size.width * 1.6, dy: 0)
            e.emissionAngle = -.pi * 0.62
            e.emissionAngleRange = 0.3
            e.particleSpeed = 74
            e.particleSpeedRange = 34
        case "coral":
            e = field("fx_ring", rate: 3, life: 9, size: 0.7, color: 0xD9FAFF, alpha: 0.7)
            e.position = CGPoint(x: size.width * 0.6, y: FlightLook.floorHeight)
            e.particlePositionRange = CGVector(dx: size.width * 1.2, dy: 0)
            e.emissionAngle = .pi * 0.56
            e.emissionAngleRange = 0.2
            e.particleSpeed = 88
            e.particleSpeedRange = 40
        case "neon":
            // Rain, thin and fast.
            e = field("fx_confetti", rate: 40, life: 1.6, size: 0.5, color: 0xB9A9FF, alpha: 0.3)
            e.particleSize = CGSize(width: 1.4, height: 26)
            e.position = CGPoint(x: size.width * 0.6, y: size.height + 20)
            e.particlePositionRange = CGVector(dx: size.width * 1.4, dy: 0)
            e.emissionAngle = -.pi * 0.53
            e.particleRotation = -.pi * 0.03
            e.particleSpeed = 760
            e.particleSpeedRange = 160
        case "mesa":
            e = field("fx_glow", rate: 4, life: 9, size: 0.3, color: 0xFFE0D2, alpha: 0.65)
            e.position = CGPoint(x: size.width + 10, y: size.height * 0.45)
            e.particlePositionRange = CGVector(dx: 0, dy: size.height * 0.8)
            e.emissionAngle = .pi
            e.emissionAngleRange = 0.3
            e.particleSpeed = 80
            e.particleSpeedRange = 40
        case "cloud":
            e = field("fx_petal", rate: 3, life: 11, size: 0.5, color: 0xFF8FB8, alpha: 0.9)
            e.position = CGPoint(x: size.width * 0.9, y: size.height + 10)
            e.particlePositionRange = CGVector(dx: size.width * 1.6, dy: 0)
            e.emissionAngle = -.pi * 0.66
            e.emissionAngleRange = 0.35
            e.particleSpeed = 84
            e.particleSpeedRange = 30
            e.particleRotationRange = .pi * 2
            e.particleRotationSpeed = 1.6
        case "space":
            e = field("fx_spark", rate: 5, life: 7, size: 0.4, color: 0xFFFFFF, alpha: 0.9)
            e.position = CGPoint(x: size.width + 10, y: size.height * 0.6)
            e.particlePositionRange = CGVector(dx: 0, dy: size.height * 0.8)
            e.emissionAngle = .pi
            e.particleSpeed = 110
            e.particleSpeedRange = 70
        default:
            return []
        }
        // Start with the air already full instead of a first few empty seconds.
        e.advanceSimulationTime(Double(e.particleLifetime))
        return [e]
    }
}

// MARK: - Fireworks

/// Colors and spark shape of a celebration.
struct FireworkStyle {
    let colors: [FireworkColor]
    /// nil: the round spark the game has always used.
    let texture: String?
    var size: CGFloat = 1
    var spin: CGFloat = 0

    static let ids = ["hearts", "stars", "snowfall", "blossom", "bubblepop", "confetti"]

    static func named(_ id: String) -> FireworkStyle {
        func pairs(_ p: [(UInt32, UInt32)]) -> [FireworkColor] {
            p.map { FireworkColor(inner: UIColor(look: $0.0), outer: UIColor(look: $0.1)) }
        }
        switch id {
        case "hearts":
            return FireworkStyle(colors: pairs([(0xFFE3EE, 0xFF5F93), (0xFFC0D8, 0xE6397A), (0xFFFFFF, 0xFF8FB8)]), texture: "fx_heart", size: 1.15)
        case "stars":
            return FireworkStyle(colors: pairs([(0xFFFFFF, 0x49E6FF), (0xF1E4FF, 0x8F5CFF), (0xFFE3F6, 0xFF4FC0)]), texture: "fx_star", size: 1.1, spin: 4)
        case "snowfall":
            return FireworkStyle(colors: pairs([(0xFFFFFF, 0x8FD6F8), (0xF2FCFF, 0x4F94DC), (0xFFFFFF, 0xC5B8FF)]), texture: "fx_flake", size: 1.2, spin: 2)
        case "blossom":
            return FireworkStyle(colors: pairs([(0xFFF0F6, 0xFF9EC4), (0xFFFFFF, 0xFFB0A0), (0xFFE3EE, 0xD98CFF)]), texture: "fx_petal", size: 1.1, spin: 5)
        case "bubblepop":
            return FireworkStyle(colors: pairs([(0xFFFFFF, 0x5FC8FF), (0xE9FFFB, 0x3CD6B8), (0xFFF0FA, 0xFF8ADE)]), texture: "fx_ring", size: 1.25)
        case "confetti":
            return FireworkStyle(colors: pairs([(0xFF6F91, 0xFF3F6E), (0x7DE3FF, 0x2F8CFF), (0xC7A4FF, 0x7A4DFF), (0x8FF0C4, 0x1FB88E)]), texture: "fx_confetti", size: 1, spin: 9)
        default:
            return classic
        }
    }

    /// The six colors the celebration has always drawn from.
    static let classic = FireworkStyle(colors: [
        FireworkColor(inner: UIColor(red: 1.0, green: 0.9, blue: 0.5, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.7, blue: 0.1, alpha: 1.0)),  // Gold
        FireworkColor(inner: UIColor(red: 0.6, green: 0.8, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1.0)),  // Blue
        FireworkColor(inner: UIColor(red: 1.0, green: 0.6, blue: 0.6, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1.0)),  // Red
        FireworkColor(inner: UIColor(red: 0.7, green: 1.0, blue: 0.7, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.8, blue: 0.3, alpha: 1.0)),  // Green
        FireworkColor(inner: UIColor(red: 0.9, green: 0.7, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1.0)),  // Purple
        FireworkColor(inner: UIColor(red: 1.0, green: 0.8, blue: 0.5, alpha: 1.0), outer: UIColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1.0)),  // Orange
    ], texture: nil)
}
