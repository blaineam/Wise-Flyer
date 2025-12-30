//
//  AttackGameView.swift
//  WiseFlyer
//
//  Main game view for Wise Flyer Attack challenge mode.
//  Wraps AttackScene with challenge-specific UI overlays.
//

import SwiftUI
import SpriteKit
import GameKit

struct AttackGameView: View {
    let match: AttackMatch
    let onDismiss: () -> Void

    @StateObject private var viewModel: AttackGameViewModel
    @State private var showCloseConfirmation = false

    init(match: AttackMatch, onDismiss: @escaping () -> Void) {
        self.match = match
        self.onDismiss = onDismiss
        self._viewModel = StateObject(wrappedValue: AttackGameViewModel(match: match))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // SpriteKit Scene
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()
                    .onAppear {
                        viewModel.updateSceneSize(geometry.size)
                        viewModel.setup()
                    }
                    .onChange(of: geometry.size) { _, newSize in
                        viewModel.updateSceneSize(newSize)
                        viewModel.setupIfNeeded()
                    }

                // Close button (top left corner - at actual top of screen, not safe area)
                VStack {
                    HStack {
                        Button(action: {
                            showCloseConfirmation = true
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .padding(.leading, 16)
                        .padding(.top, 12)

                        Spacer()
                    }
                    Spacer()
                }

                // Bottom HUD - Match Status (below floor, above bottom edge)
                VStack {
                    Spacer()

                    AttackHUDView(
                        myLetters: viewModel.myLetterCount,
                        opponentLetters: viewModel.opponentLetterCount,
                        opponentName: viewModel.opponentName,
                        scoreToBeat: viewModel.scoreToBeat
                    )
                    .padding(.bottom, geometry.safeAreaInsets.bottom > 0 ? 0 : 8)
                }

                // Get Ready overlay
                if viewModel.showGetReady {
                    AttackGetReadyView(scoreToBeat: viewModel.scoreToBeat)
                        .transition(.opacity)
                }

                // Game Over / Round Result overlay
                // For match end, use SpriteKit celebration for proper animations
                if viewModel.showMatchWinCelebration {
                    InGameMatchWinView(
                        result: viewModel.roundResult!,
                        onContinue: {
                            viewModel.handleRoundResultDismiss()
                            onDismiss()
                        }
                    )
                } else if viewModel.showMatchLossCelebration {
                    InGameMatchLossView(
                        result: viewModel.roundResult!,
                        onContinue: {
                            viewModel.handleRoundResultDismiss()
                            onDismiss()
                        }
                    )
                } else if viewModel.showRoundResult {
                    AttackRoundResultView(
                        result: viewModel.roundResult!,
                        onContinue: {
                            viewModel.handleRoundResultDismiss()
                            // Always dismiss after completing a turn
                            // The menu will reload fresh match data from GameCenter
                            onDismiss()
                        }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
        .alert("Leave Game?", isPresented: $showCloseConfirmation) {
            Button("Stay", role: .cancel) { }
            Button("Leave", role: .destructive) {
                onDismiss()
            }
            Button("Quit Match", role: .destructive) {
                viewModel.quitMatch()
                onDismiss()
            }
        } message: {
            Text("Leave to come back later, or Quit Match to forfeit.")
        }
    }
}

// MARK: - Device Scale Helper

struct DeviceScale {
    static var factor: CGFloat {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return 1.8
        } else if UIDevice.current.userInterfaceIdiom == .pad {
            return 1.5
        }
        return 1.0
    }
}

// MARK: - Attack HUD View

struct AttackHUDView: View {
    let myLetters: Int
    let opponentLetters: Int
    let opponentName: String
    let scoreToBeat: Int?

    private var scale: CGFloat { DeviceScale.factor }

    var body: some View {
        HStack {
            // My letters
            AttackLettersView(letterCount: myLetters, label: "YOU", isLocalPlayer: true)

            Spacer()

            // Score to beat (if applicable)
            if let score = scoreToBeat {
                VStack(spacing: 2 * scale) {
                    Text("BEAT")
                        .font(.system(size: 10 * scale, weight: .bold))
                        .foregroundColor(.yellow.opacity(0.8))
                    Text("\(score)")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                }
            } else {
                VStack(spacing: 2 * scale) {
                    Text("SET THE")
                        .font(.system(size: 10 * scale, weight: .bold))
                        .foregroundColor(.green.opacity(0.8))
                    Text("SCORE")
                        .font(.system(size: 20 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.green)
                }
            }

            Spacer()

            // Opponent letters
            AttackLettersView(letterCount: opponentLetters, label: opponentName.prefix(8).uppercased().description)
        }
        .padding(.horizontal, 16 * scale)
        .padding(.vertical, 12 * scale)
        .background(Color.black.opacity(0.6))
    }
}

// MARK: - Attack Get Ready View

struct AttackGetReadyView: View {
    let scoreToBeat: Int?

    private var scale: CGFloat { DeviceScale.factor }

    var body: some View {
        VStack(spacing: 20 * scale) {
            Spacer()

            if let image = UIImage(named: "get_ready") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260 * scale, height: 45 * scale)
            }

            if let score = scoreToBeat {
                VStack(spacing: 8 * scale) {
                    Text("BEAT")
                        .font(.system(size: 17 * scale, weight: .semibold))
                        .foregroundColor(.yellow)
                    Text("\(score)")
                        .font(.system(size: 64 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                        .shadow(color: .yellow.opacity(0.5), radius: 10 * scale)
                }
            }

            if let image = UIImage(named: "taptap") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 240 * scale, height: 110 * scale)
            }

            Spacer()
        }
    }
}

// MARK: - Attack Round Result View

struct AttackRoundResultView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    private var scale: CGFloat { DeviceScale.factor }

    var body: some View {
        ZStack {
            // Semi-transparent background
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture {
                    // Ignore taps on background
                }

            VStack(spacing: 24 * scale) {
                if result.isWaitingForOpponent {
                    // First player - waiting for opponent
                    Text("SCORE SET!")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.green)

                    Text("\(result.yourScore)")
                        .font(.system(size: 64 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.white)

                    Text("Waiting for \(result.opponentName) to play...")
                        .font(.system(size: 15 * scale))
                        .foregroundColor(.gray)
                        .padding(.top, 8 * scale)

                    Text("You'll get a notification when it's your turn.")
                        .font(.system(size: 12 * scale))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)

                } else {
                    // Result header
                    Text(result.isMatchOver ? "MATCH OVER" : "ROUND OVER")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.white)

                    // Scores comparison
                    HStack(spacing: 30 * scale) {
                        VStack {
                            Text("YOU")
                                .font(.system(size: 12 * scale, weight: .bold))
                                .foregroundColor(.gray)
                            Text("\(result.yourScore)")
                                .font(.system(size: 36 * scale, weight: .bold, design: .rounded))
                                .foregroundColor(result.youWonRound ? .green : .red)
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
                        }
                    }

                    // Letter gained message
                    if let letter = result.letterGained {
                        HStack {
                            Text(result.youGotLetter ? "You got:" : "\(result.opponentName) got:")
                                .font(.system(size: 17 * scale))
                                .foregroundColor(.white)
                            Text(letter)
                                .font(.system(size: 28 * scale, weight: .bold))
                                .foregroundColor(.red)
                        }
                    } else if result.isTie {
                        Text("It's a tie! No letter.")
                            .font(.system(size: 17 * scale))
                            .foregroundColor(.yellow)
                    } else if result.youWonRound {
                        Text("Nice! No letter for you.")
                            .font(.system(size: 17 * scale))
                            .foregroundColor(.green)
                    }

                    // Match result (if ended)
                    if result.isMatchOver {
                        Text(result.youWonMatch ? "YOU WIN!" : "YOU LOSE")
                            .font(.system(size: 36 * scale, weight: .black, design: .rounded))
                            .foregroundColor(result.youWonMatch ? .green : .red)
                            .padding(.top, 10 * scale)
                    }
                }

                // Continue/Done button
                Button(action: onContinue) {
                    Text(buttonTitle)
                        .font(.system(size: 17 * scale, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 200 * scale)
                        .padding(.vertical, 14 * scale)
                        .background(Color.blue)
                        .cornerRadius(12 * scale)
                }
                .padding(.top, 10 * scale)
            }
            .padding(30 * scale)
            .background(Color(red: 0.15, green: 0.15, blue: 0.2))
            .cornerRadius(20 * scale)
            .padding()
        }
    }

