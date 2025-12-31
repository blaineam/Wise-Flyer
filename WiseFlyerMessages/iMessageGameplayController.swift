//
//  iMessageGameplayController.swift
//  WiseFlyerMessages
//
//  Gameplay controller that uses Shared AttackScene.
//  This is a thin wrapper around the shared game code.
//

import UIKit
import SwiftUI
import SpriteKit
import Combine
import AVFoundation

// MARK: - Gameplay Host Controller

/// Controller that hosts the gameplay view. Only instantiated when user expands to play.
class iMessageGameplayController: UIViewController {
    private let provider: iMessageMatchProvider
    private let onTurnComplete: (PortableAttackMatch) -> Void
    private let onClose: () -> Void
    private var viewModel: iMessageGameViewModel?

    init(provider: iMessageMatchProvider, onTurnComplete: @escaping (PortableAttackMatch) -> Void, onClose: @escaping () -> Void) {
        self.provider = provider
        self.onTurnComplete = onTurnComplete
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    /// Called when extension is dismissed - saves any unsent attempt
    func saveStateOnDismiss() {
        viewModel?.saveStateOnDismiss()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Capture onTurnComplete closure directly to avoid weak reference chain
        let turnCompleteHandler = self.onTurnComplete
        provider.onTurnComplete = { match in
            print("🔵 [Controller] onTurnComplete callback triggered")
            turnCompleteHandler(match)
        }

        // Also handle match completion (game over)
        provider.onMatchComplete = { match, winnerID in
            print("🔵 [Controller] onMatchComplete callback triggered, winner: \(winnerID)")
            turnCompleteHandler(match)
        }

        // Create viewModel here so we can access it for forfeit handling
        let vm = iMessageGameViewModel(provider: provider)
        self.viewModel = vm

        let gameView = iMessageGameView(
            viewModel: vm,
            onClose: onClose
        )

        let hostingController = UIHostingController(rootView: gameView)
        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostingController.view)

        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        hostingController.didMove(toParent: self)
    }
}

// MARK: - iMessage Game View

struct iMessageGameView: View {
    @ObservedObject var viewModel: iMessageGameViewModel
    let onClose: () -> Void

    @State private var lastSize: CGSize = .zero
    @State private var hasInitialized = false

    init(viewModel: iMessageGameViewModel, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onClose = onClose
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // SpriteKit Scene (uses shared AttackScene)
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()
                    .onAppear {
                        // Delay slightly to ensure view is fully rendered
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            guard geo.size.width > 0 && geo.size.height > 0 else {
                                print("⚠️ onAppear: Invalid geometry size, will retry on size change")
                                return
                            }
                            viewModel.scene.size = geo.size
                            lastSize = geo.size
                            viewModel.startGame()
                            hasInitialized = true
                        }
                    }
                    .onChange(of: geo.size) { oldSize, newSize in
                        if newSize != lastSize && newSize.width > 0 && newSize.height > 0 {
                            viewModel.scene.size = newSize
                            lastSize = newSize
                            // If we haven't initialized yet and now have valid size, start the game
                            if !hasInitialized {
                                print("🔵 Starting game on valid geometry change")
                                viewModel.startGame()
                                hasInitialized = true
                            }
                        }
                    }

                // ATTACK Letters Scoreboard (shared view)
                // Positioned just above the floor (ignore safe area to match game scene)
                VStack {
                    Spacer()
                    AttackScoreboardView(
                        player1Letters: viewModel.player1Letters,
                        player2Letters: viewModel.player2Letters,
                        player1Name: viewModel.player1Name,
                        player2Name: viewModel.player2Name,
                        isPlayer1: viewModel.isPlayer1,
                        scaleOverride: 1.0
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 4)
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)

