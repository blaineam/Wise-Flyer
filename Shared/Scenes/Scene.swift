//
//  Scene.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import Foundation
import SpriteKit

class Scene : SKScene, SKPhysicsContactDelegate {

    var BACK_SCROLLING_SPEED: CGFloat = 0.5
    var FLOOR_SCROLLING_SPEED: CGFloat = 3.0
    var VERTICAL_GAP_SIZE: CGFloat = 200
    var FIRST_OBSTACLE_PADDING: CGFloat = 100
    var OBSTACLE_MIN_HEIGHT: CGFloat = 150
    var OBSTACLE_INTERVAL_SPACE: CGFloat = 130
    var deviceScale: CGFloat = 1.0
    //let OBSTACLE_MIN_HEIGHT: CGFloat = 100
    //let OBSTACLE_INTERVAL_SPACE: CGFloat = 175
    
    var birdDeath = false;

    var floor: SKScrollingNode?
    var back: SKScrollingNode?
    var scoreLabel: SKLabelNode = SKLabelNode(fontNamed: "Helvetica-Bold");
    var bird: BirdNode?
    var nbObstacles: Int = 0;
    
    var topPipes: [SKSpriteNode] = [];
    var bottomPipes: [SKSpriteNode] = [];
    
    var score: Int = 0;

    var lastScoreTime: Double = 0.0;
    var sceneDelegate: SceneDelegate?
    var activeFireworks: [FireworksNode] = []
    var lastGapY: CGFloat? = nil  // Track last gap position for smooth variance

    /// Optional seeded random generator for deterministic pipe generation (Attack mode)
    var seededRandom: SeededRandom? = nil
    
    /// What this round looks like. Set by `lookForNextRound` as a round starts.
    var look = FlightLook.classic
    /// Asked at the start of every round, so shuffled maps change from round to
    /// round. nil keeps `look` (the iMessage game stays classic).
    var lookForNextRound: (() -> FlightLook)?
    private var trail: TrailNode?

    /// The level a round is held at, asked each time a level is reached. nil
    /// (the default, and always so in Attack, races and iMessage): no limit.
    var levelLimit: (() -> Int?)?
    /// Where a round stands with the level limit.
    enum Hold: Equatable {
        case none
        /// The limit is reached; the round stops once the bird is clear of the pipes.
        case approaching
        /// Stopped in mid-air.
        case held
        /// Unlocked: the next tap flies on.
        case ready
    }
    private(set) var hold: Hold = .none

    /// Set to true before startGame() to force iPhone-scale rendering (for iMessage extension on iPad)
    var forcePhoneScale: Bool = false

    /// Rects, in the SKView's own (UIKit, origin top-left) coordinates, that the
    /// SwiftUI HUD owns — the ATTACK and info buttons.
    ///
    /// The SKView is a real UIView sitting under the SwiftUI overlay, so it is
    /// handed `touchesBegan` on touch-DOWN for *every* tap, including the ones
    /// that land on a button drawn above it. That is what broke the info
    /// button: the touch started the game, `showGetReady` flipped false, the
    /// HUD was torn out of the hierarchy mid-press, and the button's action
    /// never ran on touch-up. Declining these rects here is the fix — SwiftUI
    /// still gets the tap, SpriteKit no longer double-handles it.
    ///
    /// Kept empty whenever the HUD is hidden, so an in-flight game never has a
    /// dead corner where a flap should be.
    var hudExclusionRects: [CGRect] = []

    /// True when this touch belongs to the SwiftUI HUD rather than the game.
    func touchIsReservedForHUD(_ touches: Set<UITouch>) -> Bool {
        guard !hudExclusionRects.isEmpty, let view = self.view, let touch = touches.first else {
            return false
        }
        let point = touch.location(in: view)
        return hudExclusionRects.contains { $0.contains(point) }
    }

