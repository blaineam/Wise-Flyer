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
                    }

                // Top HUD - Match Status
                VStack {
                    AttackHUDView(
                        myLetters: viewModel.myLetterCount,
                        opponentLetters: viewModel.opponentLetterCount,
                        opponentName: viewModel.opponentName,
                        scoreToBeat: viewModel.scoreToBeat
                    )

                    Spacer()
                }

                // Get Ready overlay
                if viewModel.showGetReady {
                    AttackGetReadyView(scoreToBeat: viewModel.scoreToBeat)
                        .transition(.opacity)
                }

                // Game Over / Round Result overlay
                if viewModel.showRoundResult {
                    AttackRoundResultView(
                        result: viewModel.roundResult!,
                        onContinue: {
                            viewModel.handleRoundResultDismiss()
                            if viewModel.matchEnded {
                                onDismiss()
                            }
                        }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }

                // Quit button (top left)
                VStack {
                    HStack {
                        Button(action: {
                            viewModel.quitMatch()
                            onDismiss()
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundColor(.white.opacity(0.5))
                        }
                        .padding()

                        Spacer()
                    }
                    Spacer()
                }
            }
        }
    }
}

// MARK: - Attack HUD View

struct AttackHUDView: View {
    let myLetters: Int
    let opponentLetters: Int
    let opponentName: String
    let scoreToBeat: Int?

    var body: some View {
        HStack {
            // My letters
            AttackLettersView(letterCount: myLetters, label: "YOU", isLocalPlayer: true)

            Spacer()

            // Score to beat (if applicable)
            if let score = scoreToBeat {
                VStack(spacing: 2) {
                    Text("BEAT")
                        .font(.caption2.bold())
                        .foregroundColor(.yellow.opacity(0.8))
                    Text("\(score)")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                }
            } else {
                VStack(spacing: 2) {
                    Text("SET THE")
                        .font(.caption2.bold())
                        .foregroundColor(.green.opacity(0.8))
                    Text("SCORE")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundColor(.green)
                }
            }

            Spacer()

            // Opponent letters
            AttackLettersView(letterCount: opponentLetters, label: opponentName.prefix(8).uppercased().description)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.6))
    }
}

// MARK: - Attack Get Ready View

struct AttackGetReadyView: View {
    let scoreToBeat: Int?

    var body: some View {
        VStack(spacing: 20) {
            if let image = UIImage(named: "get_ready") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260, height: 45)
            }

            if let score = scoreToBeat {
                VStack(spacing: 8) {
                    Text("BEAT")
                        .font(.headline)
                        .foregroundColor(.yellow)
                    Text("\(score)")
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                        .shadow(color: .yellow.opacity(0.5), radius: 10)
                }
            } else {
                Text("Set the score for your opponent!")
                    .font(.subheadline)
                    .foregroundColor(.green)
            }

            if let image = UIImage(named: "taptap") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 240, height: 110)
            }
        }
    }
}

// MARK: - Attack Round Result View

struct AttackRoundResultView: View {
    let result: AttackRoundResult
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            // Semi-transparent background
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture {
                    // Ignore taps on background
                }

