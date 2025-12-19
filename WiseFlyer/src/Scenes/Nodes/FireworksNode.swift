//
//  FireworksNode.swift
//  WiseFlyer
//
//  Fireworks particle effect for celebrating new high scores
//

import Foundation
import SpriteKit

class FireworksNode: SKNode {

    override init() {
        super.init()
        setupFireworks()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setupFireworks()
    }

    private func setupFireworks() {
        // Create a simple particle texture programmatically
        let particleTexture = createParticleTexture()

        // Create multiple emitter nodes for a more impressive effect
        let colors: [UIColor] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .magenta]

        for i in 0..<8 {
            let emitter = SKEmitterNode()

            // Particle appearance
            emitter.particleTexture = particleTexture
            emitter.particleBirthRate = 50
            emitter.numParticlesToEmit = 100
            emitter.particleLifetime = 2.0
            emitter.particleLifetimeRange = 0.5

            // Particle size
            emitter.particleScale = 0.3
            emitter.particleScaleRange = 0.2
            emitter.particleScaleSpeed = -0.15

            // Particle color
            emitter.particleColor = colors[i]
            emitter.particleColorBlendFactor = 1.0
            emitter.particleAlpha = 1.0
            emitter.particleAlphaSpeed = -0.5

            // Particle physics
            emitter.emissionAngle = CGFloat(i) * (2 * .pi / 8)
            emitter.emissionAngleRange = .pi / 8
            emitter.particleSpeed = 200
            emitter.particleSpeedRange = 100

            // Particle motion
            emitter.xAcceleration = 0
            emitter.yAcceleration = -50

            // Blend mode for bright appearance
            emitter.particleBlendMode = .add

            addChild(emitter)
        }

        // Auto-remove after particles finish
        run(SKAction.sequence([
            SKAction.wait(forDuration: 3.0),
            SKAction.removeFromParent()
        ]))
    }

    private func createParticleTexture() -> SKTexture {
        // Create a simple circular particle texture
        let size = CGSize(width: 8, height: 8)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        let context = UIGraphicsGetCurrentContext()!

        // Draw a circle
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(origin: .zero, size: size))

        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()

        return SKTexture(image: image)
    }

    static func createFirework(at position: CGPoint, in scene: SKScene) {
        let firework = FireworksNode()
        firework.position = position
        firework.zPosition = -1 // Behind pipes but in front of background
        scene.addChild(firework)
    }
}