    required override init(size: CGSize) {
        super.init(size: size);

        // Determine device scale (2x for big scenes, 3x for Mac).
        // Keyed off the SCENE size, not the device idiom — an iPad window
        // resized small on iPadOS 26 needs the iPhone-tuned 1x scale, and
        // idiom would stay "pad". This can be overridden by setting
        // forcePhoneScale = true before startGame().
        if ProcessInfo.processInfo.isiOSAppOnMac {
            deviceScale = 3.0
        } else if min(size.width, size.height) >= 700 {
            deviceScale = 2.0
        } else {
            deviceScale = 1.0
        }

        // Horizontal spacing will be calculated dynamically based on bird physics and vertical offset range
        // This is set in createObstacles() after we know the gap positioning constraints

        // Scale scrolling speeds for device
        BACK_SCROLLING_SPEED = 0.5 * deviceScale
        FLOOR_SCROLLING_SPEED = 3.0 * deviceScale
        FIRST_OBSTACLE_PADDING = 100

        self.physicsWorld.contactDelegate = self;
        // Don't auto-start - let SwiftUI control when to start
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }
    
    func startGame() {
        // Validate scene has proper size before starting
        guard self.frame.height > 100, self.frame.width > 100 else {
            #if DEBUG
            print("⚠️ Scene startGame called with invalid frame: \(self.frame.size)")
            #endif
            return
        }

        if let next = lookForNextRound { look = next() }
        hold = .none
        physicsWorld.speed = 1

        // Set background color to match the sky - prevents gray showing on rubber-band scroll
        self.backgroundColor = MapInk.edge(look.map)

        // Override device scale if forced to phone scale (for iMessage on iPad)
        if forcePhoneScale && deviceScale != 1.0 {
            deviceScale = 1.0
            BACK_SCROLLING_SPEED = 0.5 * deviceScale
            FLOOR_SCROLLING_SPEED = 3.0 * deviceScale
            #if DEBUG
            print("📱 Forcing phone scale for iMessage container")
            #endif
        }

        self.birdDeath = false;

        // Stop all active fireworks immediately
        for firework in activeFireworks {
            firework.stopImmediately()
        }
        activeFireworks.removeAll()

        // Reset gap tracking for new game
        lastGapY = nil

        self.removeAllChildren();

        self.createBackground();
        self.createFloor();
        self.createScore();
        self.createObstacles();
        self.createBird();
        self.createTrail();

        self.floor!.zPosition = self.bird!.zPosition + 1;
        if(self.sceneDelegate != nil) {
            self.sceneDelegate!.eventStart();
        }
    }
    
    func createBackground() {
        // Extend background above visible area to handle iMessage sheet rubber-banding
        // The extra padding ensures no gap shows when the view temporarily shifts
        let topPadding: CGFloat = 100
        let extendedSize = CGSize(width: self.frame.size.width, height: self.frame.size.height + topPadding)

        if look.map == FlightLook.original {
            self.back = SKScrollingNode.scrollingNode("back", containerSize: extendedSize);
        } else {
            let map = MapBackdrop.make(map: look.map, size: extendedSize)
            map.worldSpeed = FLOOR_SCROLLING_SPEED
            self.back = map
        }
        self.back!.scrollingSpeed = BACK_SCROLLING_SPEED;
        self.back!.anchorPoint = CGPoint.zero;
        // Background positioned at origin - the extra height extends above the visible frame
        self.back!.position = CGPoint.zero
        self.back!.physicsBody = SKPhysicsBody(edgeLoopFrom: self.frame);
        self.back!.physicsBody!.categoryBitMask = Constants.BACK_BIT_MASK;
        self.back!.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK;
        self.addChild(self.back!);
    }
    
    func createScore() {
        self.score = 0;
        self.scoreLabel.text = "0";

        // Adjust font size and position based on orientation
        let isLandscape = self.frame.width > self.frame.height
        if isLandscape {
            self.scoreLabel.fontSize = min(300, self.frame.height * 0.3)
            self.scoreLabel.position = CGPoint(x: self.frame.midX, y: self.frame.midY - 50)
        } else {
            self.scoreLabel.fontSize = 400
            self.scoreLabel.position = CGPoint(x: self.frame.midX, y: self.frame.midY - 150)
        }

        self.scoreLabel.alpha = 0.2;
        self.scoreLabel.fontColor = MapInk.score(look.map)

        // Remove from parent first if already added (prevents crash on restart)
        self.scoreLabel.removeFromParent()
        self.scoreLabel.isHidden = false
        self.addChild(self.scoreLabel);
    }
    
