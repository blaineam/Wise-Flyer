//
//  LookPreview.swift
//  WiseFlyer
//
//  A small live game that plays itself: the chosen bird flies through the
//  chosen pipes on the chosen map. No sound, no physics, no score.
//

import SpriteKit
import SwiftUI

final class LookPreviewScene: SKScene {
    private var look = FlightLook.classic
    private var showsFireworks = false

    private var map: SKScrollingNode?
    private var ground: SKScrollingNode?
    private var bird: BirdNode?
    private var trail: TrailNode?
    private var pipes: [(top: SKSpriteNode, bottom: SKSpriteNode, gapY: CGFloat)] = []
    private var velocity: CGFloat = 0
    private var sinceFirework: CGFloat = 0
    private var turn = 0

    /// The play field is shown a little smaller than life, so a short preview still has pipes above and below.
    private let zoom: CGFloat = 0.72
    private let world = SKNode()
    private var field: CGSize { CGSize(width: size.width / zoom, height: size.height / zoom) }
    private let pace: CGFloat = 2.4
    private let gap: CGFloat = 162
    private let spacing: CGFloat = 215
    /// Only a strip of the floor shows, to leave room for the sky.
    private let floorShown: CGFloat = 46
    /// A gentle route through the gaps, as shares of the sky.
    private let heights: [CGFloat] = [0.5, 0.62, 0.44, 0.56, 0.38, 0.52]

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        world.setScale(zoom)
        addChild(world)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didChangeSize(_ oldSize: CGSize) {
        guard abs(oldSize.width - size.width) > 1 || abs(oldSize.height - size.height) > 1 else { return }
        rebuild()
    }

    func show(_ look: FlightLook, fireworks: Bool) {
        guard look != self.look || fireworks != showsFireworks || bird == nil else { return }
        self.look = look
        showsFireworks = fireworks
        sinceFirework = 90
        rebuild()
    }

    private func rebuild() {
        guard size.width > 50, size.height > 50 else { return }
        let birdY = bird?.position.y
        world.removeAllChildren()
        pipes = []
        backgroundColor = MapInk.edge(look.map)

        let skySize = CGSize(width: field.width, height: max(field.height * 1.25, 460))
        let map: SKScrollingNode
        if look.map == FlightLook.original {
            map = SKScrollingNode.scrollingNode("back", containerSize: skySize)
            map.scrollingSpeed = pace / 6
        } else {
            let backdrop = MapBackdrop.make(map: look.map, size: skySize)
            backdrop.worldSpeed = pace
            map = backdrop
        }
        map.anchorPoint = .zero
        // Lowered with the floor, so the horizon stays in sight.
        map.position = CGPoint(x: 0, y: -(FlightLook.floorHeight - floorShown) * 0.8)
        map.zPosition = -60
        world.addChild(map)
        self.map = map

        let ground = SKScrollingNode.scrollingNode(FlightLook.floor(look.map), containerWidth: field.width)
        ground.scrollingSpeed = pace
        ground.anchorPoint = .zero
        ground.position = CGPoint(x: 0, y: floorShown - FlightLook.floorHeight)
        ground.zPosition = 5
        world.addChild(ground)
        self.ground = ground

        let count = Int(ceil((field.width + 60) / spacing)) + 1
        for i in 0..<count {
            let top = SKSpriteNode(texture: LookTexture.crisp(FlightLook.pipeTop(look.pipes)))
            let bottom = SKSpriteNode(texture: LookTexture.crisp(FlightLook.pipeBottom(look.pipes)))
            for node in [top, bottom] {
                node.anchorPoint = .zero
                world.addChild(node)
            }
            pipes.append((top, bottom, 0))
            setGap(i, x: field.width * 0.62 + CGFloat(i) * spacing)
        }

        let bird = BirdNode.instance(look: look.bird)
        bird.position = CGPoint(x: field.width * 0.32, y: birdY ?? target(0))
        bird.setScale(1.25)
        bird.zPosition = 3
        world.addChild(bird)
        self.bird = bird
        velocity = 0
        if let trail = TrailNode.make(look.trail, in: world, speed: pace, scale: 1.15) {
            trail.position = bird.position
            trail.zPosition = 2
            world.addChild(trail)
            self.trail = trail
        } else {
            trail = nil
        }
    }

