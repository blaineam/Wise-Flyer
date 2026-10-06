//
//  AttackCelebrationViews.swift
//  Shared
//
//  Win and loss celebration views for Attack mode.
//

import SwiftUI
import SpriteKit

// MARK: - Round Result Model

/// Result data for displaying round/match results
struct AttackRoundResult {
    let yourScore: Int
    let opponentScore: Int
    let opponentName: String
    let youWonRound: Bool
    let isTie: Bool
    let letterGained: String?
    let youGotLetter: Bool
    let isMatchOver: Bool
    let youWonMatch: Bool
    let isWaitingForOpponent: Bool
}

// MARK: - Get Ready View

struct AttackGetReadyView: View {
    let scoreToBeat: Int?
    var scaleOverride: CGFloat? = nil

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { scaleOverride ?? (hSizeClass == .regular ? DeviceScale.factor : 1.0) }

    var body: some View {
        VStack(spacing: 16 * scale) {
            Spacer()

            // Get Ready image - reduced size
            if let image = UIImage(named: "get_ready") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200 * scale, height: 35 * scale)
            } else {
                Text("GET READY!")
                    .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                    .foregroundColor(.white)
            }

            // Score info - more compact
            if let score = scoreToBeat {
                VStack(spacing: 4 * scale) {
                    Text("BEAT")
                        .font(.system(size: 14 * scale, weight: .semibold))
                        .foregroundColor(.yellow)
                    Text("\(score)")
                        .font(.system(size: 48 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                        .shadow(color: .yellow.opacity(0.5), radius: 8 * scale)
                        .accessibilityIdentifier("attackGetReady.beat")
                }
            } else {
                VStack(spacing: 4 * scale) {
                    Text("YOU GO FIRST!")
                        .font(.system(size: 18 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.green)
                        .accessibilityIdentifier("attackGetReady.goFirst")
                    Text("Set a score to beat")
                        .font(.system(size: 12 * scale, weight: .semibold, design: .rounded))
                        .foregroundColor(.green.opacity(0.8))
                }
            }

            // Tap tap image - reduced size
            if let image = UIImage(named: "taptap") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180 * scale, height: 82 * scale)
            } else {
                HStack(spacing: 6 * scale) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 18 * scale))
                    Text("TAP TO FLY")
                        .font(.system(size: 14 * scale, weight: .bold, design: .rounded))
                }
                .foregroundColor(.orange)
            }

            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("attackGetReady.view")
    }
}

// MARK: - Round Result View

struct AttackRoundResultView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        ZStack {
            // Semi-transparent background
            Color.black.opacity(0.7)
                .ignoresSafeArea()

            VStack(spacing: 24 * scale) {
                if result.isWaitingForOpponent {
                    // First player - waiting for opponent
                    Text("SCORE SET!")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.green)
                        .accessibilityIdentifier("attackResult.scoreSet")

                    Text("\(result.yourScore)")
                        .font(.system(size: 64 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .accessibilityIdentifier("attackResult.yourScore")

                    Text("Waiting for \(result.opponentName) to play...")
                        .font(.system(size: 15 * scale))
                        .foregroundColor(.gray)
                        .padding(.top, 8 * scale)
                        .accessibilityIdentifier("attackResult.waiting")

                } else {
                    // Result header
                    Text(result.isMatchOver ? String(localized: "MATCH OVER") : String(localized: "ROUND OVER"))
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .accessibilityIdentifier("attackResult.header")

                    // Scores comparison
                    HStack(spacing: 30 * scale) {
                        VStack {
                            Text("YOU")
                                .font(.system(size: 12 * scale, weight: .bold))
                                .foregroundColor(.gray)
                            Text("\(result.yourScore)")
                                .font(.system(size: 36 * scale, weight: .bold, design: .rounded))
                                .foregroundColor(result.youWonRound ? .green : .red)
                                .accessibilityIdentifier("attackResult.yourScore")
                        }

                        Text("vs")
                            .font(.system(size: 22 * scale))
                            .foregroundColor(.gray)

                        VStack {
                            Text(result.opponentName.prefix(8).uppercased())
                                .font(.system(size: 12 * scale, weight: .bold))
                                .foregroundColor(.gray)
                            Text("\(result.opponentScore)")
                                .font(.system(size: 36 * scale, weight: .bold, design: .rounded))
                                .foregroundColor(result.youWonRound ? .red : .green)
                                .accessibilityIdentifier("attackResult.opponentScore")
                        }
                    }

                    // Letter gained message
                    if let letter = result.letterGained {
                        HStack {
                            Text(result.youGotLetter ? String(localized: "You got:") : String(localized: "\(result.opponentName) got:"))
                                .font(.system(size: 17 * scale))
                                .foregroundColor(.white)
                                .accessibilityIdentifier("attackResult.letterOwner")
                            Text(letter)
                                .font(.system(size: 28 * scale, weight: .bold))
                                .foregroundColor(.red)
                                .accessibilityIdentifier("attackResult.letter")
                        }
                    } else if result.isTie {
                        Text("It's a tie! No letter.")
                            .font(.system(size: 17 * scale))
                            .foregroundColor(.yellow)
                            .accessibilityIdentifier("attackResult.tie")
                    }

                    // Match result (if ended)
                    if result.isMatchOver {
                        Text(result.youWonMatch ? String(localized: "YOU WIN!") : String(localized: "YOU LOSE"))
                            .font(.system(size: 36 * scale, weight: .black, design: .rounded))
                            .foregroundColor(result.youWonMatch ? .green : .red)
                            .padding(.top, 10 * scale)
                    }
                }

                // Continue/Done button
                Button(action: onContinue) {
                    Text(result.isMatchOver ? String(localized: "Done") : (result.isWaitingForOpponent ? String(localized: "Done") : String(localized: "Continue")))
                        .font(.system(size: 17 * scale, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 200 * scale)
                        .padding(.vertical, 14 * scale)
                        .background(Color.blue)
                        .cornerRadius(12 * scale)
                }
                .accessibilityIdentifier("attackResult.continue")
                .padding(.top, 10 * scale)
            }
            .padding(30 * scale)
            .background(Color(red: 0.15, green: 0.15, blue: 0.2))
            .cornerRadius(20 * scale)
            .padding()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("attackResult.view")
    }
}

// MARK: - Match Win View

struct MatchWinView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    @State private var showButton = false
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SpriteView(scene: WinCelebrationScene(
                    size: geometry.size,
                    result: result
                ))
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    Button(action: onContinue) {
                        Text("Continue")
                            .font(.system(size: 17 * scale, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(width: 200 * scale)
                            .padding(.vertical, 14 * scale)
                            .background(Color.blue)
                            .cornerRadius(12 * scale)
                    }
                    .opacity(showButton ? 1.0 : 0)
                    .accessibilityIdentifier("matchWin.continue")
                    .padding(.bottom, 50 * scale)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matchWin.view")
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(0.8)) {
                showButton = true
            }
        }
    }
}