    private var buttonTitle: String {
        if result.isWaitingForOpponent {
            return "Done"
        } else if result.isMatchOver {
            return "Done"
        } else {
            return "Continue"
        }
    }
}

// MARK: - Round Result Model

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

// MARK: - View Model

class AttackGameViewModel: NSObject, ObservableObject, AttackSceneDelegate {
    @Published var showGetReady = false
    @Published var showRoundResult = false
    @Published var showMatchWinCelebration = false
    @Published var showMatchLossCelebration = false
    @Published var roundResult: AttackRoundResult?
    @Published var matchEnded = false
    @Published var waitingForOpponent = false

    private(set) var match: AttackMatch
    let scene: AttackScene
    private var hasSubmittedThisRound = false
    private var hasSetupScene = false

    /// Cached score to beat - set at setup time to avoid issues with stale match data
    private var cachedScoreToBeat: Int?

    var myLetterCount: Int {
        match.localPlayer()?.letterCount ?? 0
    }

    var opponentLetterCount: Int {
        match.opponentPlayer()?.letterCount ?? 0
    }

    var opponentName: String {
        match.opponentPlayer()?.displayName ?? "Opponent"
    }

    var scoreToBeat: Int? {
        cachedScoreToBeat
    }

    init(match: AttackMatch) {
        self.match = match
        self.scene = AttackScene(size: CGSize(width: 100, height: 100))
        super.init()

        scene.scaleMode = .aspectFill
        scene.sceneDelegate = self
        scene.attackDelegate = self

        // Preload assets to avoid lag on first frame
        AttackScene.preloadAssets { }
    }

