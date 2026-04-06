//
//  FireworksNode.swift
//  WiseFlyer
//
//  Fireworks particle effect for celebrating new high scores
//

import Foundation
import SpriteKit
import AVFoundation

struct FireworkColor {
    let inner: UIColor  // Lighter inner color
    let outer: UIColor  // Darker outer color
}

enum MedalTier {
    case none
    case bronze
    case silver
    case gold
    case platinum

    static func fromScore(_ score: Int) -> MedalTier {
        if score >= 50 { return .platinum }
        if score >= 30 { return .gold }
        if score >= 15 { return .silver }
        if score >= 5 { return .bronze }
        return .none
    }
}

class FireworksNode: SKNode {

    let innerColor: UIColor
    let outerColor: UIColor
    let scale: CGFloat
    private var audioPlayer: AVAudioPlayer?

    init(innerColor: UIColor, outerColor: UIColor, scale: CGFloat = 1.0) {
        self.innerColor = innerColor
        self.outerColor = outerColor
        self.scale = scale
        super.init()
        setupFireworks()
    }

    required init?(coder aDecoder: NSCoder) {
        self.innerColor = .white
        self.outerColor = .red
        self.scale = 1.0
        super.init(coder: aDecoder)
        setupFireworks()
    }

    private func setupFireworks() {
        let particleTexture = createParticleTexture()

        // Single emitter with radial burst
        let emitter = SKEmitterNode()

        // Particle appearance
        emitter.particleTexture = particleTexture
        emitter.particleBirthRate = 150 * scale
        emitter.numParticlesToEmit = Int(250 * scale)
        emitter.particleLifetime = 1.8
        emitter.particleLifetimeRange = 0.4

        // Particle size
        emitter.particleScale = 0.8 * scale
        emitter.particleScaleRange = 0.3 * scale
        emitter.particleScaleSpeed = -0.3

        // Two-tone color effect: start with inner (light), end with outer (dark)
        emitter.particleColor = innerColor
        emitter.particleColorBlendFactor = 1.0
        emitter.particleColorSequence = nil

        // Create color ramp from inner to outer
        let colorRamp = SKKeyframeSequence(
            keyframeValues: [innerColor, outerColor],
            times: [0.0, 0.5]
        )
        emitter.particleColorSequence = colorRamp

        emitter.particleAlpha = 1.0
        emitter.particleAlphaSpeed = -0.5

        // Radial explosion in all directions
        emitter.emissionAngle = 0
        emitter.emissionAngleRange = .pi * 2  // Full circle
        emitter.particleSpeed = 250 * scale
        emitter.particleSpeedRange = 100 * scale

        // Gravity
        emitter.xAcceleration = 0
        emitter.yAcceleration = -80

        // Blend mode for bright appearance
        emitter.particleBlendMode = .add

        // Ensure particles render at the correct z level (above text)
        emitter.zPosition = 0
        emitter.particleZPosition = 500  // High z so particles appear in front of everything

        addChild(emitter)

        // Play random section of fireworks sound
        playFireworksSound()

        // Auto-remove after particles finish
        run(SKAction.sequence([
            SKAction.wait(forDuration: 2.5),
            SKAction.run { [weak self] in
                guard let self = self else { return }
                self.stopSound()

                // Remove from activeFireworks array if present
                if let scene = self.scene as? Scene {
                    scene.activeFireworks.removeAll { $0 === self }
                }
            },
            SKAction.removeFromParent()
        ]))
    }

    private func playFireworksSound() {
        guard let path = Bundle.main.path(forResource: "fireworks", ofType: "mp3") else {
            #if DEBUG
            print("⚠️ Could not find fireworks.mp3")
            #endif
            return
        }

        do {
            let url = URL(fileURLWithPath: path)
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            guard let player = audioPlayer else { return }

            // Get random start time (fireworks.mp3 duration varies, so we'll get a random section)
            // Assuming the file is at least 2 seconds long
            let duration = player.duration
            let playDuration: TimeInterval = 2.5  // Match fireworks animation duration
            let maxStartTime = max(0, duration - playDuration)
            let randomStartTime = TimeInterval.random(in: 0...maxStartTime)

            player.currentTime = randomStartTime
            player.prepareToPlay()
            player.play()

            // Schedule audio stop after playDuration (backup in case SKAction cleanup fails)
            DispatchQueue.main.asyncAfter(deadline: .now() + playDuration) { [weak self] in
                self?.audioPlayer?.stop()
                self?.audioPlayer = nil
            }

            #if DEBUG
            print("🎵 Playing fireworks sound from \(randomStartTime)s for \(playDuration)s")
            #endif
        } catch {
            #if DEBUG
            print("⚠️ Error playing fireworks sound: \(error)")
            #endif
        }
    }

    func stopSound() {
        audioPlayer?.stop()
        audioPlayer = nil
    }

    func stopImmediately() {
        stopSound()
        removeAllActions()
        removeFromParent()
    }

    private func createParticleTexture() -> SKTexture {
        let size = CGSize(width: 12, height: 12)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        let context = UIGraphicsGetCurrentContext()!

        // Draw a circle
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(origin: .zero, size: size))

        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()