// MARK: - Match Loss View

struct MatchLossView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    @State private var showButton = false
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        GeometryReader { geometry in
            let buttonHeight: CGFloat = (17 * scale) + (14 * scale * 2)
            let buttonBottomPadding: CGFloat = 50 * scale
            let safeAreaBottom = geometry.safeAreaInsets.bottom
            let buttonTopY = safeAreaBottom + buttonBottomPadding + buttonHeight

            ZStack {
                SpriteView(scene: LossCelebrationScene(
                    size: geometry.size,
                    result: result,
                    buttonTopY: buttonTopY
                ))
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    Button(action: onContinue) {
                        Text("Continue")
                            .font(.system(size: 17 * scale, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(width: 200 * scale)
                            .padding(.vertical, 14 * scale)
                            .background(Color.blue)
                            .cornerRadius(12 * scale)
                    }
                    .opacity(showButton ? 1.0 : 0)
                    .accessibilityIdentifier("matchLoss.continue")
                    .padding(.bottom, buttonBottomPadding)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matchLoss.view")
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(1.5)) {
                showButton = true
            }
        }
    }
}

// MARK: - Win Celebration Scene

class WinCelebrationScene: SKScene {
    private let result: AttackRoundResult
    private var bird: SKSpriteNode?

    init(size: CGSize, result: AttackRoundResult) {
        self.result = result
        super.init(size: size)
        scaleMode = .aspectFill
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.15, alpha: 1.0)
        setupBird()
        setupLabels()
        FireworksNode.createFireworksCelebration(for: .platinum, in: self)
    }

    private func setupBird() {
        let bird = SKSpriteNode(texture: SKTexture(imageNamed: "bird_1"))
        bird.position = CGPoint(x: -50, y: frame.midY - 50)
        bird.zPosition = 50
        bird.setScale(1.5)
        addChild(bird)
        self.bird = bird

        let frames = [SKTexture(imageNamed: "bird_1"), SKTexture(imageNamed: "bird_2"), SKTexture(imageNamed: "bird_3")]
        bird.run(SKAction.repeatForever(SKAction.animate(with: frames + [frames[1]], timePerFrame: 0.1)))

        let flyIn = SKAction.move(to: CGPoint(x: frame.midX - 80, y: frame.midY), duration: 0.8)
        flyIn.timingMode = .easeOut
        let hover = SKAction.sequence([SKAction.moveBy(x: 0, y: 15, duration: 0.4), SKAction.moveBy(x: 0, y: -15, duration: 0.4)])
        let flyOff = SKAction.move(to: CGPoint(x: frame.width + 100, y: frame.midY + 100), duration: 1.0)
        bird.run(SKAction.sequence([flyIn, SKAction.repeat(hover, count: 3), flyOff]))
    }

    private func setupLabels() {
        addLabel("MATCH OVER", fontSize: 24, y: frame.midY + 160, delay: 0.2)
        addLabel("\(result.yourScore) - \(result.opponentScore)", fontSize: 32, y: frame.midY + 110, delay: 0.3)

        let winLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        winLabel.text = String(localized: "YOU WIN!")
        winLabel.fontSize = 56
        winLabel.fontColor = .green
        winLabel.position = CGPoint(x: frame.midX, y: frame.midY + 50)
        winLabel.zPosition = 10
        winLabel.alpha = 0
        winLabel.setScale(0.5)
        addChild(winLabel)
        winLabel.run(SKAction.sequence([SKAction.wait(forDuration: 0.4), SKAction.group([SKAction.fadeIn(withDuration: 0.3), SKAction.scale(to: 1.0, duration: 0.4)])]))

        addLabel("vs \(result.opponentName)", fontSize: 20, y: frame.midY - 10, delay: 0.5, alpha: 0.8)

        if let letter = result.letterGained {
            addLabel("\(result.opponentName) got: \(letter)", fontSize: 18, y: frame.midY - 50, delay: 0.6, color: .red)
        }
    }

    private func addLabel(_ text: String, fontSize: CGFloat, y: CGFloat, delay: Double, alpha: CGFloat = 1.0, color: UIColor = .white) {
        let label = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = color.withAlphaComponent(alpha)
        label.position = CGPoint(x: frame.midX, y: y)
        label.zPosition = 10
        label.alpha = 0
        addChild(label)
        label.run(SKAction.sequence([SKAction.wait(forDuration: delay), SKAction.fadeIn(withDuration: 0.3)]))
    }
}