                // Close button
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.white.opacity(0.6))
                }
                .position(x: 30, y: 30)

                // Get Ready overlay (shared view, with iMessage-appropriate scale)
                if !viewModel.isPlaying && !viewModel.showResult {
                    AttackGetReadyView(scoreToBeat: viewModel.scoreToBeat, scaleOverride: 1.0)
                }

                // In-game score display
                if viewModel.isPlaying && !viewModel.showResult {
                    VStack {
                        if let target = viewModel.scoreToBeat {
                            Text("BEAT: \(target)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.yellow)
                                .shadow(color: .black.opacity(0.5), radius: 2)
                                .padding(.top, 70)
                        }
                        Spacer()
                    }
                }

                // Result overlay (shared views)
                if viewModel.showResult {
                    if viewModel.isMatchOver && viewModel.youWonMatch {
                        MatchWinView(
                            result: viewModel.roundResult!,
                            onContinue: {
                                // If viewing received result, just close. Otherwise send message.
                                if viewModel.isViewingReceivedResult {
                                    onClose()
                                } else {
                                    viewModel.submitScore()
                                }
                            }
                        )
                    } else if viewModel.isMatchOver && !viewModel.youWonMatch {
                        MatchLossView(
                            result: viewModel.roundResult!,
                            onContinue: {
                                // If viewing received result, just close. Otherwise send message.
                                if viewModel.isViewingReceivedResult {
                                    onClose()
                                } else {
                                    viewModel.submitScore()
                                }
                            }
                        )
                    } else {
                        iMessageRoundResultOverlay(viewModel: viewModel)
                    }
                }
            }
        }
    }
}

// MARK: - Round Result Overlay (iMessage-specific)

struct iMessageRoundResultOverlay: View {
    @ObservedObject var viewModel: iMessageGameViewModel
    // iMessage extension always renders in iPhone-sized container, even on iPad
    private var scale: CGFloat { 1.0 }

    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
                .ignoresSafeArea()

            VStack(spacing: 20 * scale) {
                if viewModel.isWaitingForOpponent {
                    VStack(spacing: 8 * scale) {
                        Text("SCORE SET!")
                            .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                            .foregroundColor(.green)
                        Text("Waiting for opponent...")
                            .font(.system(size: 16 * scale, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))
                    }
                } else {
                    VStack(spacing: 4 * scale) {
                        Text("ROUND \(viewModel.completedRoundNumber)")
                            .font(.system(size: 14 * scale, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.6))
                            .tracking(2)

                        if viewModel.roundWasTie {
                            Text("TIE!")
                                .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                                .foregroundColor(.yellow)
                        } else if viewModel.youWonRound {
                            Text("ROUND WON!")
                                .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                                .foregroundColor(.green)
                        } else {
                            Text("ROUND LOST")
                                .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                                .foregroundColor(.red)
                        }
                    }

                    if let letter = viewModel.letterGained {
                        HStack(spacing: 4 * scale) {
                            Text(viewModel.youGotLetter ? "You get:" : "They get:")
                                .font(.system(size: 14 * scale, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.7))
                            Text(letter)
                                .font(.system(size: 20 * scale, weight: .black, design: .rounded))
                                .foregroundColor(viewModel.youGotLetter ? .red : .green)
                        }
                        .padding(.top, 4 * scale)
                    }
                }

                Text("\(viewModel.finalScore)")
                    .font(.system(size: 64 * scale, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4)

                AttackScoreboardView(
                    player1Letters: viewModel.updatedPlayer1Letters,
                    player2Letters: viewModel.updatedPlayer2Letters,
                    player1Name: viewModel.player1Name,
                    player2Name: viewModel.player2Name,
                    isPlayer1: viewModel.isPlayer1,
                    scaleOverride: 1.0
                )
                .padding(.vertical, 8 * scale)

                if viewModel.mustPlayNextRound {
                    VStack(spacing: 8 * scale) {
                        Text("You go first in Round \(viewModel.completedRoundNumber + 1)")
                            .font(.system(size: 14 * scale, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))

                        Button(action: { viewModel.playNextRound() }) {
                            Text("Play Next Round")
                                .font(.system(size: 18 * scale, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 40 * scale)
                                .padding(.vertical, 14 * scale)
                                .background(Color.green)
                                .cornerRadius(14 * scale)
                        }
                    }
                } else {
                    Button(action: { viewModel.submitScore() }) {
                        Text("Send Turn")
                            .font(.system(size: 18 * scale, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.horizontal, 40 * scale)
                            .padding(.vertical, 14 * scale)
                            .background(Color.orange)
                            .cornerRadius(14 * scale)
                    }
                }
            }
        }
    }
}

// MARK: - Game ViewModel

class iMessageGameViewModel: NSObject, ObservableObject {
    @Published var showResult = false
    @Published var finalScore = 0
    @Published var scoreToBeat: Int?
    @Published var isPlaying = false