    func createFloor() {
        self.floor = SKScrollingNode.scrollingNode(FlightLook.floor(look.map), containerWidth: self.frame.size.width) as SKScrollingNode;
        self.floor!.scrollingSpeed = FLOOR_SCROLLING_SPEED;
        self.floor!.anchorPoint = CGPoint.zero;
        self.floor!.name = "floor";
        self.floor!.physicsBody = SKPhysicsBody(edgeLoopFrom: self.floor!.frame);
        self.floor!.physicsBody!.categoryBitMask = Constants.FLOOR_BIT_MASK;
        self.floor!.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK;
        self.addChild(floor!);
    }
    
    func calculateOptimalPipeSpacing() -> CGFloat {
        // Bird dimensions
        let baseBirdHeight: CGFloat = 18.0
        let scaledBirdHeight = baseBirdHeight * deviceScale

        // Gap configuration (must match place() function)
        let gapSize = scaledBirdHeight * 9.0  // Same as in place()
        let minPipeHeight = scaledBirdHeight * 1.5  // Same as in place()

        // Calculate playable space and maximum vertical offset
        let floorHeight = self.floor?.frame.size.height ?? 0

        // Maximum vertical offset = full range where gap can be positioned
        // Gap can be positioned from (floor + minPipe) to (top - gap - minPipe)
        let minGapY = floorHeight + minPipeHeight
        let maxGapY = self.frame.size.height - gapSize - minPipeHeight
        let maxVerticalOffset = maxGapY - minGapY

        // Guard against invalid/negative offset (scene too small or not initialized)
        guard maxVerticalOffset > 0 else {
            #if DEBUG
            print("⚠️ Scene too small for pipe calculation - using minimum spacing")
            print("   Frame size: \(self.frame.size)")
            print("   maxGapY: \(maxGapY), minGapY: \(minGapY)")
            #endif
            return 100 * deviceScale
        }

        // Simplified formula: spacing should be proportional to the max vertical offset
        // 0.25:1 ratio gives ~3 pipe sets visible on iPhone Pro Max (430pt width)
        // This makes gameplay more challenging and engaging
        let spacingRatio: CGFloat = 0.25  // Tighter spacing for 3 visible pipes
        let baseSpacing = maxVerticalOffset * spacingRatio

        // Ensure minimum spacing for visual clarity (tighter minimum for challenge)
        let minimumSpacing: CGFloat = 100 * deviceScale

        let finalSpacing = max(baseSpacing, minimumSpacing)

        #if DEBUG
        print("📏 Pipe Spacing Calculation:")
        print("   Max vertical offset: \(maxVerticalOffset)")
        print("   Base spacing (0.25:1 ratio): \(baseSpacing)")
        print("   Final spacing: \(finalSpacing)")
        print("   Device scale: \(deviceScale)")
        #endif

        return finalSpacing
    }

    func createBird() {
        self.bird = BirdNode.instance(look: look.bird);

        // Scale bird size for iPad
        if deviceScale > 1.0 {
            self.bird!.setScale(deviceScale)
        }

        // Adjust bird position based on orientation
        let isLandscape = self.frame.width > self.frame.height
        let xPos: CGFloat = isLandscape ? self.frame.width * 0.15 : (100 * deviceScale)
        self.bird!.position = CGPoint(x: xPos, y: self.frame.midY);
        self.bird!.name = "bird";
        self.addChild(bird!);
    }

    private func createTrail() {
        trail = TrailNode.make(look.trail, in: self, speed: FLOOR_SCROLLING_SPEED, scale: deviceScale)
        if let trail, let bird {
            trail.position = bird.position
            addChild(trail)
        }
    }

