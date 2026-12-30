import SpriteKit
import UIKit

/// Renders a `RaceSession` (the shared fixed-step integrator) with the game's own art.
/// There is NO SpriteKit physics here: the scene is a pure view over sim state, stepped at
/// a fixed 60 Hz regardless of display rate, so every peer (iOS or web) sees identical
/// collisions and scores. The world is the canonical 390×844 and is scaled uniformly to fit.
final class RaceScene: SKScene {
    static let worldW: CGFloat = 390
    static let worldH: CGFloat = 844
    private let step = 1.0 / 60.0
    private let poolSize = 8

    weak var model: RaceModel?
    /// My own look. It is only ever shown here: friends see the bird in my color, and the sim knows no looks.
    var lookForNextRace: (() -> FlightLook)?
    private var look = FlightLook.classic
    private var map: MapBackdrop?
    private var trail: TrailNode?
    private var raceNumber = -1

    private let world = SKNode()
    private let pipeCrop = SKCropNode()
    private var back: [SKSpriteNode] = []
    private var floorTiles: [SKSpriteNode] = []
    private var topPipes: [SKSpriteNode] = []
    private var bottomPipes: [SKSpriteNode] = []
    private var backTileW: CGFloat = 1
    private var floorTileW: CGFloat = 1
    private var myBird: BirdNode?
    private var oppBirds: [Int: BirdNode] = [:]
    private var oppTags: [Int: SKLabelNode] = [:]
    private let scoreLabel = SKLabelNode(fontNamed: "Helvetica-Bold")
    private let countLabel = SKLabelNode(fontNamed: "Helvetica-Bold")
    private var lastTime: TimeInterval = 0
    private var acc: Double = 0
    private var pending = false
    private var tapsSeen = 0

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.31, green: 0.63, blue: 0.79, alpha: 1)
        anchorPoint = .zero
        addChild(world)
        layoutWorld()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didChangeSize(_ oldSize: CGSize) { layoutWorld() }

    /// Uniform fit of the canonical world, centred. Pipes/birds live inside the 390-wide window
    /// (an iPad sees the same field as a phone — fair); sky and floor extend to the screen edges.
    private func layoutWorld() {
        guard size.width > 0, size.height > 0 else { return }
        let s = min(size.width / Self.worldW, size.height / Self.worldH)
        world.setScale(s)
        world.position = CGPoint(x: (size.width - Self.worldW * s) / 2, y: (size.height - Self.worldH * s) / 2)
    }

    // MARK: build

    private func build(race: Int) {
        raceNumber = race
        world.removeAllChildren()
        back = []; floorTiles = []; topPipes = []; bottomPipes = []; oppBirds = [:]; oppTags = [:]
        tapsSeen = 0; acc = 0; lastTime = 0; pending = false
        if let next = lookForNextRace { look = next() }
        backgroundColor = MapInk.edge(look.map)
        map = nil; trail = nil

        // Background (scrolls at 1/6 of pipe speed like classic: 0.5 vs 3 px/frame).
        let bh = Self.worldH + 100
        let reach: CGFloat = 1600
        var x: CGFloat = -reach
        if look.map == FlightLook.original {
            let bt = SKTexture(imageNamed: "back")
            backTileW = bh * bt.size().width / max(1, bt.size().height)
            while x < reach + Self.worldW {
                let n = SKSpriteNode(texture: bt, size: CGSize(width: backTileW, height: bh))
                n.anchorPoint = .zero; n.position = CGPoint(x: x, y: 0); n.zPosition = 0
                world.addChild(n); back.append(n); x += backTileW
            }
        } else {
            let m = MapBackdrop.make(map: look.map, size: CGSize(width: Self.worldW, height: bh), reach: reach)
            world.addChild(m); map = m
        }
        // Below-floor fill for tall/narrow screens.
        let under = SKSpriteNode(color: MapInk.ground(look.map), size: CGSize(width: 2 * reach + Self.worldW, height: 1600))
        under.anchorPoint = CGPoint(x: 0, y: 1); under.position = CGPoint(x: -reach, y: CGFloat(WFSim_FLOOR_H) / 2); under.zPosition = 4
        world.addChild(under)

        // Pipes, clipped to the canonical window.
        let mask = SKSpriteNode(color: .white, size: CGSize(width: Self.worldW, height: Self.worldH + 400))
        mask.anchorPoint = CGPoint(x: 0, y: 0); mask.position = CGPoint(x: 0, y: -200)
        pipeCrop.maskNode = mask; pipeCrop.zPosition = 2
        pipeCrop.removeAllChildren(); pipeCrop.removeFromParent()
        world.addChild(pipeCrop)
        for _ in 0..<poolSize {
            let t = SKSpriteNode(texture: art(FlightLook.pipeTop(look.pipes), look.pipes)); t.anchorPoint = .zero; t.isHidden = true
            let b = SKSpriteNode(texture: art(FlightLook.pipeBottom(look.pipes), look.pipes)); b.anchorPoint = .zero; b.isHidden = true
            pipeCrop.addChild(t); pipeCrop.addChild(b); topPipes.append(t); bottomPipes.append(b)
        }

        // Floor (sim floor top = 108).
        let ft = art(FlightLook.floor(look.map), look.map)
        let fh = CGFloat(WFSim_FLOOR_H)
        floorTileW = fh * ft.size().width / max(1, ft.size().height)
        x = -reach
        while x < reach + Self.worldW {
            let n = SKSpriteNode(texture: ft, size: CGSize(width: floorTileW, height: fh))
            n.anchorPoint = .zero; n.position = CGPoint(x: x, y: 0); n.zPosition = 5
            world.addChild(n); floorTiles.append(n); x += floorTileW
        }

        // Score + countdown.
        scoreLabel.fontColor = MapInk.score(look.map)
        scoreLabel.fontSize = 64; scoreLabel.alpha = 0.9; scoreLabel.zPosition = 20
        scoreLabel.position = CGPoint(x: Self.worldW / 2, y: Self.worldH - 190); scoreLabel.text = "0"
        scoreLabel.removeFromParent(); world.addChild(scoreLabel)
        countLabel.fontSize = 110; countLabel.zPosition = 21
        countLabel.position = CGPoint(x: Self.worldW / 2, y: Self.worldH / 2 - 30); countLabel.text = ""
        countLabel.removeFromParent(); world.addChild(countLabel)

        // Birds: opponents first so mine draws on top.
        guard let model else { return }
        for p in model.lobby.peers where p.id != model.lobby.myId {
            let b = BirdNode.instance()
            let c = RaceModel.palette[model.color(forPeer: p.id)]
            b.color = SKColor(red: c.r, green: c.g, blue: c.b, alpha: 1); b.colorBlendFactor = 0.65
            b.alpha = 0.6; b.zPosition = 10; b.position = CGPoint(x: CGFloat(WFSim_BIRD_X), y: Self.worldH / 2)
            world.addChild(b); oppBirds[p.id] = b
            let tag = SKLabelNode(fontNamed: "Helvetica-Bold"); tag.fontSize = 12; tag.zPosition = 11
            tag.text = p.name; tag.fontColor = .white; tag.alpha = 0.85
            world.addChild(tag); oppTags[p.id] = tag
        }
        let me = BirdNode.instance(look: look.bird)
        me.zPosition = 12; me.position = CGPoint(x: CGFloat(WFSim_BIRD_X), y: Self.worldH / 2)
        world.addChild(me); myBird = me
        if let t = TrailNode.make(look.trail, in: world, speed: 3, scale: 1) {
            t.zPosition = 9; t.position = me.position; world.addChild(t); trail = t
        }
    }

    /// Artwork from a pack is enlarged without smoothing; the classic art stays as it was.
    private func art(_ name: String, _ id: String) -> SKTexture {
        id == FlightLook.original ? SKTexture(imageNamed: name) : LookTexture.crisp(name)
    }

    // MARK: input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { pending = true }

    // MARK: loop

    override func update(_ currentTime: TimeInterval) {
        guard let model, model.phase != .lobby, let session0 = model.session else { return }
        if raceNumber != model.raceNumber { build(race: model.raceNumber) }
        let dt = lastTime == 0 ? 0 : min(0.1, currentTime - lastTime)
        lastTime = currentTime

        let now = Date()
        if now < model.countdownEnd {
            acc = 0; pending = false
            let left = Int(ceil(model.countdownEnd.timeIntervalSince(now)))
            countLabel.text = String(left)
            render(session0, alpha: 0, hover: currentTime)
            return
        }
        countLabel.text = ""
        if model.phase == .racing {
            acc += dt
            while acc >= step {
                acc -= step
                let f = pending; pending = false
                model.tick(flap: f)
            }
        }
        guard let session = model.session else { return }
        render(session, alpha: model.phase == .racing ? CGFloat(acc / step) : 0, hover: nil)
    }

    // MARK: render

    private func render(_ r: RaceSession, alpha: CGFloat, hover: TimeInterval?) {
        let g = r.me
        let a = Double(alpha)
        let scroll = r.prevScroll + (g.scroll - r.prevScroll) * a

        // Parallax + floor scroll.
        let bOff = CGFloat(scroll / 6).truncatingRemainder(dividingBy: backTileW)
        shift(back, by: -bOff, tile: backTileW, base: -1600)
        map?.place(scroll: CGFloat(scroll))
        let fOff = CGFloat(scroll).truncatingRemainder(dividingBy: floorTileW)
        shift(floorTiles, by: -fOff, tile: floorTileW, base: -1600)

        renderPipes(g, scroll: scroll)
        scoreLabel.text = String(g.score)

        // Local bird.
        if let b = myBird {
            let y = g.started || hover == nil ? r.prevY + (g.y - r.prevY) * a : g.y + CGFloat(sin((hover ?? 0) * 4)) * 5
            b.position = CGPoint(x: CGFloat(WFSim_BIRD_X), y: CGFloat(y))
            b.zRotation = CGFloat.pi * CGFloat(g.vy) * 0.0005
            if r.myTaps.count > tapsSeen {
                tapsSeen = r.myTaps.count
                b.run(SKAction.playSoundFileNamed("flap.mp3", waitForCompletion: false))
                b.run(b.flap)
            }
            b.alpha = g.dead ? 0.85 : 1
            trail?.position = b.position
        }
        // Opponents.
        for (id, bird) in oppBirds {
            guard let o = r.opponents[id] else { bird.isHidden = true; oppTags[id]?.isHidden = true; continue }
            let y = o.prevY + (o.game.y - o.prevY) * a
            bird.position = CGPoint(x: CGFloat(WFSim_BIRD_X), y: CGFloat(y))
            bird.zRotation = CGFloat.pi * CGFloat(o.game.vy) * 0.0005
            bird.alpha = (o.game.dead || o.left) ? 0.22 : 0.6
            if let tag = oppTags[id] {
                tag.position = CGPoint(x: CGFloat(WFSim_BIRD_X), y: CGFloat(y) + 24)
                tag.alpha = bird.alpha + 0.2
                if let name = model?.lobby.peers.first(where: { $0.id == id })?.name, tag.text != name { tag.text = name }
            }
        }
    }

    private func shift(_ tiles: [SKSpriteNode], by off: CGFloat, tile: CGFloat, base: CGFloat) {
        for (i, n) in tiles.enumerated() { n.position.x = base + CGFloat(i) * tile + off }
    }

    private func renderPipes(_ g: WFSimGame, scroll: Double) {
        let pitch = g.pitch
        let cfg = g.cfg
        var i = max(0, Int(floor((scroll - cfg.width - WFSim_FIRST_PIPE_PADDING - WFSim_PIPE_W) / pitch)))
        var slot = 0
        while slot < poolSize {
            let x = cfg.width + WFSim_FIRST_PIPE_PADDING + Double(i) * pitch - scroll
            if x > cfg.width || i >= g.gaps.count { break }
            let gap = g.gaps[i]
            let t = topPipes[i % poolSize], b = bottomPipes[i % poolSize]
            t.isHidden = false; b.isHidden = false
            t.position = CGPoint(x: x, y: gap + g.gapSize)
            b.position = CGPoint(x: x, y: gap - b.size.height)
            i += 1; slot += 1
        }
        // Hide the pool entries not used this frame.
        let used = Set((0..<slot).map { (max(0, Int(floor((scroll - cfg.width - WFSim_FIRST_PIPE_PADDING - WFSim_PIPE_W) / pitch))) + $0) % poolSize })
        for k in 0..<poolSize where !used.contains(k) { topPipes[k].isHidden = true; bottomPipes[k].isHidden = true }
    }
}