    @Published var player1Letters: [String] = []
    @Published var player2Letters: [String] = []
    @Published var player1Name: String = "Player 1"
    @Published var player2Name: String = "Player 2"
    @Published var isPlayer1: Bool = true
    @Published var currentRoundNumber: Int = 1

    @Published var isMatchOver = false
    @Published var youWonMatch = false
    @Published var isWaitingForOpponent = false
    /// True if viewing a completed match result that was received (not just played)
    @Published var isViewingReceivedResult = false
    @Published var youWonRound = false
    @Published var roundWasTie = false
    @Published var letterGained: String? = nil
    @Published var youGotLetter = false
    @Published var completedRoundNumber: Int = 1
    @Published var updatedPlayer1Letters: [String] = []
    @Published var updatedPlayer2Letters: [String] = []
    @Published var mustPlayNextRound = false
    @Published var roundResult: AttackRoundResult? = nil

    /// Uses shared AttackScene from Shared/Scenes
    let scene: AttackScene
    private let provider: iMessageMatchProvider
    private var musicPlayer: MusicPlayer?
    private var deathSoundPlayer: AVAudioPlayer?
    private var isStartingGame = false

    private var isSceneReady = false

    init(provider: iMessageMatchProvider) {
        self.provider = provider
        self.scene = AttackScene(size: CGSize(width: 300, height: 500))
        super.init()

        self.scene.scaleMode = .resizeFill
        self.scene.sceneDelegate = self
        self.scene.attackDelegate = self
        // Force phone-scale rendering since iMessage renders in iPhone-sized container even on iPad
        self.scene.forcePhoneScale = true

        updateMatchState()
        if let round = provider.match.currentRound {
            self.scoreToBeat = round.scoreToBeat
            self.currentRoundNumber = round.roundNumber
        }
        setupAudio()
    }

    private func setupAudio() {
        // Background music
        do {
            musicPlayer = try MusicPlayer(filename: "TechyOwlFlyerMusic", type: "mp3")
        } catch {
            print("Failed to load music: \(error)")
        }

        // Death sound effect (preload for instant playback)
        if let url = Bundle.main.url(forResource: "TechyOwlFlyerEnd", withExtension: "mp3") {
            do {
                deathSoundPlayer = try AVAudioPlayer(contentsOf: url)
                deathSoundPlayer?.prepareToPlay()
            } catch {
                print("Failed to load death sound: \(error)")
            }
        }
    }

    func startMusic() { musicPlayer?.play() }
    func stopMusic() { musicPlayer?.stop() }

    private func playDeathSound() {
        deathSoundPlayer?.currentTime = 0
        deathSoundPlayer?.play()
    }

    private func updateMatchState() {
        let match = provider.match
        let localID = provider.localPlayerID
        isPlayer1 = (match.player1.playerID == localID)
        // Local player is always "YOU", opponent is always "THEM"
        player1Name = isPlayer1 ? "YOU" : "THEM"
        player2Name = isPlayer1 ? "THEM" : "YOU"
        player1Letters = match.player1.letters.map { $0.displayCharacter }
        player2Letters = match.player2?.letters.map { $0.displayCharacter } ?? []
        updatedPlayer1Letters = player1Letters
        updatedPlayer2Letters = player2Letters
    }