    /// A pipe from the chosen set. Every set is drawn to the same rectangle.
    private func pipe(_ imageNamed: String) -> SKSpriteNode {
        let node = SKSpriteNode(imageNamed: imageNamed)
        if look.pipes != FlightLook.original { node.texture?.filteringMode = .nearest }
        return node
    }
    
    func createObstacles() {
        // Calculate optimal spacing based on bird physics and vertical offset range
        OBSTACLE_INTERVAL_SPACE = calculateOptimalPipeSpacing()

        self.nbObstacles = Int(ceil(Double(self.frame.size.width)/Double(OBSTACLE_INTERVAL_SPACE)));
        var lastBlockPos:CGFloat = 0.0;
        self.bottomPipes = [];
        self.topPipes = [];
        for i in 0 ..< self.nbObstacles {
            let topPipe = pipe(FlightLook.pipeTop(look.pipes));
            topPipe.anchorPoint = CGPoint.zero;
            // Scale pipes for iPad
            if deviceScale > 1.0 {
                topPipe.setScale(deviceScale)
            }
            self.addChild(topPipe);
            self.topPipes.append(topPipe);

            let bottomPipe = pipe(FlightLook.pipeBottom(look.pipes));
            bottomPipe.anchorPoint = CGPoint.zero;
            // Scale pipes for iPad
            if deviceScale > 1.0 {
                bottomPipe.setScale(deviceScale)
            }
            self.addChild(bottomPipe);
            self.bottomPipes.append(bottomPipe);

            if(i==0) {
                place(bottomPipe, topPipe: topPipe, xPos: self.frame.size.width + FIRST_OBSTACLE_PADDING);
            } else {
                place(bottomPipe, topPipe: topPipe, xPos: lastBlockPos + bottomPipe.frame.size.width +
                    OBSTACLE_INTERVAL_SPACE);
            }
            lastBlockPos = topPipe.position.x;
        }
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A tap on the ATTACK / info buttons is not a flap and not a restart.
        if touchIsReservedForHUD(touches) { return }
        switch hold {
        case .none, .approaching: break
        case .held: return
        case .ready: flyOn(); return
        }
        if(self.birdDeath) {
            self.startGame();
        } else {
            guard let bird = self.bird, let sceneDelegate = self.sceneDelegate else { return }
            bird.startPlaying();
            sceneDelegate.eventPlay();
            bird.bounce();
        }
    }
    
    override func update(_ currentTime: TimeInterval) {
        // Guard against update being called before scene is fully initialized
        guard let back = self.back,
              let floor = self.floor,
              let bird = self.bird else {
            return
        }

        // Held in mid-air: the world stands still, the bird keeps flapping.
        if hold == .held || hold == .ready { return }

        if(!self.birdDeath) {
            back.update(currentTime);
            floor.update(currentTime);
            bird.update(currentTime);
            self.updateObstacles(currentTime);
            self.updateScore(currentTime);
            trail?.position = bird.position
            if hold == .approaching && isClearOfPipes { holdAtLimit() }
        }
    }

    // MARK: - The level limit

    /// Room on both sides of the bird, so a round that is carried on starts fair.
    private var isClearOfPipes: Bool {
        guard let bird else { return false }
        let half = FlightLook.birdSize.width / 2 * deviceScale
        return !topPipes.contains { $0.frame.maxX > bird.position.x - half && $0.frame.minX < bird.position.x + half }
    }

    private func holdAtLimit() {
        hold = .held
        physicsWorld.speed = 0
        // The level limit card says the level. The big number behind it would
        // otherwise be found in front of the card's buttons on iPad.
        scoreLabel.isHidden = true
        if let bird { bird.run(bird.flapForever, withKey: "flapForever") }
        sceneDelegate?.eventLevelLimit(score: score)
    }

    /// The limit is gone (endless levels were just bought): the next tap flies on.
    func armResume() {
        guard hold == .held else { return }
        hold = .ready
        scoreLabel.isHidden = false
    }

