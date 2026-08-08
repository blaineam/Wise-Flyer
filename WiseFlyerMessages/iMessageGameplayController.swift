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

// MARK: - Notification Names
extension Notification.Name {
    static let gameplayStarted = Notification.Name("gameplayStarted")
    static let gameplayEnded = Notification.Name("gameplayEnded")
}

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

    /// Returns true if the game is actively being played (bird alive, not on result screen)
    var isActivelyPlaying: Bool {
        guard let vm = viewModel else { return false }
        return vm.isPlaying && !vm.showResult && vm.scene.isActivelyPlaying
    }

    /// Called when gameplay actually starts (bird starts flying)
    @objc private func handleGameplayStarted() {
        #if DEBUG
        print("🔵 [Controller] handleGameplayStarted - disabling sheet gestures")
        #endif
        // Find the MessagesViewController and disable sheet gestures
        if let messagesVC = findMessagesViewController() {
            messagesVC.disableSheetGestures()
        } else {
            #if DEBUG
            print("🔴 [Controller] Could not find MessagesViewController!")
            #endif
        }
    }

    /// Called when gameplay ends (bird died, result shown)
    @objc private func handleGameplayEnded() {
        #if DEBUG
        print("🔵 [Controller] handleGameplayEnded - re-enabling sheet gestures")
        #endif
        // Re-enable sheet gestures
        if let messagesVC = findMessagesViewController() {
            messagesVC.enableSheetGestures()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func findMessagesViewController() -> MessagesViewController? {
        var responder: UIResponder? = self
        while let r = responder {
            if let messagesVC = r as? MessagesViewController {
                return messagesVC
            }
            responder = r.next
        }
        return nil
    }

    /// Called when extension is dismissed - saves any unsent attempt
    func saveStateOnDismiss() {
        viewModel?.saveStateOnDismiss()
    }

    /// Called when user presses X to abandon - don't save state
    func abandonAttempt() {
        viewModel?.abandonAttempt()
    }

    /// Pause the scene to reduce GPU load during transitions
    func pauseScene() {
        viewModel?.pauseForTransition()
    }

    /// Resume the scene and rendering after transitions
    func resumeScene() {
        #if DEBUG
        print("🔵 resumeScene called")
        #endif
        viewModel?.resumeRendering()
    }

    /// Restart the scene if it's in a broken state after collapse
    func restartSceneIfNeeded() {
        #if DEBUG
        print("🔵 restartSceneIfNeeded called")
        #endif
        viewModel?.restartIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Observe gameplay notifications to disable/enable sheet gestures
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleGameplayStarted),
            name: .gameplayStarted,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleGameplayEnded),
            name: .gameplayEnded,
            object: nil
        )

        // Capture onTurnComplete closure directly to avoid weak reference chain
        let turnCompleteHandler = self.onTurnComplete
        provider.onTurnComplete = { match in
            #if DEBUG
            print("🔵 [Controller] onTurnComplete callback triggered")
            #endif
            turnCompleteHandler(match)
        }

        // Also handle match completion (game over)
        provider.onMatchComplete = { match, winnerID in
            #if DEBUG
            print("🔵 [Controller] onMatchComplete callback triggered, winner: \(winnerID)")
            #endif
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
                // Use Apple's standard SpriteView
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()

                // Invisible view to handle onAppear/onChange
                Color.clear
                    .ignoresSafeArea()
                    .onAppear {
                        // Delay slightly to ensure view is fully rendered
                        // Strong capture, matching the enclosing SwiftUI closure:
                        // this is a struct View that already holds viewModel, so
                        // the weak capture never weakened anything and Swift 6
                        // rejects the contradiction. 50ms retain, at most.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            guard geo.size.width > 0 && geo.size.height > 0 else {
                                #if DEBUG
                                print("⚠️ onAppear: Invalid geometry size, will retry on size change")
                                #endif
                                return
                            }
                            viewModel.scene.size = geo.size
                            lastSize = geo.size
                            viewModel.startGame()
                            hasInitialized = true
                        }
                    }
                    .onChange(of: geo.size) { oldSize, newSize in
                        // Only update size if significantly different (avoid micro-changes during swipes)
                        let widthDiff = abs(newSize.width - lastSize.width)
                        let heightDiff = abs(newSize.height - lastSize.height)
                        let significantChange = widthDiff > 20 || heightDiff > 20

                        if significantChange && newSize.width > 0 && newSize.height > 0 {
                            viewModel.scene.size = newSize
                            lastSize = newSize
                            // If we haven't initialized yet and now have valid size, start the game
                            if !hasInitialized {
                                #if DEBUG
                                print("🔵 Starting game on valid geometry change")
                                #endif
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
                            Text(viewModel.youGotLetter ? String(localized: "You get:") : String(localized: "They get:"))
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
    @Published var isScenePaused = false

    @Published var player1Letters: [String] = []
    @Published var player2Letters: [String] = []
    @Published var player1Name: String = String(localized: "Player 1")
    @Published var player2Name: String = String(localized: "Player 2")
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

    /// Track current score for saving on dismiss (avoid expensive saves during gameplay)
    private var pendingSaveScore: Int?
    private var saveWorkItem: DispatchWorkItem?
    private var startGameWorkItem: DispatchWorkItem?

    /// Track if we've already submitted this turn (to prevent saving after send)
    private var hasSubmittedTurn = false

    /// Track if user abandoned the attempt by pressing X (don't save state)
    private var isAbandoningAttempt = false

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
            #if DEBUG
            print("Failed to load music: \(error)")
            #endif
        }

        // Death sound effect (preload for instant playback)
        if let url = Bundle.main.url(forResource: "TechyOwlFlyerEnd", withExtension: "mp3") {
            do {
                deathSoundPlayer = try AVAudioPlayer(contentsOf: url)
                deathSoundPlayer?.prepareToPlay()
            } catch {
                #if DEBUG
                print("Failed to load death sound: \(error)")
                #endif
            }
        }
    }

    func startMusic() { musicPlayer?.play() }
    func stopMusic() { musicPlayer?.stop() }

    /// Pause scene for transitions
    func pauseForTransition() {
        #if DEBUG
        print("🔵 pauseForTransition called")
        #endif
        isScenePaused = true
        scene.isPaused = true
        markInterrupted()
        startGameWorkItem?.cancel()
        startGameWorkItem = nil
    }

    /// Resume scene after transitions complete
    func resumeRendering() {
        #if DEBUG
        print("🔵 resumeRendering called")
        #endif
        isScenePaused = false
        scene.isPaused = false
    }

    /// Track if scene was interrupted by collapse
    private var wasInterrupted = false

    /// Mark as interrupted when pausing
    func markInterrupted() {
        wasInterrupted = true
    }

    /// Restart scene if it was interrupted by a collapse
    func restartIfNeeded() {
        #if DEBUG
        print("🔵 restartIfNeeded called - wasInterrupted: \(wasInterrupted), isPlaying: \(isPlaying)")
        #endif

        // Always unpause
        isScenePaused = false
        scene.isPaused = false

        // If scene was interrupted mid-game, restart it
        if wasInterrupted && !showResult {
            #if DEBUG
            print("🔵 Scene was interrupted, restarting")
            #endif
            wasInterrupted = false
            isStartingGame = false  // Reset flag to allow startGame
            startGame()
            startMusic()
        } else {
            wasInterrupted = false
        }
    }

    private func playDeathSound() {
        deathSoundPlayer?.currentTime = 0
        deathSoundPlayer?.play()
    }

    private func updateMatchState() {
        let match = provider.match
        let localID = provider.localPlayerID
        isPlayer1 = (match.player1.playerID == localID)
        // Local player is always "YOU", opponent is always "THEM"
        player1Name = isPlayer1 ? String(localized: "YOU") : String(localized: "THEM")
        player2Name = isPlayer1 ? String(localized: "THEM") : String(localized: "YOU")
        player1Letters = match.player1.letters.map { $0.displayCharacter }
        player2Letters = match.player2?.letters.map { $0.displayCharacter } ?? []
        updatedPlayer1Letters = player1Letters
        updatedPlayer2Letters = player2Letters
    }

    func startGame() {
        // Prevent multiple concurrent starts
        guard !isStartingGame else {
            #if DEBUG
            print("🔵 startGame already in progress, skipping")
            #endif
            return
        }
        isStartingGame = true

        // Ensure scene has valid size before starting
        guard scene.size.width > 0 && scene.size.height > 0 else {
            #if DEBUG
            print("🔵 startGame: Scene size invalid, deferring")
            #endif
            isStartingGame = false
            return
        }

        isPlaying = false
        showResult = false
        isViewingReceivedResult = false
        hasSubmittedTurn = false  // Reset for new game
        isAbandoningAttempt = false  // Reset for new game
        updateMatchState()

        // Check if we have unsent results that need to be sent
        if provider.hasPendingAttempt() {
            #if DEBUG
            print("🔵 startGame: Has unsent results")
            #endif
            let localID = provider.localPlayerID

            // First, check if the CURRENT round has our unsent attempt
            // This is the case when player played round N and needs to send it
            if let currentRound = provider.match.currentRound,
               let myAttempt = currentRound.attempts.first(where: { $0.playerID == localID }),
               currentRound.attempts.count == 1 {
                // Current round has only our attempt - show it with "Send Turn"
                #if DEBUG
                print("🔵 startGame: Current round \(currentRound.roundNumber) has our unsent attempt (score=\(myAttempt.score))")
                #endif
                finalScore = myAttempt.score
                scoreToBeat = nil  // We played first in this round
                currentRoundNumber = currentRound.roundNumber
                completedRoundNumber = currentRound.roundNumber
                isWaitingForOpponent = true  // This shows "Send Turn" for first player
                showResult = true
                isStartingGame = false
                return
            }

            // Otherwise, check for a completed previous round
            // This handles consecutive turns where player lost and played next round
            let previousRoundNumber = provider.match.currentRoundNumber - 1
            if let previousRound = provider.match.rounds.first(where: { $0.roundNumber == previousRoundNumber }),
               previousRound.attempts.count >= 2 {
                if let myAttempt = previousRound.attempts.first(where: { $0.playerID == localID }),
                   let theirAttempt = previousRound.attempts.first(where: { $0.playerID != localID }) {
                    #if DEBUG
                    print("🔵 startGame: Showing result for completed round \(previousRoundNumber)")
                    #endif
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
        // BUT if we have pending match results to send, we're NOT just viewing - we need to send!
        if provider.match.status == .completed {
            if provider.hasPendingMatchResult() {
                #if DEBUG
                print("🔵 startGame: Match completed but we have pending results to send")
                #endif
                isViewingReceivedResult = false
            } else {
                #if DEBUG
                print("🔵 startGame: Match already completed, viewing received result")
                #endif
                isViewingReceivedResult = true
            }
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

        // Cancel any pending start game work
        startGameWorkItem?.cancel()

        // Use shared AttackScene with preloading - add small delay to ensure view is ready
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, !self.isScenePaused else {
                self?.isStartingGame = false
                return
            }
            AttackScene.preloadAssets { [weak self] in
                guard let self = self, !self.isScenePaused else {
                    self?.isStartingGame = false
                    return
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, !self.isScenePaused else {
                        self?.isStartingGame = false
                        return
                    }
                    self.scene.setupForChallenge(seed: round.seed, opponentReplay: ghostReplay, scoreToBeat: round.scoreToBeat)
                    self.scene.startGame()
                    self.isStartingGame = false
                    self.isSceneReady = true
                }
            }
        }
        startGameWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    func submitScore() {
        #if DEBUG
        print("🔵 submitScore called, onTurnComplete set: \(provider.onTurnComplete != nil), isMatchOver: \(isMatchOver)")
        #endif
        hasSubmittedTurn = true  // Prevent saveStateOnDismiss from saving after we've sent

        // If match is complete, save pending match result before sending
        // This allows us to show the result screen again if user doesn't actually send
        if isMatchOver {
            #if DEBUG
            print("🔵 submitScore: Match is over, saving pending match result")
            #endif
            provider.savePendingMatchResult()
        }

        provider.sendTurn()
        #if DEBUG
        print("🔵 submitScore: provider.sendTurn() returned")
        #endif
    }

    /// Called when user presses X to close
    /// Only abandons if bird is still alive (mid-game)
    /// If bird already died, the score must be saved (no cheating!)
    func abandonAttempt() {
        // Only abandon if actively playing (bird still alive)
        // Once bird dies, the score is locked in - no retries!
        if scene.isActivelyPlaying && !scene.birdDeath {
            #if DEBUG
            print("🔵 abandonAttempt: Bird still alive, abandoning mid-game attempt")
            #endif
            isAbandoningAttempt = true
            stopMusic()
        } else {
            #if DEBUG
            print("🔵 abandonAttempt: Bird already died, score is locked - will save")
            #endif
            // Don't set isAbandoningAttempt - let saveStateOnDismiss save the score
        }
    }

    /// Called when the extension is dismissed. Ensures any unsent attempt is saved.
    func saveStateOnDismiss() {
        #if DEBUG
        print("🔵 saveStateOnDismiss called - isActivelyPlaying: \(scene.isActivelyPlaying), birdDeath: \(scene.birdDeath), hasSubmittedTurn: \(hasSubmittedTurn), isAbandoningAttempt: \(isAbandoningAttempt)")
        #endif
        stopMusic()

        // If user pressed X to abandon, don't save corrupted state
        if isAbandoningAttempt {
            #if DEBUG
            print("🔵 saveStateOnDismiss: User abandoned attempt, skipping save")
            #endif
            return
        }

        // If we've already submitted, STILL save the match state!
        // The user might delete the message before it's actually sent.
        // We need to preserve the full match state so it can be restored.
        if hasSubmittedTurn {
            #if DEBUG
            print("🔵 saveStateOnDismiss: Submitted turn, saving match state for recovery")
            #endif
            provider.saveMatchState()
            return
        }

        // Flush any throttled pending saves first
        flushPendingSave()

        // If still actively playing (bird alive), record current score as the attempt
        if scene.isActivelyPlaying {
            #if DEBUG
            print("🔵 saveStateOnDismiss: Mid-game dismiss, recording score=\(scene.currentScore)")
            #endif
            let currentScore = scene.currentScore
            let ghostData = scene.captureGhostData()
            provider.recordAttemptLocally(score: currentScore, ghostData: ghostData)
            isPlaying = false
            finalScore = currentScore
            // Save full match state for consecutive turn restoration
            provider.saveMatchState()
            return
        }

        // Check if bird died but attempt wasn't recorded yet (race condition with async)
        if scene.birdDeath {
            if let round = provider.match.currentRound {
                let localAttempt = round.attempts.first { $0.playerID == provider.localPlayerID }
                if localAttempt == nil {
                    // Bird died but attempt wasn't recorded - record it now
                    #if DEBUG
                    print("🔵 saveStateOnDismiss: Bird died but no attempt recorded, saving score=\(scene.score)")
                    #endif
                    let ghostData = scene.captureGhostData()
                    provider.recordAttemptLocally(score: scene.score, ghostData: ghostData)
                    isPlaying = false
                    finalScore = scene.score
                    // Save full match state for consecutive turn restoration
                    provider.saveMatchState()
                    return
                }
            }
        }

        // If bird already died and attempt was recorded, ensure it's persisted
        if let round = provider.match.currentRound {
            let localAttempt = round.attempts.first { $0.playerID == provider.localPlayerID }
            if let attempt = localAttempt {
                #if DEBUG
                print("🔵 saveStateOnDismiss: Ensuring unsent attempt is saved (score=\(attempt.score))")
                #endif
                if let ghost = attempt.ghostData {
                    provider.savePendingAttempt(score: attempt.score, ghostData: ghost)
                }
                // Always save full match state when there's an unsent attempt
                provider.saveMatchState()
            }
        }
    }

    private func computeRoundResult(forRoundNumber roundNum: Int? = nil) {
        let match = provider.match
        let localID = provider.localPlayerID

        let targetRound = roundNum ?? match.currentRoundNumber
        guard let round = match.rounds.first(where: { $0.roundNumber == targetRound }) else {
            #if DEBUG
            print("🔴 computeRoundResult: Could not find round \(targetRound)")
            #endif
            return
        }
        completedRoundNumber = round.roundNumber
        #if DEBUG
        print("🔵 computeRoundResult: Processing round \(completedRoundNumber)")
        #endif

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
            #if DEBUG
            print("🔴 computeRoundResult: Could not find both attempts!")
            #endif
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

        #if DEBUG
        print("🔵 computeRoundResult: myAttempt=\(myAttempt.score), theirAttempt=\(theirAttempt.score)")
        print("🔵 computeRoundResult: scoreToBeat=\(round.scoreToBeat ?? -1)")
        print("🔵 computeRoundResult: iPlayedFirst=\(iPlayedFirst)")
        print("🔵 computeRoundResult: secondPlayerWon=\(secondPlayerWon), roundWasTie=\(roundWasTie)")
        #endif

        if iPlayedFirst {
            // I set the score, opponent tried to beat it
            youWonRound = !secondPlayerWon  // I win if they didn't beat me
            youGotLetter = secondPlayerWon  // I get letter if they beat me
            #if DEBUG
            print("🔵 computeRoundResult: I played first - youWonRound=\(youWonRound)")
            #endif
        } else {
            // I tried to beat their score
            youWonRound = secondPlayerWon  // I win if I beat them
            youGotLetter = !secondPlayerWon  // I get letter if I didn't beat them
            #if DEBUG
            print("🔵 computeRoundResult: I played second - youWonRound=\(youWonRound)")
            #endif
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
            self.hasSubmittedTurn = false  // Reset for new round
            self.isAbandoningAttempt = false  // Reset for new round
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
            // Disable sheet gestures when gameplay starts
            self.notifyGameplayStarted()
        }
    }

    func eventBirdDeath() {
        DispatchQueue.main.async {
            self.stopMusic()
            self.playDeathSound()
            // Re-enable sheet gestures when gameplay ends
            self.notifyGameplayEnded()
        }
    }

    private func notifyGameplayStarted() {
        // Post notification that gameplay controller can observe
        NotificationCenter.default.post(name: .gameplayStarted, object: nil)
    }

    private func notifyGameplayEnded() {
        NotificationCenter.default.post(name: .gameplayEnded, object: nil)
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

            // Verify the round exists before recording
            guard let round = self.provider.match.rounds.first(where: { $0.roundNumber == completedRound }) else {
                #if DEBUG
                print("🔴 attackRoundComplete: Round \(completedRound) not found! Match has \(self.provider.match.rounds.count) rounds")
                #endif
                // Don't show result for invalid state - just reset to allow retry
                self.isPlaying = false
                return
            }

            // Check if we already have an attempt (prevent duplicates)
            let alreadyHasAttempt = round.attempts.contains { $0.playerID == self.provider.localPlayerID }
            if alreadyHasAttempt {
                #if DEBUG
                print("🔵 attackRoundComplete: Already have attempt for round \(completedRound), skipping")
                #endif
                self.computeRoundResult(forRoundNumber: completedRound)
                self.showResult = true
                self.isPlaying = false
                return
            }

            self.provider.recordAttemptLocally(score: score, ghostData: ghostData)

            // Verify the attempt was actually recorded
            let updatedRound = self.provider.match.rounds.first { $0.roundNumber == completedRound }
            let attemptRecorded = updatedRound?.attempts.contains { $0.playerID == self.provider.localPlayerID } ?? false
            if !attemptRecorded {
                #if DEBUG
                print("🔴 attackRoundComplete: Failed to record attempt for round \(completedRound)")
                #endif
                self.isPlaying = false
                return
            }

            self.computeRoundResult(forRoundNumber: completedRound)
            self.showResult = true
            self.isPlaying = false
        }
    }

    func attackScoreChanged(score: Int) {
        // Just track the score - don't save on every point to avoid blocking Metal
        // Ghost data will be captured once when the round ends or extension dismisses
        pendingSaveScore = score
    }

    /// Force immediate save of current score and ghost data (for dismiss or round end)
    private func flushPendingSave() {
        saveWorkItem?.cancel()
        saveWorkItem = nil

        if let score = pendingSaveScore {
            // Capture ghost data only now, at the end
            let ghost = scene.captureGhostData()
            provider.savePendingAttempt(score: score, ghostData: ghost)
            pendingSaveScore = nil
        }
    }
}