    func startGame() {
        // Prevent multiple concurrent starts
        guard !isStartingGame else {
            print("🔵 startGame already in progress, skipping")
            return
        }
        isStartingGame = true

        // Ensure scene has valid size before starting
        guard scene.size.width > 0 && scene.size.height > 0 else {
            print("🔵 startGame: Scene size invalid, deferring")
            isStartingGame = false
            return
        }

        isPlaying = false
        showResult = false
        isViewingReceivedResult = false
        updateMatchState()

        // Check if we have unsent results from a previous round
        // This happens when a pending attempt was restored and completed a round
        if provider.hasPendingAttempt() {
            print("🔵 startGame: Has unsent results, finding completed round to display")
            // Find the most recent completed round with our attempt
            let previousRoundNumber = provider.match.currentRoundNumber - 1
            if let previousRound = provider.match.rounds.first(where: { $0.roundNumber == previousRoundNumber }),
               previousRound.attempts.count >= 2 {
                let localID = provider.localPlayerID
                if let myAttempt = previousRound.attempts.first(where: { $0.playerID == localID }),
                   let theirAttempt = previousRound.attempts.first(where: { $0.playerID != localID }) {
                    print("🔵 startGame: Showing result for completed round \(previousRoundNumber)")
                    finalScore = myAttempt.score
                    scoreToBeat = theirAttempt.score
                    currentRoundNumber = previousRoundNumber
                    completedRoundNumber = previousRoundNumber
                    computeRoundResult(forRoundNumber: previousRoundNumber)
                    showResult = true
                    isStartingGame = false
                    return
                }
            }
        }

        // Check if this is a received completed match result
        // (match was already complete when we opened it)
        if provider.match.status == .completed {
            print("🔵 startGame: Match already completed, viewing received result")
            isViewingReceivedResult = true
        }

        guard let round = provider.match.currentRound else {
            isStartingGame = false
            return
        }
        currentRoundNumber = round.roundNumber

        let localID = provider.localPlayerID
        let localAttempt = round.attempts.first { $0.playerID == localID }
        let opponentAttempt = round.attempts.first { $0.playerID != localID }

        if round.attempts.count >= 2 {
            if let myAttempt = localAttempt, let theirAttempt = opponentAttempt {
                finalScore = myAttempt.score
                scoreToBeat = theirAttempt.score
                computeRoundResult()
                showResult = true
            }
            isStartingGame = false
            return
        }

        if localAttempt != nil {
            finalScore = localAttempt!.score
            scoreToBeat = nil
            isWaitingForOpponent = true
            showResult = true
            isStartingGame = false
            return
        }

        scoreToBeat = round.scoreToBeat

        // Get opponent's ghost replay if they played first (opponentAttempt already declared above)
        let ghostReplay = opponentAttempt?.ghostData

        // Use shared AttackScene with preloading - add small delay to ensure view is ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self else { return }
            AttackScene.preloadAssets { [weak self] in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    self.scene.setupForChallenge(seed: round.seed, opponentReplay: ghostReplay, scoreToBeat: round.scoreToBeat)
                    self.scene.startGame()
                    self.isStartingGame = false
                    self.isSceneReady = true
                }
            }
        }
    }

    func submitScore() {
        print("🔵 submitScore called, onTurnComplete set: \(provider.onTurnComplete != nil)")
        provider.sendTurn()
        print("🔵 submitScore: provider.sendTurn() returned")
    }

    /// Called when the extension is dismissed. Ensures any unsent attempt is saved.
    func saveStateOnDismiss() {
        stopMusic()

        // If still actively playing (bird alive), record current score as the attempt
        if scene.isActivelyPlaying {
            print("🔵 saveStateOnDismiss: Mid-game dismiss, recording score=\(scene.currentScore)")
            let currentScore = scene.currentScore
            let ghostData = scene.captureGhostData()
            provider.recordAttemptLocally(score: currentScore, ghostData: ghostData)
            isPlaying = false
            finalScore = currentScore
            return
        }

        // If bird already died but turn wasn't sent, make sure it's saved
        // (recordAttemptLocally already saves, but ensure it persists)
        if let round = provider.match.currentRound {
            let localAttempt = round.attempts.first { $0.playerID == provider.localPlayerID }
            if let attempt = localAttempt {
                print("🔵 saveStateOnDismiss: Ensuring unsent attempt is saved (score=\(attempt.score))")
                if let ghost = attempt.ghostData {
                    provider.savePendingAttempt(score: attempt.score, ghostData: ghost)
                }
            }
        }
    }

    private func computeRoundResult(forRoundNumber roundNum: Int? = nil) {
        let match = provider.match
        let localID = provider.localPlayerID

        let targetRound = roundNum ?? match.currentRoundNumber
        guard let round = match.rounds.first(where: { $0.roundNumber == targetRound }) else {
            print("🔴 computeRoundResult: Could not find round \(targetRound)")
            return
        }
        completedRoundNumber = round.roundNumber
        print("🔵 computeRoundResult: Processing round \(completedRoundNumber)")

        if round.attempts.count == 1 {
            isWaitingForOpponent = true
            isMatchOver = false
            mustPlayNextRound = false
            updatedPlayer1Letters = match.player1.letters.map { $0.displayCharacter }
            updatedPlayer2Letters = match.player2?.letters.map { $0.displayCharacter } ?? []

            roundResult = AttackRoundResult(
                yourScore: finalScore,
                opponentScore: 0,
                opponentName: isPlayer1 ? player2Name : player1Name,
                youWonRound: false,
                isTie: false,
                letterGained: nil,
                youGotLetter: false,
                isMatchOver: false,
                youWonMatch: false,
                isWaitingForOpponent: true
            )
            return
        }

        isWaitingForOpponent = false
        guard round.attempts.count >= 2 else { return }

        // Determine who played first using scoreToBeat - first player's score equals scoreToBeat
        // This is more reliable than array order in case of issues
        let firstAttempt = round.attempts[0]
        _ = round.attempts[1]

        // Find MY attempt and THEIR attempt by playerID
        let myAttempt = round.attempts.first { $0.playerID == localID }
        let theirAttempt = round.attempts.first { $0.playerID != localID }

        guard let myAttempt = myAttempt, let theirAttempt = theirAttempt else {
            print("🔴 computeRoundResult: Could not find both attempts!")
            return
        }

        // Determine if I played first by checking if my score matches scoreToBeat
        // OR if my attempt is attempts[0]
        let iPlayedFirst: Bool
        if let scoreToBeat = round.scoreToBeat {
            // If there's a scoreToBeat, whoever's score matches it played first
            iPlayedFirst = (myAttempt.score == scoreToBeat && theirAttempt.score != scoreToBeat)
                || (myAttempt.score == scoreToBeat && myAttempt.score == theirAttempt.score && firstAttempt.playerID == localID)
        } else {
            // Fallback to array order
            iPlayedFirst = (firstAttempt.playerID == localID)
        }

        // Second player wins if their score > first player's score (scoreToBeat)
        // Using the actual scores, not array positions
        let firstPlayerScore = round.scoreToBeat ?? firstAttempt.score
        let secondPlayerScore = iPlayedFirst ? theirAttempt.score : myAttempt.score
        let secondPlayerWon = secondPlayerScore > firstPlayerScore
        roundWasTie = (myAttempt.score == theirAttempt.score)

        print("🔵 computeRoundResult: myAttempt=\(myAttempt.score), theirAttempt=\(theirAttempt.score)")
        print("🔵 computeRoundResult: scoreToBeat=\(round.scoreToBeat ?? -1)")
        print("🔵 computeRoundResult: iPlayedFirst=\(iPlayedFirst)")
        print("🔵 computeRoundResult: secondPlayerWon=\(secondPlayerWon), roundWasTie=\(roundWasTie)")

        if iPlayedFirst {
            // I set the score, opponent tried to beat it
            youWonRound = !secondPlayerWon  // I win if they didn't beat me
            youGotLetter = secondPlayerWon  // I get letter if they beat me
            print("🔵 computeRoundResult: I played first - youWonRound=\(youWonRound)")
        } else {
            // I tried to beat their score
            youWonRound = secondPlayerWon  // I win if I beat them
            youGotLetter = !secondPlayerWon  // I get letter if I didn't beat them
            print("🔵 computeRoundResult: I played second - youWonRound=\(youWonRound)")
        }

        updatedPlayer1Letters = match.player1.letters.map { $0.displayCharacter }
        updatedPlayer2Letters = match.player2?.letters.map { $0.displayCharacter } ?? []

        let prevP1 = player1Letters.count
        let prevP2 = player2Letters.count
        if updatedPlayer1Letters.count > prevP1 {
            letterGained = updatedPlayer1Letters.last
        } else if updatedPlayer2Letters.count > prevP2 {
            letterGained = updatedPlayer2Letters.last
        } else {
            letterGained = nil
        }

        if match.status == .completed || updatedPlayer1Letters.count >= 6 || updatedPlayer2Letters.count >= 6 {
            isMatchOver = true
            mustPlayNextRound = false
            youWonMatch = isPlayer1 ? updatedPlayer2Letters.count >= 6 : updatedPlayer1Letters.count >= 6
        } else {
            isMatchOver = false
            mustPlayNextRound = youGotLetter
        }

        roundResult = AttackRoundResult(
            yourScore: myAttempt.score,
            opponentScore: theirAttempt.score,
            opponentName: isPlayer1 ? player2Name : player1Name,
            youWonRound: youWonRound,
            isTie: roundWasTie,
            letterGained: letterGained,
            youGotLetter: youGotLetter,
            isMatchOver: isMatchOver,
            youWonMatch: youWonMatch,
            isWaitingForOpponent: false
        )
    }

    func playNextRound() {
        let nextRoundNumber = completedRoundNumber + 1
        guard let nextRound = provider.match.rounds.first(where: { $0.roundNumber == nextRoundNumber }) else {
            provider.advanceToNextRound()
            playNextRound()
            return
        }

        DispatchQueue.main.async {
            self.provider.setCurrentRound(nextRoundNumber)
            self.showResult = false
            self.mustPlayNextRound = false
            self.player1Letters = self.provider.match.player1.letters.map { $0.displayCharacter }
            self.player2Letters = self.provider.match.player2?.letters.map { $0.displayCharacter } ?? []
            self.scoreToBeat = nextRound.scoreToBeat
            self.currentRoundNumber = nextRound.roundNumber
            self.scene.setupForChallenge(seed: nextRound.seed, opponentReplay: nil, scoreToBeat: nextRound.scoreToBeat)
            self.scene.startGame()
        }
    }
}

