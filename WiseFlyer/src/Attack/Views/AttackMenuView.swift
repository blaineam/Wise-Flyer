//
//  AttackMenuView.swift
//  WiseFlyer
//
//  Main menu for Wise Flyer Attack mode.
//  Shows options to find matches and view pending matches.
//

import SwiftUI
import GameKit

struct AttackMenuView: View {
    @StateObject private var viewModel = AttackMenuViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ZStack {
                // Dark background
                Color(red: 0.1, green: 0.1, blue: 0.15)
                    .ignoresSafeArea()

                VStack(spacing: 24) {
                    // Logo
                    VStack(spacing: 8) {
                        Text("WISE FLYER")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))

                        Text("ATTACK")
                            .font(.system(size: 48, weight: .black, design: .rounded))
                            .foregroundColor(.orange)
                            .shadow(color: .orange.opacity(0.5), radius: 10)
                    }
                    .padding(.top, 20)

                    // Description
                    Text("Challenge friends to a SKATE-style battle!")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    // Find Match Button
                    Button(action: { viewModel.findMatch() }) {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2.fill")
                                .font(.title2)
                            Text("Find Match")
                                .font(.headline)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                colors: [.blue, .blue.opacity(0.7)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .cornerRadius(12)
                    }
                    .padding(.horizontal, 40)
                    .disabled(!viewModel.isGameCenterReady)
                    .opacity(viewModel.isGameCenterReady ? 1 : 0.5)

                    // Game Center status
                    if !viewModel.isGameCenterReady {
                        Text("Sign in to Game Center to play")
                            .font(.caption)
                            .foregroundColor(.yellow)
                    }

                    // Pending Matches Section
                    if !viewModel.pendingMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("YOUR TURN")
                                .font(.caption.bold())
                                .foregroundColor(.orange)
                                .padding(.horizontal)

                            ForEach(viewModel.pendingMatches) { match in
                                PendingMatchRow(match: match) {
                                    viewModel.openMatch(match)
                                }
                            }
                        }
                        .padding(.top, 10)
                    }

                    Spacer()

                    // How to play
                    VStack(spacing: 8) {
                        Text("HOW TO PLAY")
                            .font(.caption.bold())
                            .foregroundColor(.white.opacity(0.5))

                        Text("Take turns trying to beat each other's score.\nFail to beat the score = get a letter.\nFirst to spell ATTACK loses!")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.4))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .onAppear {
            viewModel.loadPendingMatches()
        }
        .fullScreenCover(item: $viewModel.activeMatch) { match in
            AttackGameView(match: match, onDismiss: {
                viewModel.activeMatch = nil
                viewModel.loadPendingMatches()
            })
        }
    }
}

// MARK: - Pending Match Row

struct PendingMatchRow: View {
    let match: AttackMatch
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                // Opponent info
                VStack(alignment: .leading, spacing: 4) {
                    Text("vs \(opponentName)")
                        .font(.headline)
                        .foregroundColor(.white)

                    Text("Round \(match.currentRoundNumber)")
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                Spacer()

                // Letters display
                VStack(alignment: .trailing, spacing: 4) {
                    AttackLettersInline(letterCount: myLetterCount)
                    Text("YOU")
                        .font(.system(size: 8))
                        .foregroundColor(.gray)
                }
            }
            .padding()
            .background(Color.white.opacity(0.1))
            .cornerRadius(12)
        }
        .padding(.horizontal)
    }

    private var opponentName: String {
        match.opponentPlayer()?.displayName ?? "Opponent"
    }

    private var myLetterCount: Int {
        match.localPlayer()?.letterCount ?? 0
    }
}

// MARK: - View Model

class AttackMenuViewModel: ObservableObject {
    @Published var pendingMatches: [AttackMatch] = []
    @Published var activeMatch: AttackMatch?
    @Published var isGameCenterReady: Bool = false

    init() {
        isGameCenterReady = GKLocalPlayer.local.isAuthenticated
        AttackMatchManager.shared.registerForEvents()
    }

    func loadPendingMatches() {
        isGameCenterReady = GKLocalPlayer.local.isAuthenticated

        AttackMatchManager.shared.loadActiveMatches { [weak self] matches in
            DispatchQueue.main.async {
                // Filter to matches where it's our turn
                self?.pendingMatches = matches.filter { $0.isLocalPlayerTurn && $0.status == .active }
            }
        }
    }

    func findMatch() {
        AttackMatchManager.shared.delegate = self
        AttackMatchManager.shared.findMatch()
    }

    func openMatch(_ match: AttackMatch) {
        activeMatch = match
    }
}

extension AttackMenuViewModel: AttackMatchManagerDelegate {
    func matchManager(_ manager: AttackMatchManager, didReceiveMatch match: AttackMatch) {
        DispatchQueue.main.async {
            self.activeMatch = match
        }
    }

    func matchManager(_ manager: AttackMatchManager, didFailWithError error: Error) {
        print("❌ Match error: \(error.localizedDescription)")
    }

    func matchManager(_ manager: AttackMatchManager, playerWantsToQuit match: GKTurnBasedMatch) {
        loadPendingMatches()
    }

    func matchManager(_ manager: AttackMatchManager, isNowPlayerTurn match: AttackMatch) {
        DispatchQueue.main.async {
            self.activeMatch = match
        }
    }
}

// MARK: - Attack Match Identifiable

extension AttackMatch: Equatable {
    static func == (lhs: AttackMatch, rhs: AttackMatch) -> Bool {
        lhs.matchID == rhs.matchID
    }
}

#Preview {
    AttackMenuView()
}