    private func flyOn() {
        hold = .none
        physicsWorld.speed = 1
        bird?.removeAction(forKey: "flapForever")
        sceneDelegate?.eventPlay()
        bird?.bounce()
    }

    /// Ends a held round here, as a finished flight and not as a crash.
    func landAtLimit() {
        guard hold == .held || hold == .ready, !birdDeath else { return }
        hold = .none
        birdDeath = true
        scoreLabel.isHidden = false
        FireworksNode.createFireworksCelebration(for: MedalTier.fromScore(score), in: self)
        sceneDelegate?.eventBirdDeath()
        sceneDelegate?.eventGameOver(score: score)
    }

    /// UI tests and screenshots: a round already held at `level`.
    func stageAtLimit(_ level: Int) {
        stageScreenshotGameplay()
        score = level
        scoreLabel.text = String(level)
        bird?.startPlaying()
        holdAtLimit()
    }
    
    func updateObstacles(_ currentTime: TimeInterval) {
        if(self.bird!.physicsBody == nil) {
            return;
        }
        
        for i in 0 ..< self.nbObstacles {
            let topPipe = self.topPipes[i];
            let bottomPipe = self.bottomPipes[i];
            
            if(topPipe.frame.origin.x < -topPipe.size.width) {
                let mostRightPipe = self.topPipes[(i+(self.nbObstacles-1))%self.nbObstacles];
                place(bottomPipe, topPipe: topPipe, xPos: mostRightPipe.frame.origin.x + topPipe.frame.size.width + OBSTACLE_INTERVAL_SPACE);
            }
            
            topPipe.position = CGPoint(x: topPipe.frame.origin.x - FLOOR_SCROLLING_SPEED, y: topPipe.frame.origin.y);
            bottomPipe.position = CGPoint(x: bottomPipe.frame.origin.x - FLOOR_SCROLLING_SPEED, y: bottomPipe.frame.origin.y);
        }
    }
    
    func place(_ bottomPipe: SKSpriteNode, topPipe: SKSpriteNode, xPos: CGFloat) {
        // Get bird dimensions (accounting for scale on iPad)
        let baseBirdHeight: CGFloat = 18.0  // Bird physics body height
        let scaledBirdHeight = baseBirdHeight * deviceScale

        // Gap should be 9x bird height for balanced gameplay
        VERTICAL_GAP_SIZE = scaledBirdHeight * 9.0

        // Minimum visible pipe height on each end = 1.5 bird height
        OBSTACLE_MIN_HEIGHT = scaledBirdHeight * 1.5

        // Calculate available playable space (accounting for floor at bottom)
        let floorHeight = self.floor!.frame.size.height
        let playableHeight = self.frame.size.height - floorHeight

        // Calculate the range where the gap can be positioned
        // The gap start position (top of bottom pipe) can range from:
        // - Minimum: floor top + min pipe height (ensures bottom pipe is visible above floor)
        // - Maximum: screen top - gap - min pipe height (ensures top pipe is visible)
        let minGapStartY = floorHeight + OBSTACLE_MIN_HEIGHT
        let maxGapStartY = self.frame.size.height - VERTICAL_GAP_SIZE - OBSTACLE_MIN_HEIGHT

        // Ensure we have enough space for the gap to vary
        // Required: min pipe + gap + min pipe must fit in playable height
        let requiredSpace = OBSTACLE_MIN_HEIGHT + VERTICAL_GAP_SIZE + OBSTACLE_MIN_HEIGHT
        guard playableHeight >= requiredSpace else {
            // Screen too small for current gap size, use fallback positioning
            let centerY = floorHeight + (playableHeight / 2)
            let gapStartY = centerY - (VERTICAL_GAP_SIZE / 2)
            let bottomPosY = gapStartY - bottomPipe.frame.size.height

            bottomPipe.position = CGPoint(x: xPos, y: bottomPosY)
            bottomPipe.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(x: 0, y: 0, width: bottomPipe.frame.size.width, height: bottomPipe.frame.size.height))
            bottomPipe.physicsBody!.categoryBitMask = Constants.BLOCK_BIT_MASK
            bottomPipe.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK

            topPipe.position = CGPoint(x: xPos, y: gapStartY + VERTICAL_GAP_SIZE)
            topPipe.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(x: 0, y: 0, width: topPipe.frame.size.width, height: topPipe.frame.size.height))
            topPipe.physicsBody!.categoryBitMask = Constants.BLOCK_BIT_MASK
            topPipe.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK

            // Store gap position even in fallback case
            lastGapY = gapStartY
            return
        }

        // Calculate gap position with limited variance from previous pipe
        // For Attack mode, use NORMALIZED random values (0-1) for cross-device consistency
        let gapStartY: CGFloat
        let fullGapRange = maxGapStartY - minGapStartY

        if let previousGapY = lastGapY {
            // Convert previous position to normalized ratio (0-1 within valid range)
            let previousRatio = (previousGapY - minGapStartY) / fullGapRange

            // Asymmetric variance as a RATIO of the full range
            // This ensures consistent behavior across different screen sizes
            let upVarianceRatio: CGFloat = 0.25     // Can move up 25% of range
            let downVarianceRatio: CGFloat = 0.35   // Can move down 35% of range

            // Calculate constrained range in normalized space
            let constrainedMinRatio = max(0, previousRatio - downVarianceRatio)
            let constrainedMaxRatio = min(1, previousRatio + upVarianceRatio)
            let constrainedRatioRange = constrainedMaxRatio - constrainedMinRatio

            if constrainedRatioRange > 0 {
                let randomRatio: CGFloat
                if let seeded = seededRandom {
                    // Use seeded random for deterministic generation (Attack mode)
                    // Generate normalized value 0-1, then scale to constrained range
                    randomRatio = constrainedMinRatio + seeded.nextCGFloat(min: 0, max: 1) * constrainedRatioRange
                } else {
                    // Use standard random for normal gameplay
                    randomRatio = constrainedMinRatio + CGFloat(Math().randomFloatBetween(0, max: 1)) * constrainedRatioRange
                }
                gapStartY = minGapStartY + randomRatio * fullGapRange
            } else {
                // If no range available, use previous position
                gapStartY = previousGapY
            }
        } else {
            // First pipe - use full range with normalized random
            let randomRatio: CGFloat
            if let seeded = seededRandom {
                // Use seeded random for deterministic generation (Attack mode)
                randomRatio = seeded.nextCGFloat(min: 0, max: 1)
            } else {
                // Use standard random for normal gameplay
                randomRatio = CGFloat(Math().randomFloatBetween(0, max: 1))
            }
            gapStartY = minGapStartY + randomRatio * fullGapRange
        }

        // Store this gap position for next pipe
        lastGapY = gapStartY

        // Position bottom pipe so its top edge is at gapStartY
        // Bottom pipe extends down from gapStartY to below the screen
        let bottomPosY = gapStartY - bottomPipe.frame.size.height

        bottomPipe.position = CGPoint(x: xPos, y: bottomPosY)
        bottomPipe.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(x: 0, y: 0, width: bottomPipe.frame.size.width, height: bottomPipe.frame.size.height))
        bottomPipe.physicsBody!.categoryBitMask = Constants.BLOCK_BIT_MASK
        bottomPipe.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK

        // Position top pipe starting at gap end
        topPipe.position = CGPoint(x: xPos, y: gapStartY + VERTICAL_GAP_SIZE)
        topPipe.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(x: 0, y: 0, width: topPipe.frame.size.width, height: topPipe.frame.size.height))
        topPipe.physicsBody!.categoryBitMask = Constants.BLOCK_BIT_MASK
        topPipe.physicsBody!.contactTestBitMask = Constants.BIRD_BIT_MASK
    }
    
    func updateScore(_ currentTime: TimeInterval) {
        for i in 0 ..< self.nbObstacles {
            let topPipe = self.topPipes[i];
            let topPipePosition = topPipe.frame.origin.x + topPipe.frame.size.width/2;
            let birdPosition = self.bird!.position.x + self.bird!.frame.size.width/2;
            //print(Double(currentTime))
            if(topPipePosition < birdPosition && (Double(currentTime) - self.lastScoreTime) > 1.0) {
                self.score += 1;
                self.lastScoreTime = currentTime
                run(SKAction.playSoundFileNamed("TechyOwlFlyerPassthough.mp3", waitForCompletion: false))
                self.scoreLabel.text = NSString(format: "%lu", self.score) as String;
                if hold == .none, let limit = levelLimit?(), score >= limit { hold = .approaching }
                if(self.score>=10) {
                    let isLandscape = self.frame.width > self.frame.height
                    if isLandscape {
                        self.scoreLabel.fontSize = min(220, self.frame.height * 0.22)
                        self.scoreLabel.position = CGPoint(x: self.frame.midX, y: self.frame.midY - 50)
                    } else {
                        self.scoreLabel.fontSize = 280
                        self.scoreLabel.position = CGPoint(x: self.frame.midX, y: self.frame.midY - 150)
                    }
                }
            }
        }
    }
    
    /// Stages a deterministic, mid-flight scene for App Store screenshot
    /// capture (the `-WiseFlyerScreenshotScene gameplay` launch route).
    /// Pipes come from a fixed seed and are re-placed across the visible
    /// width with the owl hovering in the first gap. The bird never gets a
    /// physics body, so updateObstacles() exits early and nothing scrolls or
    /// collides — the staged layout holds still for the screenshot. Display
    /// only: no Game Center, score persistence, or real player data.
    func stageScreenshotGameplay() {
        startGame()

        // Re-place the pipes across the visible width at fixed, mid-screen
        // gap heights (fractions of the valid gap range — same constraint
        // math as place()), so the layout is identical on every run and
        // looks like active play on any screen geometry.
        let floorHeight = self.floor?.frame.size.height ?? 0
        let scaledBirdHeight = 18.0 * deviceScale
        let gap = scaledBirdHeight * 9.0
        let minPipe = scaledBirdHeight * 1.5
        let minGapY = floorHeight + minPipe
        let range = max(0, self.frame.size.height - gap - minPipe - minGapY)
        let fractions: [CGFloat] = [0.55, 0.35, 0.65, 0.45, 0.5, 0.4]

        var xPos = self.frame.size.width * 0.38
        var firstGapY: CGFloat? = nil
        for i in 0 ..< nbObstacles {
            let gapStartY = minGapY + range * fractions[i % fractions.count]
            let bottomPipe = bottomPipes[i]
            let topPipe = topPipes[i]
            bottomPipe.position = CGPoint(x: xPos, y: gapStartY - bottomPipe.frame.size.height)
            topPipe.position = CGPoint(x: xPos, y: gapStartY + gap)
            if firstGapY == nil { firstGapY = gapStartY }
            xPos += bottomPipe.frame.size.width + OBSTACLE_INTERVAL_SPACE
        }

        // Owl mid-flight, lined up with the first gap. All pipes sit to the
        // owl's right, so updateScore() never fires (score stays as staged).
        if let gapY = firstGapY {
            self.bird?.position = CGPoint(x: self.frame.size.width * 0.22,
                                          y: gapY + gap / 2)
        }

        // A respectable mid-run score (label only).
        self.score = 9
        self.scoreLabel.text = "9"
    }

    func didBegin(_ contact: SKPhysicsContact) {
        if(!self.birdDeath) {
            self.birdDeath = true;
            run(SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false))

            #if DEBUG
            print("🎮 Bird died with score: \(self.score)")
            #endif

            // Determine medal tier based on current score
            let medal = MedalTier.fromScore(self.score)
            #if DEBUG
            print("🏅 Medal earned: \(medal) for score \(self.score)")
            #endif

            // Trigger medal-appropriate fireworks celebration for any bracketed medal
            FireworksNode.createFireworksCelebration(for: medal, in: self)

            if let delegate = self.sceneDelegate {
                delegate.eventBirdDeath()
                delegate.eventGameOver(score: self.score)
            }
        }
    }
}


