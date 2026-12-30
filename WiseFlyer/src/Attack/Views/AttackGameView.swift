//
//  AttackGameView.swift
//  WiseFlyer
//
//  Main game view for Wise Flyer Attack challenge mode.
//  Wraps shared AttackScene with platform-specific UI overlays.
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
                // SpriteKit Scene (uses shared AttackScene)
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.allowsDirectInteraction)
                    .accessibilityIdentifier("attackGame.canvas")
                    .onAppear {
                        viewModel.updateSceneSize(geometry.size)
                        viewModel.setup()
                    }
                    .onChange(of: geometry.size) { _, newSize in
                        viewModel.updateSceneSize(newSize)
                        viewModel.setupIfNeeded()
                    }

                // Close button (top left corner)
                VStack {
                    HStack {
                        Button(action: {
                            showCloseConfirmation = true
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .accessibilityIdentifier("attackGame.closeButton")
                        .padding(.leading, 16)
                        .padding(.top, 12)

                        Spacer()
                    }
                    Spacer()
                }

                // Bottom HUD - Match Status (uses shared view)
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

                // Get Ready overlay (uses shared view)
                if viewModel.showGetReady {
                    AttackGetReadyView(scoreToBeat: viewModel.scoreToBeat)
                        .transition(.opacity)
                }

                // Game Over / Round Result overlay (uses shared views)
                if viewModel.showMatchWinCelebration {
                    MatchWinView(
                        result: viewModel.roundResult!,
                        onContinue: {
                            viewModel.handleRoundResultDismiss()
                            onDismiss()
                        }
                    )
                } else if viewModel.showMatchLossCelebration {
                    MatchLossView(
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
        // Your own look, on your own screen. The pipes stand where the match's seed puts them for both players.
        if !ScreenshotMode.isActive { scene.lookForNextRound = { Hangar.shared.nextLook() } }

        // Preload assets to avoid lag on first frame
        AttackScene.preloadAssets { }
    }

    func updateSceneSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        scene.size = size
    }

    func setupIfNeeded() {
        guard !hasSetupScene else { return }
        setup()
    }

    func setup() {
        guard scene.size.width > 200, scene.size.height > 200 else {
            #if DEBUG
            print("⚠️ Scene size too small, deferring setup: \(scene.size)")
            #endif
            return
        }

        // Check if it's actually our turn
        let locallySubmitted = AttackMatchManager.shared.hasLocallySubmitted(
            matchID: match.matchID,
            roundNumber: match.currentRoundNumber
        )
        if !match.isLocalPlayerTurn || locallySubmitted {
            #if DEBUG
            print("⚠️ Not our turn - isLocalPlayerTurn: \(match.isLocalPlayerTurn), locallySubmitted: \(locallySubmitted)")
            #endif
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
        #if DEBUG
        print("✅ Scene setup with size: \(scene.size)")
        #endif

        var roundToUse: AttackRound

        if let currentRound = match.currentRound {
            roundToUse = currentRound
        } else {
            #if DEBUG
            print("⚠️ No current round found - creating one")
            #endif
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
        cachedScoreToBeat = currentRound.scoreToBeat
        #if DEBUG
        print("📊 Setup round \(currentRound.roundNumber) - scoreToBeat: \(cachedScoreToBeat?.description ?? "nil")")
        #endif

        let localPlayerID = GKLocalPlayer.local.gamePlayerID
        let opponentAttempt = currentRound.attempts.first { $0.playerID != localPlayerID }
        let opponentGhost = opponentAttempt?.ghostData

        #if DEBUG
        print("👻 Round \(currentRound.roundNumber) attempts: \(currentRound.attempts.count)")
        print("👻 Using opponent ghost: \(opponentGhost != nil)")
        #endif

        scene.setupForChallenge(
            seed: currentRound.seed,
            opponentReplay: opponentGhost,
            scoreToBeat: currentRound.scoreToBeat
        )

        scene.startGame()
        scene.isPaused = false
    }

    func quitMatch() {
        AttackMatchManager.shared.quitCurrentMatch()
    }

    func handleRoundResultDismiss() {
        showRoundResult = false
        showMatchWinCelebration = false
        showMatchLossCelebration = false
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

    func eventGameOver(score: Int) {
        // Attack mode doesn't use global leaderboard
    }

    func rankingsView() -> UIButton {
        return UIButton()
    }

    // MARK: - AttackSceneDelegate

    func attackRoundComplete(score crashScore: Int, ghostData: GhostReplayData) {
        // DEBUG UI tests can stand in a score (a crash always scores 0, which
        // can never beat or tie a fixture). nil in Release.
        let score = UITestMode.forcedRoundScore ?? crashScore
        guard !hasSubmittedThisRound else {
            #if DEBUG
            print("⚠️ attackRoundComplete called twice - ignoring")
            #endif
            return
        }
        hasSubmittedThisRound = true

        #if DEBUG
        print("🎯 attackRoundComplete: score=\(score), cachedScoreToBeat=\(cachedScoreToBeat?.description ?? "nil")")
        #endif

        AttackMatchManager.shared.submitRoundAttempt(score: score, ghostData: ghostData)

        let opponentScore = cachedScoreToBeat ?? 0
        let youWon = score > opponentScore
        let isTie = score == opponentScore && cachedScoreToBeat != nil
        let isFirstPlayer = cachedScoreToBeat == nil

        #if DEBUG
        print("🎯 isFirstPlayer=\(isFirstPlayer), youWon=\(youWon), isTie=\(isTie)")
        #endif

        let letterGained: String?
        let youGotLetter: Bool
        if !isFirstPlayer {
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
            letterGained = nil
            youGotLetter = false
        }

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

    func attackScoreChanged(score: Int) {
        // Not used in main app - only needed for iMessage extension progress saving
    }
}