            VStack(spacing: 24) {
                // Result header
                Text(result.isMatchOver ? "MATCH OVER" : "ROUND OVER")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundColor(.white)

                // Scores comparison
                HStack(spacing: 30) {
                    VStack {
                        Text("YOU")
                            .font(.caption.bold())
                            .foregroundColor(.gray)
                        Text("\(result.yourScore)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundColor(result.youWonRound ? .green : .red)
                    }

                    Text("vs")
                        .font(.title2)
                        .foregroundColor(.gray)

                    VStack {
                        Text(result.opponentName.prefix(8).uppercased())
                            .font(.caption.bold())
                            .foregroundColor(.gray)
                        Text("\(result.opponentScore)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundColor(result.youWonRound ? .red : .green)
                    }
                }

                // Letter gained message
                if let letter = result.letterGained {
                    HStack {
                        Text(result.youGotLetter ? "You got:" : "\(result.opponentName) got:")
                            .foregroundColor(.white)
                        Text(letter)
                            .font(.title.bold())
                            .foregroundColor(.red)
                    }
                } else if !result.isTie {
                    Text(result.youWonRound ? "Nice! No letter for you." : "Phew! It's a tie.")
                        .foregroundColor(.green)
                } else {
                    Text("It's a tie! No letter.")
                        .foregroundColor(.yellow)
                }

                // Match result (if ended)
                if result.isMatchOver {
                    Text(result.youWonMatch ? "YOU WIN!" : "YOU LOSE")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundColor(result.youWonMatch ? .green : .red)
                        .padding(.top, 10)
                }

                // Continue button
                Button(action: onContinue) {
                    Text(result.isMatchOver ? "Done" : "Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(width: 200)
                        .padding(.vertical, 14)
                        .background(Color.blue)
                        .cornerRadius(12)
                }
                .padding(.top, 10)
            }
            .padding(30)
            .background(Color(red: 0.15, green: 0.15, blue: 0.2))
            .cornerRadius(20)
            .padding()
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
}

// MARK: - View Model

class AttackGameViewModel: NSObject, ObservableObject, AttackSceneDelegate {
    @Published var showGetReady = false
    @Published var showRoundResult = false
    @Published var roundResult: AttackRoundResult?
    @Published var matchEnded = false

    private(set) var match: AttackMatch
    let scene: AttackScene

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
        match.currentRound?.scoreToBeat
    }

    init(match: AttackMatch) {
        self.match = match
        self.scene = AttackScene(size: CGSize(width: 100, height: 100))
        super.init()

        scene.scaleMode = .aspectFill
        scene.sceneDelegate = self
        scene.attackDelegate = self
    }

    func updateSceneSize(_ size: CGSize) {
        scene.size = size
    }

    func setup() {
        // Configure scene for current round
        guard let currentRound = match.currentRound else { return }

        // Get opponent's ghost data if available
        let opponentAttempt = currentRound.attempts.first { $0.playerID != GKLocalPlayer.local.gamePlayerID }
        let opponentGhost = opponentAttempt?.ghostData

        scene.setupForChallenge(
            seed: currentRound.seed,
            opponentReplay: opponentGhost,
            scoreToBeat: currentRound.scoreToBeat
        )

        scene.startGame()
    }

    func quitMatch() {
        AttackMatchManager.shared.quitCurrentMatch()
    }

    func handleRoundResultDismiss() {
        showRoundResult = false

        if !matchEnded {
            // Reload match state and continue
            AttackMatchManager.shared.loadMatch(id: match.matchID) { [weak self] updatedMatch in
                if let updatedMatch = updatedMatch {
                    DispatchQueue.main.async {
                        self?.match = updatedMatch
                        self?.setup()
                    }
                }
            }
        }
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
        // Submit the attempt
        AttackMatchManager.shared.submitRoundAttempt(score: score, ghostData: ghostData)

        // Determine round result
        let opponentScore = scoreToBeat ?? 0
        let youWon = score > opponentScore
        let isTie = score == opponentScore

        // Determine letter assignment
        let letterGained: String?
        let youGotLetter: Bool
        if scoreToBeat != nil {
            // We're the second player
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
            // We're the first player - no letter assigned yet
            letterGained = nil
            youGotLetter = false
        }

        // Check if match ended
        let matchOver = (myLetterCount >= 5 && youGotLetter) || (opponentLetterCount >= 5 && !youGotLetter && letterGained != nil)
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
            youWonMatch: youWonMatch
        )

        DispatchQueue.main.async {
            self.roundResult = result
            self.matchEnded = matchOver

            withAnimation(.easeIn(duration: 0.3)) {
                self.showRoundResult = true
            }
        }
    }
}
