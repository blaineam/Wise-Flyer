//
//  FlightLook.swift
//  WiseFlyer
//
//  What a round looks like: which bird, pipes, map, trail and fireworks. It
//  only names artwork. The bird's body, the pipes' rectangle and the floor's
//  height are the same for every look, so nothing chosen here makes the game
//  easier or harder.
//

import CoreGraphics
import Foundation

struct FlightLook: Equatable, Sendable {
    static let original = "classic"

    var bird = original
    var pipes = original
    var map = original
    /// nil: no trail.
    var trail: String?
    var fireworks = original

    /// The look the game has always had. The iMessage game always uses it.
    static let classic = FlightLook()

    // MARK: Artwork names

    /// Three wing poses, in the order they play.
    static func birdFrames(_ bird: String) -> [String] {
        bird == original ? ["bird_1", "bird_2", "bird_3"] : (1...3).map { "bird_\(bird)_\($0)" }
    }

    static func pipeTop(_ pipes: String) -> String { pipes == original ? "pipe_top" : "pipe_\(pipes)_top" }
    static func pipeBottom(_ pipes: String) -> String { pipes == original ? "pipe_bottom" : "pipe_\(pipes)_bottom" }
    static func floor(_ map: String) -> String { map == original ? "floor" : "map_\(map)_floor" }
    static func layer(_ layer: MapLayer, of map: String) -> String { "map_\(map)_\(layer.rawValue)" }

    // MARK: Sizes every look keeps (points)

    static let birdSize = CGSize(width: 49, height: 48)
    static let pipeSize = CGSize(width: 52, height: 568)
    static let floorHeight: CGFloat = 108
    /// Maps are drawn 850 tall and scaled to the play field.
    static let mapHeight: CGFloat = 850
}

/// The scrolling parts of a map, back to front. The speed is a share of the pipes' speed.
enum MapLayer: String, CaseIterable, Sendable {
    case far, mid, near

    var speed: CGFloat {
        switch self {
        case .far: 0.08
        case .mid: 0.2
        case .near: 0.45
        }
    }
}