// MARK: - SceneDelegate (shared protocol)

extension iMessageGameViewModel: SceneDelegate {
    func eventStart() {
        DispatchQueue.main.async { self.isPlaying = false }
    }

    func eventPlay() {
        DispatchQueue.main.async {
            self.isPlaying = true
            self.startMusic()
        }
    }

    func eventBirdDeath() {
        DispatchQueue.main.async {
            self.stopMusic()
            self.playDeathSound()
        }
    }

    func eventGameOver(score: Int) {
        // iMessage doesn't use global leaderboard
    }

    func rankingsView() -> UIButton {
        return UIButton()
    }
}

// MARK: - AttackSceneDelegate (shared protocol)

extension iMessageGameViewModel: AttackSceneDelegate {
    func attackRoundComplete(score: Int, ghostData: GhostReplayData) {
        DispatchQueue.main.async {
            self.stopMusic()
            self.finalScore = score
            // Save round number BEFORE recordAttemptLocally, which may increment it
            let completedRound = self.provider.match.currentRoundNumber
            self.provider.recordAttemptLocally(score: score, ghostData: ghostData)
            self.computeRoundResult(forRoundNumber: completedRound)
            self.showResult = true
            self.isPlaying = false
        }
    }

    func attackScoreChanged(score: Int) {
        // Save progress after each gate - capture current ghost data
        let ghostData = scene.captureGhostData()
        provider.savePendingAttempt(score: score, ghostData: ghostData)
    }
}