        return SKTexture(image: image)
    }

    /// Create fireworks for any SKScene (standalone celebration, no tracking)
    static func createFireworksCelebration(for medal: MedalTier, in skScene: SKScene) {
        #if DEBUG
        print("🎆 Creating \(medal) tier fireworks celebration (standalone)")
        #endif

        // If it's our custom Scene, use the tracking version
        if let scene = skScene as? Scene {
            createFireworksCelebrationTracked(for: medal, in: scene)
            return
        }

        // For plain SKScene, create without tracking
        let colorPalette: [FireworkColor] = [
            FireworkColor(inner: UIColor(red: 1.0, green: 0.9, blue: 0.5, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.7, blue: 0.1, alpha: 1.0)),
            FireworkColor(inner: UIColor(red: 0.6, green: 0.8, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1.0)),
            FireworkColor(inner: UIColor(red: 1.0, green: 0.6, blue: 0.6, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1.0)),
            FireworkColor(inner: UIColor(red: 0.7, green: 1.0, blue: 0.7, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.8, blue: 0.3, alpha: 1.0)),
            FireworkColor(inner: UIColor(red: 0.9, green: 0.7, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1.0)),
            FireworkColor(inner: UIColor(red: 1.0, green: 0.8, blue: 0.5, alpha: 1.0), outer: UIColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1.0)),
        ]

        let (sequences, baseScale): (Int, CGFloat) = {
            switch medal {
            case .none: return (0, 0.0)
            case .bronze: return (1, 0.6)
            case .silver: return (1, 0.8)
            case .gold: return (2, 1.0)
            case .platinum: return (3, 1.2)
            }
        }()

        for sequence in 0..<sequences {
            let sequenceDelay = Double(sequence) * 2.0

            let configs: [(delay: Double, heightFactor: CGFloat, scale: CGFloat, xOffset: CGFloat)] = [
                (0.0, 0.65, baseScale, 0),
                (0.4, 0.55, baseScale * 0.75, -120),
                (0.7, 0.60, baseScale * 0.85, 130)
            ]

            for config in configs {
                let totalDelay = sequenceDelay + config.delay
                let color = colorPalette.randomElement()!

                skScene.run(SKAction.sequence([
                    SKAction.wait(forDuration: totalDelay),
                    SKAction.run {
                        let position = CGPoint(
                            x: skScene.frame.midX + config.xOffset,
                            y: skScene.frame.maxY * config.heightFactor
                        )

                        let firework = FireworksNode(
                            innerColor: color.inner,
                            outerColor: color.outer,
                            scale: config.scale
                        )
                        firework.position = position
                        firework.zPosition = 1000
                        skScene.addChild(firework)
                    }
                ]))
            }
        }
    }

    /// Create fireworks for our custom Scene class (with tracking)
    private static func createFireworksCelebrationTracked(for medal: MedalTier, in scene: Scene) {
        #if DEBUG
        print("🎆 Creating \(medal) tier fireworks celebration (tracked)")
        #endif

        // Define color palette
        let colorPalette: [FireworkColor] = [
            FireworkColor(inner: UIColor(red: 1.0, green: 0.9, blue: 0.5, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.7, blue: 0.1, alpha: 1.0)),  // Gold
            FireworkColor(inner: UIColor(red: 0.6, green: 0.8, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1.0)),  // Blue
            FireworkColor(inner: UIColor(red: 1.0, green: 0.6, blue: 0.6, alpha: 1.0), outer: UIColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1.0)),  // Red
            FireworkColor(inner: UIColor(red: 0.7, green: 1.0, blue: 0.7, alpha: 1.0), outer: UIColor(red: 0.2, green: 0.8, blue: 0.3, alpha: 1.0)),  // Green
            FireworkColor(inner: UIColor(red: 0.9, green: 0.7, blue: 1.0, alpha: 1.0), outer: UIColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1.0)),  // Purple
            FireworkColor(inner: UIColor(red: 1.0, green: 0.8, blue: 0.5, alpha: 1.0), outer: UIColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1.0)),  // Orange
        ]

        // Medal-specific settings
        let sequences: Int
        let baseScale: CGFloat

        switch medal {
        case .none:
            sequences = 0
            baseScale = 0.0
        case .bronze:
            sequences = 1
            baseScale = 0.6
        case .silver:
            sequences = 1
            baseScale = 0.8
        case .gold:
            sequences = 2
            baseScale = 1.0
        case .platinum:
            sequences = 3
            baseScale = 1.2
        }

        // Create sequences
        for sequence in 0..<sequences {
            let sequenceDelay = Double(sequence) * 2.0  // 2 seconds between sequences

            // Three fireworks per sequence with staggered timing
            let fireworkConfigs: [(delay: Double, heightFactor: CGFloat, scale: CGFloat, xOffset: CGFloat)] = [
                (0.0, 0.65, baseScale, 0),           // Center - first, tallest
                (0.4, 0.55, baseScale * 0.75, -120), // Left - smaller, lower
                (0.7, 0.60, baseScale * 0.85, 130)   // Right - medium, medium height
            ]

            for (index, config) in fireworkConfigs.enumerated() {
                let totalDelay = sequenceDelay + config.delay
                let color = colorPalette.randomElement()!

                scene.run(SKAction.sequence([
                    SKAction.wait(forDuration: totalDelay),
                    SKAction.run {
                        let position = CGPoint(
                            x: scene.frame.midX + config.xOffset,
                            y: scene.frame.maxY * config.heightFactor
                        )

                        let firework = FireworksNode(
                            innerColor: color.inner,
                            outerColor: color.outer,
                            scale: config.scale
                        )
                        firework.position = position
                        firework.zPosition = 1000
                        scene.addChild(firework)
                        scene.activeFireworks.append(firework)

                        #if DEBUG
                        print("🎆 Firework \(index + 1) of sequence \(sequence + 1) at \(position)")
                        #endif
                    }
                ]))
            }
        }
    }
}