    func updateSceneSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        scene.size = size
    }

    /// Called on size changes to retry setup if it failed before
    func setupIfNeeded() {
        guard !hasSetupScene else { return }
        setup()
    }

    func setup() {
        // Ensure scene has valid size before setup
        guard scene.size.width > 200, scene.size.height > 200 else {
            print("⚠️ Scene size too small, deferring setup: \(scene.size)")
            return
        }

        // Check if it's actually our turn
        let locallySubmitted = AttackMatchManager.shared.hasLocallySubmitted(
            matchID: match.matchID,
            roundNumber: match.currentRoundNumber
        )
        if !match.isLocalPlayerTurn || locallySubmitted {
            print("⚠️ Not our turn - isLocalPlayerTurn: \(match.isLocalPlayerTurn), locallySubmitted: \(locallySubmitted)")
            DispatchQueue.main.async {
                self.waitingForOpponent = true
                self.roundResult = AttackRoundResult(
                    yourScore: 0,
                    opponentScore: 0,
                    opponentName: self.opponentName,
                    youWonRound: false,
                    isTie: false,
                    letterGained: nil,
                    youGotLetter: false,
                    isMatchOver: false,
                    youWonMatch: false,
                    isWaitingForOpponent: true
                )
                self.showRoundResult = true
            }
            return
        }

        hasSetupScene = true
        print("✅ Scene setup with size: \(scene.size)")

        // Configure scene for current round
        var roundToUse: AttackRound

        if let currentRound = match.currentRound {
            roundToUse = currentRound
        } else {
            print("⚠️ No current round found - creating one")
            // Create a round if missing
            let newRound = AttackRound(
                roundNumber: 1,
                seed: SeededRandom.generateSeed(),
                attempts: [],
                scoreToBeat: nil
            )
            match.rounds.append(newRound)
            match.currentRoundNumber = 1
            roundToUse = newRound
        }

        setupWithRound(roundToUse)
    }

    private func setupWithRound(_ currentRound: AttackRound) {
        // Cache the score to beat at setup time - this won't change during gameplay
        cachedScoreToBeat = currentRound.scoreToBeat
        print("📊 Setup round \(currentRound.roundNumber) - scoreToBeat: \(cachedScoreToBeat?.description ?? "nil")")

        // Get opponent's ghost data if available
        let localPlayerID = GKLocalPlayer.local.gamePlayerID
        let opponentAttempt = currentRound.attempts.first { $0.playerID != localPlayerID }
        let opponentGhost = opponentAttempt?.ghostData

        // Debug: Log ghost data status
        print("👻 Round \(currentRound.roundNumber) attempts: \(currentRound.attempts.count)")
        for (i, attempt) in currentRound.attempts.enumerated() {
            let isLocal = attempt.playerID == localPlayerID
            let hasGhost = attempt.ghostData != nil
            let snapshotCount = attempt.ghostData?.snapshots.count ?? 0
            print("   [\(i)] player=\(isLocal ? "local" : "opponent"), score=\(attempt.score), hasGhost=\(hasGhost), snapshots=\(snapshotCount)")
        }
        print("👻 Using opponent ghost: \(opponentGhost != nil)")

        scene.setupForChallenge(
            seed: currentRound.seed,
            opponentReplay: opponentGhost,
            scoreToBeat: currentRound.scoreToBeat
        )

        scene.startGame()

        // Ensure scene is not paused after setup
        scene.isPaused = false
    }

    func quitMatch() {
        AttackMatchManager.shared.quitCurrentMatch()
    }

    func handleRoundResultDismiss() {
        showRoundResult = false
        showMatchWinCelebration = false
        showMatchLossCelebration = false
        // After completing a turn, always dismiss to menu
        // - First player: waits for opponent to play
        // - Second player: turn passes to opponent (loser goes first next round) or match ends
        // The match list will refresh when it's the player's turn again
    }

    // MARK: - SceneDelegate

    func eventStart() {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) {
                self.showGetReady = true
            }
        }
    }

    func eventPlay() {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.5)) {
                self.showGetReady = false
            }
        }
    }

    func eventBirdDeath() {
        // Round result will be shown after attackRoundComplete
    }

    func rankingsView() -> UIButton {
        return UIButton()
    }

    // MARK: - AttackSceneDelegate

    func attackRoundComplete(score: Int, ghostData: GhostReplayData) {
        // Prevent double submission
        guard !hasSubmittedThisRound else {
            print("⚠️ attackRoundComplete called twice - ignoring")
            return
        }
        hasSubmittedThisRound = true

        print("🎯 attackRoundComplete: score=\(score), cachedScoreToBeat=\(cachedScoreToBeat?.description ?? "nil")")

        // Submit the attempt
        AttackMatchManager.shared.submitRoundAttempt(score: score, ghostData: ghostData)

        // Determine round result using cached score (set at setup time)
        let opponentScore = cachedScoreToBeat ?? 0
        let youWon = score > opponentScore
        let isTie = score == opponentScore && cachedScoreToBeat != nil

        // Are we the first player this round? (no score to beat was set)
        let isFirstPlayer = cachedScoreToBeat == nil
        print("🎯 isFirstPlayer=\(isFirstPlayer), youWon=\(youWon), isTie=\(isTie)")

        // Determine letter assignment
        let letterGained: String?
        let youGotLetter: Bool
        if !isFirstPlayer {
            // We're the second player - round is complete
            if score < opponentScore {
                letterGained = AttackLetter.sequence[myLetterCount].displayCharacter
                youGotLetter = true
            } else if score > opponentScore {
                letterGained = AttackLetter.sequence[opponentLetterCount].displayCharacter
                youGotLetter = false
            } else {
                letterGained = nil
                youGotLetter = false
            }
        } else {
            // We're the first player - no letter assigned yet, waiting for opponent
            letterGained = nil
            youGotLetter = false
        }

        // Check if match ended (only possible if we're second player)
        let matchOver = !isFirstPlayer && ((myLetterCount >= 5 && youGotLetter) || (opponentLetterCount >= 5 && !youGotLetter && letterGained != nil))
        let youWonMatch = !youGotLetter && matchOver

        let result = AttackRoundResult(
            yourScore: score,
            opponentScore: opponentScore,
            opponentName: opponentName,
            youWonRound: youWon,
            isTie: isTie,
            letterGained: letterGained,
            youGotLetter: youGotLetter,
            isMatchOver: matchOver,
            youWonMatch: youWonMatch,
            isWaitingForOpponent: isFirstPlayer
        )

        DispatchQueue.main.async {
            self.roundResult = result
            self.matchEnded = matchOver
            self.waitingForOpponent = isFirstPlayer

            // For match end, show SpriteKit celebration with appropriate animation
            // - Match win: fireworks + "YOU WIN!" in green
            // - Match loss: bird dying + "YOU LOSE" in red
            // For non-match-ending results, show the regular SwiftUI modal
            if matchOver {
                if youWonMatch {
                    withAnimation(.easeIn(duration: 0.3)) {
                        self.showMatchWinCelebration = true
                    }
                } else {
                    withAnimation(.easeIn(duration: 0.3)) {
                        self.showMatchLossCelebration = true
                    }
                }
            } else {
                withAnimation(.easeIn(duration: 0.3)) {
                    self.showRoundResult = true
                }
            }
        }
    }
}

