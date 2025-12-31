//
//  SeededRandom.swift
//  WiseFlyerCore
//
//  Deterministic random number generator for synchronized pipe generation
//  in Wise Flyer Attack multiplayer challenges.
//

import Foundation
import GameplayKit

/// A deterministic random number generator using GameplayKit's Mersenne Twister.
/// Given the same seed, this will always produce the same sequence of random numbers.
public class SeededRandom {
    private var generator: GKMersenneTwisterRandomSource

    /// Initialize with a specific seed for reproducible random sequences
    public init(seed: UInt64) {
        self.generator = GKMersenneTwisterRandomSource(seed: seed)
    }

    /// Generate a random Float between min and max (inclusive)
    public func nextFloat(min: Float, max: Float) -> Float {
        let random = generator.nextUniform()  // Returns 0.0 to 1.0
        return min + (random * (max - min))
    }

    /// Generate a random CGFloat between min and max (inclusive)
    public func nextCGFloat(min: CGFloat, max: CGFloat) -> CGFloat {
        return CGFloat(nextFloat(min: Float(min), max: Float(max)))
    }

    /// Generate a random Int between min and max (inclusive)
    public func nextInt(min: Int, max: Int) -> Int {
        return generator.nextInt(upperBound: max - min + 1) + min
    }

    /// Generate a random Bool
    public func nextBool() -> Bool {
        return generator.nextBool()
    }

    /// Generate a cryptographically secure random seed
    public static func generateSeed() -> UInt64 {
        var seed: UInt64 = 0
        _ = SecRandomCopyBytes(kSecRandomDefault, 8, &seed)
        return seed
    }
}