// MARK: - Loss Celebration Scene

class LossCelebrationScene: SKScene {
    private let result: AttackRoundResult
    private let buttonTopY: CGFloat
    private var bird: SKSpriteNode?

    init(size: CGSize, result: AttackRoundResult, buttonTopY: CGFloat) {
        self.result = result
        self.buttonTopY = buttonTopY
        super.init(size: size)
        scaleMode = .aspectFill
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.15, green: 0.05, blue: 0.05, alpha: 1.0)
        setupBird()
        if Bundle.main.url(forResource: "TechyOwlFlyerEnd", withExtension: "mp3") != nil {
            run(SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false))
        }
        run(SKAction.sequence([SKAction.wait(forDuration: 0.8), SKAction.run { [weak self] in self?.setupLabels() }]))
    }

    private func setupBird() {
        let bird = SKSpriteNode(texture: SKTexture(imageNamed: "bird_1"))
        bird.position = CGPoint(x: frame.midX, y: frame.midY + 100)
        bird.zPosition = 100
        bird.setScale(1.5)
        addChild(bird)
        self.bird = bird

        let landingY = buttonTopY + (bird.size.height * 1.5) / 2
        let fall = SKAction.moveTo(y: landingY, duration: 0.8)
        fall.timingMode = .easeIn
        let spin = SKAction.rotate(byAngle: .pi * 3, duration: 0.8)
        let layFlat = SKAction.rotate(toAngle: .pi, duration: 0.15)
        bird.run(SKAction.sequence([SKAction.group([fall, spin]), layFlat]))
    }

    private func setupLabels() {
        addLabel("MATCH OVER", fontSize: 24, y: frame.midY + 160, delay: 0)
        addLabel("\(result.yourScore) - \(result.opponentScore)", fontSize: 32, y: frame.midY + 110, delay: 0.1)

        let loseLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        loseLabel.text = String(localized: "YOU LOSE")
        loseLabel.fontSize = 56
        loseLabel.fontColor = .red
        loseLabel.position = CGPoint(x: frame.midX, y: frame.midY + 50)
        loseLabel.zPosition = 10
        loseLabel.alpha = 0
        loseLabel.setScale(0.5)
        addChild(loseLabel)
        loseLabel.run(SKAction.sequence([SKAction.wait(forDuration: 0.2), SKAction.group([SKAction.fadeIn(withDuration: 0.3), SKAction.scale(to: 1.0, duration: 0.4)])]))

        addLabel("vs \(result.opponentName)", fontSize: 20, y: frame.midY - 10, delay: 0.3, alpha: 0.8)

        if let letter = result.letterGained, result.youGotLetter {
            addLabel("You got: \(letter) - ATTACK!", fontSize: 18, y: frame.midY - 50, delay: 0.4, color: .red)
        }
    }

    private func addLabel(_ text: String, fontSize: CGFloat, y: CGFloat, delay: Double, alpha: CGFloat = 1.0, color: UIColor = .white) {
        let label = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = color.withAlphaComponent(alpha)
        label.position = CGPoint(x: frame.midX, y: y)
        label.zPosition = 10
        label.alpha = 0
        addChild(label)
        label.run(SKAction.sequence([SKAction.wait(forDuration: delay), SKAction.fadeIn(withDuration: 0.3)]))
    }
}