// MARK: - In-Game Match Win View (SpriteKit-based so fireworks appear in front)

struct InGameMatchWinView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    @State private var showButton = false
    private var scale: CGFloat { DeviceScale.factor }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // SpriteKit scene with fireworks and text (fireworks in front)
                SpriteView(scene: createWinScene(size: geometry.size))
                    .ignoresSafeArea()

                // Continue button at bottom (SwiftUI)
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
                    .padding(.bottom, 50 * scale)
                }
            }
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(0.8)) {
                showButton = true
            }
        }
    }

    private func createWinScene(size: CGSize) -> SKScene {
        let scene = InGameWinCelebrationScene(size: size, result: result)
        scene.scaleMode = .aspectFill
        return scene
    }
}

/// SpriteKit scene for in-game match win celebration
class InGameWinCelebrationScene: SKScene {
    private let result: AttackRoundResult
    private var bird: SKSpriteNode?

    init(size: CGSize, result: AttackRoundResult) {
        self.result = result
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)

        // Dark background
        backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.15, alpha: 1.0)

        // Add bird that will fly off
        setupBird()

        // Add text labels (low zPosition so fireworks appear in front)
        setupLabels()

        // Add fireworks (high zPosition)
        FireworksNode.createFireworksCelebration(for: .platinum, in: self)
    }

    private func setupBird() {
        // Create bird sprite using same frames as rest of app
        let birdTexture = SKTexture(imageNamed: "bird_1")
        bird = SKSpriteNode(texture: birdTexture)

        guard let bird = bird else { return }

        // Start bird on left side, below center
        bird.position = CGPoint(x: -50, y: frame.midY - 50)
        bird.zPosition = 50
        bird.setScale(1.5)
        addChild(bird)

        // Create flapping animation with all 3 frames like BirdNode
        let frame1 = SKTexture(imageNamed: "bird_1")
        let frame2 = SKTexture(imageNamed: "bird_2")
        let frame3 = SKTexture(imageNamed: "bird_3")
        let flapAnimation = SKAction.animate(with: [frame1, frame2, frame3, frame2], timePerFrame: 0.1)
        let flapForever = SKAction.repeatForever(flapAnimation)
        bird.run(flapForever, withKey: "flap")

        // Bird flies in, hovers, then flies off to the right
        let flyIn = SKAction.move(to: CGPoint(x: frame.midX - 80, y: frame.midY), duration: 0.8)
        flyIn.timingMode = .easeOut

        let hover = SKAction.sequence([
            SKAction.moveBy(x: 0, y: 15, duration: 0.4),
            SKAction.moveBy(x: 0, y: -15, duration: 0.4)
        ])
        let hoverLoop = SKAction.repeat(hover, count: 3)

        let flyOff = SKAction.move(to: CGPoint(x: frame.width + 100, y: frame.midY + 100), duration: 1.0)
        flyOff.timingMode = .easeIn

        let sequence = SKAction.sequence([flyIn, hoverLoop, flyOff])
        bird.run(sequence)
    }

    private func setupLabels() {
        // "MATCH OVER" label
        let matchOverLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        matchOverLabel.text = "MATCH OVER"
        matchOverLabel.fontSize = 24
        matchOverLabel.fontColor = UIColor.white
        matchOverLabel.position = CGPoint(x: frame.midX, y: frame.midY + 160)
        matchOverLabel.zPosition = 10
        matchOverLabel.alpha = 0
        addChild(matchOverLabel)

        // Scores comparison
        let scoresLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        scoresLabel.text = "\(result.yourScore) - \(result.opponentScore)"
        scoresLabel.fontSize = 32
        scoresLabel.fontColor = UIColor.white
        scoresLabel.position = CGPoint(x: frame.midX, y: frame.midY + 110)
        scoresLabel.zPosition = 10
        scoresLabel.alpha = 0
        addChild(scoresLabel)

        // "YOU WIN!" label with glow
        let winGlow = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        winGlow.text = "YOU WIN!"
        winGlow.fontSize = 56
        winGlow.fontColor = UIColor.green.withAlphaComponent(0.5)
        winGlow.position = CGPoint(x: frame.midX + 2, y: frame.midY + 48)
        winGlow.zPosition = 9
        winGlow.alpha = 0
        addChild(winGlow)

        let winLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        winLabel.text = "YOU WIN!"
        winLabel.fontSize = 56
        winLabel.fontColor = UIColor.green
        winLabel.position = CGPoint(x: frame.midX, y: frame.midY + 50)
        winLabel.zPosition = 10
        winLabel.alpha = 0
        addChild(winLabel)

        // vs Opponent label
        let vsLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        vsLabel.text = "vs \(result.opponentName)"
        vsLabel.fontSize = 20
        vsLabel.fontColor = UIColor.white.withAlphaComponent(0.8)
        vsLabel.position = CGPoint(x: frame.midX, y: frame.midY - 10)
        vsLabel.zPosition = 10
        vsLabel.alpha = 0
        addChild(vsLabel)

        // Letter gained info
        if let letter = result.letterGained {
            let letterLabel = SKLabelNode(fontNamed: "AvenirNext-Medium")
            letterLabel.text = "\(result.opponentName) got: \(letter)"
            letterLabel.fontSize = 18
            letterLabel.fontColor = UIColor.red
            letterLabel.position = CGPoint(x: frame.midX, y: frame.midY - 50)
            letterLabel.zPosition = 10
            letterLabel.alpha = 0
            addChild(letterLabel)

            letterLabel.run(SKAction.sequence([
                SKAction.wait(forDuration: 0.6),
                SKAction.fadeIn(withDuration: 0.3)
            ]))
        }

        // Animate labels in
        matchOverLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.2),
            SKAction.fadeIn(withDuration: 0.3)
        ]))

        scoresLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.3),
            SKAction.fadeIn(withDuration: 0.3)
        ]))

        winGlow.setScale(0.5)
        winLabel.setScale(0.5)

        let scaleUp = SKAction.scale(to: 1.0, duration: 0.4)
        scaleUp.timingMode = .easeOut

        winGlow.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.4),
            SKAction.group([SKAction.fadeIn(withDuration: 0.3), scaleUp])
        ]))

        winLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.4),
            SKAction.group([SKAction.fadeIn(withDuration: 0.3), scaleUp.copy() as! SKAction])
        ]))

        vsLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.5),
            SKAction.fadeIn(withDuration: 0.3)
        ]))
    }
}

