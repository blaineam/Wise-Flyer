//
//  GamePhysics.swift
//  WiseFlyerCore
//
//  Shared physics constants for consistent gameplay across all platforms.
//  These values are the source of truth - both main app and iMessage extension use them.
//

import Foundation

/// Physics constants for Wise Flyer gameplay.
/// All game scenes should use these values to ensure consistent gameplay.
public struct GamePhysics {

    // MARK: - Bird Physics

    /// Bird's physics body size (collision rectangle)
    public static let birdBodySize = CGSize(width: 26, height: 18)

    /// Bird's physics body mass
    public static let birdMass: CGFloat = 0.1

    /// Impulse applied when player taps (flap)
    public static let flapImpulse: CGFloat = 40

    /// Rotation scaling factor based on velocity
    public static let rotationScale: CGFloat = 0.0005

    // MARK: - Gap & Pipe Sizing (Ratio-Based)

    /// Gap height as multiple of bird height (gap = birdHeight * 9.0 = 162)
    public static let gapHeightMultiplier: CGFloat = 9.0

    /// Minimum pipe height as multiple of bird height
    public static let minPipeHeightMultiplier: CGFloat = 1.5

    /// Calculate the vertical gap size based on bird height
    public static func gapSize(birdHeight: CGFloat = birdBodySize.height) -> CGFloat {
        return birdHeight * gapHeightMultiplier
    }

    /// Calculate minimum pipe height based on bird height
    public static func minPipeHeight(birdHeight: CGFloat = birdBodySize.height) -> CGFloat {
        return birdHeight * minPipeHeightMultiplier
    }

    // MARK: - Pipe Generation Variance (Ratio-Based)

    /// Maximum upward variance from previous pipe (as ratio of full valid range)
    public static let pipeUpVarianceRatio: CGFloat = 0.25

    /// Maximum downward variance from previous pipe (as ratio of full valid range)
    public static let pipeDownVarianceRatio: CGFloat = 0.35

    // MARK: - Scrolling Speeds

    /// Base floor scrolling speed (pixels per frame at 60fps)
    public static let baseFloorSpeed: CGFloat = 3.0

    /// Background scroll speed relative to floor (parallax effect)
    public static let backgroundSpeedRatio: CGFloat = 0.5

    /// Horizontal spacing between pipes
    public static let pipeSpacing: CGFloat = 180

    // MARK: - Physics Categories (Bitmasks)

    public static let worldCategory: UInt32 = 0x1 << 0
    public static let birdCategory: UInt32 = 0x1 << 1
    public static let floorCategory: UInt32 = 0x1 << 2
    public static let pipeCategory: UInt32 = 0x1 << 3

    // MARK: - Animation

    /// Time per frame for bird flapping animation
    public static let flapAnimationFrameTime: TimeInterval = 0.2

    /// Bird textures names (in order)
    public static let birdTextureNames = ["bird_1", "bird_2", "bird_3"]
}
