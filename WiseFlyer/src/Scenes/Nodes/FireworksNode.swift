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
        print("🎆 Setting up fireworks particle emitters")
        // Create a simple particle texture programmatically
        let particleTexture = createParticleTexture()

        // Create multiple emitter nodes for a more impressive effect
        let colors: [UIColor] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .magenta]

        for i in 0..<8 {
            let emitter = SKEmitterNode()

            // Particle appearance
            emitter.particleTexture = particleTexture
            emitter.particleBirthRate = 200  // Increased from 50
            emitter.numParticlesToEmit = 300  // Increased from 100
            emitter.particleLifetime = 2.5  // Increased from 2.0
            emitter.particleLifetimeRange = 0.5

            // Particle size - MUCH LARGER
            emitter.particleScale = 1.0  // Increased from 0.3
            emitter.particleScaleRange = 0.5  // Increased from 0.2
            emitter.particleScaleSpeed = -0.2

            // Particle color
            emitter.particleColor = colors[i]
            emitter.particleColorBlendFactor = 1.0
            emitter.particleAlpha = 1.0
            emitter.particleAlphaSpeed = -0.4  // Slower fade

            // Particle physics - FASTER
            emitter.emissionAngle = CGFloat(i) * (2 * .pi / 8)
            emitter.emissionAngleRange = .pi / 6  // Wider spread
            emitter.particleSpeed = 300  // Increased from 200
            emitter.particleSpeedRange = 150  // Increased from 100

            // Particle motion
            emitter.xAcceleration = 0
            emitter.yAcceleration = -100  // Stronger gravity

            // Blend mode for bright appearance
            emitter.particleBlendMode = .add

            addChild(emitter)
        }

        // Auto-remove after particles finish
        run(SKAction.sequence([
            SKAction.wait(forDuration: 4.0),  // Increased from 3.0
            SKAction.removeFromParent()
        ]))
    }

    private func createParticleTexture() -> SKTexture {
        // Create a simple circular particle texture - LARGER
        let size = CGSize(width: 16, height: 16)  // Increased from 8x8
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        let context = UIGraphicsGetCurrentContext()!

        // Draw a circle with glow
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(origin: .zero, size: size))

        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()

        return SKTexture(image: image)
    }

    static func createFirework(at position: CGPoint, in scene: SKScene) {
        let firework = FireworksNode()
        firework.position = position
        firework.zPosition = 1000 // On top of everything
        scene.addChild(firework)
        print("🎆 Fireworks created at position: \(position)")
    }
}