// MARK: - In-Game Match Loss View (SpriteKit-based for bird falling animation)

struct InGameMatchLossView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    @State private var showButton = false
    private var scale: CGFloat { DeviceScale.factor }

    // Button dimensions
    private var buttonHeight: CGFloat { (17 * scale) + (14 * scale * 2) } // text + vertical padding
    private var buttonBottomPadding: CGFloat { 50 * scale }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Calculate button top position in screen coordinates
                // Account for safe area since SpriteKit scene ignores it
                let safeAreaBottom = geometry.safeAreaInsets.bottom
                let buttonTopY = safeAreaBottom + buttonBottomPadding + buttonHeight

                // SpriteKit scene with bird falling and text
                SpriteView(scene: createLossScene(size: geometry.size, buttonTopY: buttonTopY))
                    .ignoresSafeArea()

                // Continue button at bottom (SwiftUI)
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
                    .padding(.bottom, buttonBottomPadding)
                }
            }
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(1.5)) {
                showButton = true
            }
        }
    }

    private func createLossScene(size: CGSize, buttonTopY: CGFloat) -> SKScene {
        let scene = InGameLossCelebrationScene(size: size, result: result, buttonTopY: buttonTopY)
        scene.scaleMode = .aspectFill
        return scene
    }
}

/// SpriteKit scene for in-game match loss with bird falling animation
class InGameLossCelebrationScene: SKScene {
    private let result: AttackRoundResult
    private let buttonTopY: CGFloat
    private var bird: SKSpriteNode?

