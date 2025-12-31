//
//  PipeGenerator.swift
//  WiseFlyerCore
//
//  Deterministic pipe gap positioning algorithm.
//  Uses normalized ratios for cross-device consistency - same seed = same layout.
//
//  Extracted from main app's Scene.swift to ensure identical gameplay
//  in both the main app and iMessage extension.
//

import Foundation

/// Generates pipe gap positions deterministically using seeded randomness.
/// Uses normalized ratio-based calculations for consistent cross-device gameplay.
public class PipeGenerator {
    private let seededRandom: SeededRandom?
    private var lastGapRatio: CGFloat?

    /// Initialize with optional seed for deterministic generation.
    /// - Parameter seed: If provided, pipe positions will be reproducible
    public init(seed: UInt64?) {
        self.seededRandom = seed.map { SeededRandom(seed: $0) }
    }

    /// Reset the generator state for a new game
    public func reset() {
        lastGapRatio = nil
    }

    /// Calculate the next gap Y position using the main app's ratio-based algorithm.
    ///
    /// This algorithm ensures:
    /// - Same seed produces identical pipe layouts on any device
    /// - Variance is proportional to available space (ratio-based)
    /// - Smooth progression with limited jump between consecutive pipes
    ///
    /// - Parameters:
    ///   - sceneHeight: Total height of the scene
    ///   - floorHeight: Height of the floor at the bottom
    ///   - gapSize: Vertical gap size between pipes (use GamePhysics.gapSize())
    ///   - minPipeHeight: Minimum visible pipe height (use GamePhysics.minPipeHeight())
    /// - Returns: Y position where the gap should START (bottom of gap)
    public func nextGapPosition(
        sceneHeight: CGFloat,
        floorHeight: CGFloat,
        gapSize: CGFloat,
        minPipeHeight: CGFloat
    ) -> CGFloat {
        // Calculate valid range for gap start position
        // Gap can be positioned from (floor + minPipe) to (top - gap - minPipe)
        let minGapStartY = floorHeight + minPipeHeight
        let maxGapStartY = sceneHeight - gapSize - minPipeHeight
        let fullGapRange = maxGapStartY - minGapStartY

        // Handle edge case: screen too small
        guard fullGapRange > 0 else {
            let centerY = floorHeight + (sceneHeight - floorHeight) / 2
            return centerY - (gapSize / 2)
        }

        let gapStartY: CGFloat

        if let previousRatio = lastGapRatio {
            // Apply variance from previous pipe position (ratio-based)
            // This ensures consistent behavior across different screen sizes

            // Asymmetric variance as a RATIO of the full range
            let upVarianceRatio = GamePhysics.pipeUpVarianceRatio     // 0.25 - can move up 25% of range
            let downVarianceRatio = GamePhysics.pipeDownVarianceRatio // 0.35 - can move down 35% of range

            // Calculate constrained range in normalized space (0-1)
            let constrainedMinRatio = max(0, previousRatio - downVarianceRatio)
            let constrainedMaxRatio = min(1, previousRatio + upVarianceRatio)
            let constrainedRatioRange = constrainedMaxRatio - constrainedMinRatio

            if constrainedRatioRange > 0 {
                let randomRatio: CGFloat
                if let seeded = seededRandom {
                    // Seeded: generate normalized value 0-1, then scale to constrained range
                    randomRatio = constrainedMinRatio + seeded.nextCGFloat(min: 0, max: 1) * constrainedRatioRange
                } else {
                    // Non-seeded: use standard random
                    randomRatio = constrainedMinRatio + CGFloat.random(in: 0...1) * constrainedRatioRange
                }
                lastGapRatio = randomRatio
                gapStartY = minGapStartY + randomRatio * fullGapRange
            } else {
                // No variance available, use previous position
                gapStartY = minGapStartY + previousRatio * fullGapRange
            }
        } else {
            // First pipe - use full range with normalized random
            let randomRatio: CGFloat
            if let seeded = seededRandom {
                randomRatio = seeded.nextCGFloat(min: 0, max: 1)
            } else {
                randomRatio = CGFloat.random(in: 0...1)
            }
            lastGapRatio = randomRatio
            gapStartY = minGapStartY + randomRatio * fullGapRange
        }

        return gapStartY
    }

    /// Convenience method that uses GamePhysics defaults
    public func nextGapPosition(sceneHeight: CGFloat, floorHeight: CGFloat) -> CGFloat {
        return nextGapPosition(
            sceneHeight: sceneHeight,
            floorHeight: floorHeight,
            gapSize: GamePhysics.gapSize(),
            minPipeHeight: GamePhysics.minPipeHeight()
        )
    }
}