    private func target(_ i: Int) -> CGFloat {
        let sky = field.height - floorShown
        return floorShown + sky * heights[i % heights.count]
    }

    private func setGap(_ i: Int, x: CGFloat) {
        let center = target(turn)
        turn += 1
        pipes[i].gapY = center
        pipes[i].bottom.position = CGPoint(x: x, y: center - gap / 2 - FlightLook.pipeSize.height)
        pipes[i].top.position = CGPoint(x: x, y: center + gap / 2)
    }

    override func update(_ currentTime: TimeInterval) {
        guard let bird else { return }
        map?.update(currentTime)
        ground?.update(currentTime)

        for i in pipes.indices {
            pipes[i].top.position.x -= pace
            pipes[i].bottom.position.x -= pace
        }
        for i in pipes.indices where pipes[i].top.position.x < -FlightLook.pipeSize.width {
            let last = pipes.map(\.top.position.x).max() ?? field.width
            setGap(i, x: last + spacing)
        }

        // Flap whenever the bird sinks under the middle of the next gap, as a player would.
        let next = pipes.filter { $0.top.position.x + FlightLook.pipeSize.width > bird.position.x - 24 }
            .min { $0.top.position.x < $1.top.position.x }
        let aim = (next?.gapY ?? target(0)) - 18
        velocity -= 0.27
        if bird.position.y < aim, velocity < 0 {
            velocity = 4.4
            bird.run(bird.flap)
        }
        bird.position.y += velocity
        bird.zRotation = max(-0.5, min(0.5, velocity * 0.075))
        trail?.position = bird.position

        if showsFireworks {
            sinceFirework += 1
            if sinceFirework > 95 { sinceFirework = 0; burst() }
        }
    }

    private func burst() {
        let style = FireworkStyle.named(look.fireworks)
        for (dx, dy, scale, wait) in [(0.62, 0.72, 0.62, 0.0), (0.3, 0.82, 0.42, 0.25), (0.86, 0.6, 0.46, 0.45)] as [(CGFloat, CGFloat, CGFloat, Double)] {
            let color = style.colors.randomElement() ?? FireworkStyle.classic.colors[0]
            let at = CGPoint(x: field.width * dx, y: field.height * dy)
            world.run(.sequence([.wait(forDuration: wait), .run { [weak self] in
                let node = FireworksNode(innerColor: color.inner, outerColor: color.outer, scale: scale, style: style, silent: true)
                node.position = at
                node.zPosition = 4
                self?.world.addChild(node)
            }]))
        }
    }
}

struct LookPreview: View {
    let look: FlightLook
    var fireworks = false

    @State private var scene = LookPreviewScene(size: CGSize(width: 390, height: 300))
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SpriteView(scene: scene, isPaused: reduceMotion && !fireworks)
            .onAppear { scene.show(look, fireworks: fireworks) }
            .onChange(of: look) { _, new in scene.show(new, fireworks: fireworks) }
            .onChange(of: fireworks) { _, new in scene.show(look, fireworks: new) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The game's art, enlarged pixel by pixel.
struct PixelImage: View {
    let name: String
    /// White particle art takes the color of `foregroundStyle`.
    let tinted: Bool
    init(_ name: String, tinted: Bool = false) { self.name = name; self.tinted = tinted }
    var body: some View {
        Image(name).renderingMode(tinted ? .template : .original).resizable().interpolation(.none)
    }
}

/// A bird beating its wings, three frames in the game's own rhythm.
struct FlappingBird: View {
    let look: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let frames = FlightLook.birdFrames(look)
        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let step = Int(context.date.timeIntervalSinceReferenceDate / 0.2)
            PixelImage(reduceMotion ? frames[2] : frames[step % frames.count])
                .aspectRatio(FlightLook.birdSize.width / FlightLook.birdSize.height, contentMode: .fit)
        }
    }
}