    init(size: CGSize, result: AttackRoundResult, buttonTopY: CGFloat) {
        self.result = result
        self.buttonTopY = buttonTopY
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)

        // Dark background with slight red tint
        backgroundColor = UIColor(red: 0.15, green: 0.05, blue: 0.05, alpha: 1.0)

        // Add bird that will fall
        setupBird()

        // Play the death sound
        run(SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false))

        // Add text labels after a delay
        run(SKAction.sequence([
            SKAction.wait(forDuration: 0.8),
            SKAction.run { [weak self] in
                self?.setupLabels()
            }
        ]))
    }

    private func setupBird() {
        // Create bird sprite using same frames as rest of app
        let birdTexture = SKTexture(imageNamed: "bird_1")
        bird = SKSpriteNode(texture: birdTexture)

        guard let bird = bird else { return }

        // Position bird in upper center
        bird.position = CGPoint(x: frame.midX, y: frame.midY + 100)
        bird.zPosition = 100
        bird.setScale(1.5)

        addChild(bird)

        // Bird lands on top of the continue button
        // buttonTopY is calculated from SwiftUI and passed in, accounting for safe areas
        let birdHalfHeight = (bird.size.height * 1.5) / 2
        let landingY = buttonTopY + birdHalfHeight

        // Animate the bird falling and crashing onto the button
        let fallDuration: TimeInterval = 0.8

        // Fall to the landing position
        let fallAction = SKAction.moveTo(y: landingY, duration: fallDuration)
        fallAction.timingMode = .easeIn

        // Spin while falling
        let spinAction = SKAction.rotate(byAngle: .pi * 3, duration: fallDuration)
        spinAction.timingMode = .easeIn

        // After landing, lay flat (upside down, like crashed)
        let layFlat = SKAction.rotate(toAngle: .pi, duration: 0.15)
        layFlat.timingMode = .easeOut

        // Small squish effect on impact
        let squish = SKAction.sequence([
            SKAction.scaleY(to: 1.2, duration: 0.05),
            SKAction.scaleY(to: 1.5, duration: 0.1)
        ])

        // Run fall + spin together, then lay flat + squish
        let fallSequence = SKAction.sequence([
            SKAction.group([fallAction, spinAction]),
            SKAction.group([layFlat, squish])
        ])

        bird.run(fallSequence)
    }

    private func setupLabels() {
        // "MATCH OVER" label
        let matchOverLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        matchOverLabel.text = "MATCH OVER"
        matchOverLabel.fontSize = 24
        matchOverLabel.fontColor = UIColor.white
        matchOverLabel.position = CGPoint(x: frame.midX, y: frame.midY + 160)
        matchOverLabel.zPosition = 10
        matchOverLabel.alpha = 0
        addChild(matchOverLabel)

        // Scores comparison
        let scoresLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        scoresLabel.text = "\(result.yourScore) - \(result.opponentScore)"
        scoresLabel.fontSize = 32
        scoresLabel.fontColor = UIColor.white
        scoresLabel.position = CGPoint(x: frame.midX, y: frame.midY + 110)
        scoresLabel.zPosition = 10
        scoresLabel.alpha = 0
        addChild(scoresLabel)

        // "YOU LOSE" label with glow (red)
        let loseGlow = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        loseGlow.text = "YOU LOSE"
        loseGlow.fontSize = 56
        loseGlow.fontColor = UIColor.red.withAlphaComponent(0.5)
        loseGlow.position = CGPoint(x: frame.midX + 2, y: frame.midY + 48)
        loseGlow.zPosition = 9
        loseGlow.alpha = 0
        addChild(loseGlow)

        let loseLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        loseLabel.text = "YOU LOSE"
        loseLabel.fontSize = 56
        loseLabel.fontColor = UIColor.red
        loseLabel.position = CGPoint(x: frame.midX, y: frame.midY + 50)
        loseLabel.zPosition = 10
        loseLabel.alpha = 0
        addChild(loseLabel)

        // vs Opponent label
        let vsLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        vsLabel.text = "vs \(result.opponentName)"
        vsLabel.fontSize = 20
        vsLabel.fontColor = UIColor.white.withAlphaComponent(0.8)
        vsLabel.position = CGPoint(x: frame.midX, y: frame.midY - 10)
        vsLabel.zPosition = 10
        vsLabel.alpha = 0
        addChild(vsLabel)

        // Letter gained info (you got the final letter)
        if let letter = result.letterGained, result.youGotLetter {
            let letterLabel = SKLabelNode(fontNamed: "AvenirNext-Medium")
            letterLabel.text = "You got: \(letter) - ATTACK complete!"
            letterLabel.fontSize = 18
            letterLabel.fontColor = UIColor.red
            letterLabel.position = CGPoint(x: frame.midX, y: frame.midY - 50)
            letterLabel.zPosition = 10
            letterLabel.alpha = 0
            addChild(letterLabel)

            letterLabel.run(SKAction.sequence([
                SKAction.wait(forDuration: 0.4),
                SKAction.fadeIn(withDuration: 0.3)
            ]))
        }

        // Animate labels in
        matchOverLabel.run(SKAction.fadeIn(withDuration: 0.3))

        scoresLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.1),
            SKAction.fadeIn(withDuration: 0.3)
        ]))

        loseGlow.setScale(0.5)
        loseLabel.setScale(0.5)

        let scaleUp = SKAction.scale(to: 1.0, duration: 0.4)
        scaleUp.timingMode = .easeOut

        loseGlow.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.2),
            SKAction.group([SKAction.fadeIn(withDuration: 0.3), scaleUp])
        ]))

        loseLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.2),
            SKAction.group([SKAction.fadeIn(withDuration: 0.3), scaleUp.copy() as! SKAction])
        ]))

        vsLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.3),
            SKAction.fadeIn(withDuration: 0.3)
        ]))
    }
}

// MARK: - Previews

#Preview("Loss Screen") {
    InGameMatchLossView(
        result: AttackRoundResult(
            yourScore: 3,
            opponentScore: 7,
            opponentName: "TestOpponent",
            youWonRound: false,
            isTie: false,
            letterGained: "K",
            youGotLetter: true,
            isMatchOver: true,
            youWonMatch: false,
            isWaitingForOpponent: false
        ),
        onContinue: {
            print("Continue tapped")
        }
    )
}

#Preview("Win Screen") {
    InGameMatchWinView(
        result: AttackRoundResult(
            yourScore: 10,
            opponentScore: 5,
            opponentName: "TestOpponent",
            youWonRound: true,
            isTie: false,
            letterGained: "K",
            youGotLetter: false,
            isMatchOver: true,
            youWonMatch: true,
            isWaitingForOpponent: false
        ),
        onContinue: {
            print("Continue tapped")
        }
    )
}
