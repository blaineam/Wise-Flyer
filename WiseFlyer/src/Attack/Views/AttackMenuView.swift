//
//  AttackMenuView.swift
//  WiseFlyer
//
//  Main menu for Wise Flyer Attack mode.
//  Shows options to find matches and view pending matches.
//

import SwiftUI
import Combine
import SpriteKit
import GameKit

struct AttackMenuView: View {
    @StateObject private var viewModel = AttackMenuViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    /// If true, automatically opens GameCenter matchmaker on appear (from iMessage deep link)
    var autoStartMatch: Bool = false

    @State private var hasAutoStarted = false
    @State private var showMatchmaker = false

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    // Timer for auto-refresh
    let refreshTimer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationView {
            ZStack {
                // Dark background
                Color(red: 0.1, green: 0.1, blue: 0.15)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24 * scale) {
                        // Logo
                        VStack(spacing: 8 * scale) {
                            Text("WISE FLYER")
                                .font(.system(size: 24 * scale, weight: .bold, design: .rounded))
                                .foregroundColor(.white.opacity(0.7))

                            Text("ATTACK")
                                .font(.system(size: 48 * scale, weight: .black, design: .rounded))
                                .foregroundColor(.orange)
                                .shadow(color: .orange.opacity(0.5), radius: 10 * scale)
                        }
                        .padding(.top, 20 * scale)

                        // Description
                        Text("Challenge friends to a SKATE-style battle!")
                            .font(.system(size: 15 * scale))
                            .foregroundColor(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        // Find Match Button
                        Button(action: { showMatchmaker = true }) {
                            HStack(spacing: 12 * scale) {
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 22 * scale))
                                Text("Find Match")
                                    .font(.system(size: 17 * scale, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16 * scale)
                            .background(
                                LinearGradient(
                                    colors: [.blue, .blue.opacity(0.7)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .cornerRadius(12 * scale)
                        }
                        .padding(.horizontal, 40 * scale)
                        .accessibilityIdentifier("attack.findMatchButton")
                        .disabled(!viewModel.isGameCenterReady)
                        .opacity(viewModel.isGameCenterReady ? 1 : 0.5)

                        // Game Center status
                        if !viewModel.isGameCenterReady {
                            Text("Sign in to Game Center to play")
                                .font(.system(size: 12 * scale))
                                .foregroundColor(.yellow)
                                .accessibilityIdentifier("attack.signedOutNotice")
                        }

                        // Error message
                        if let error = viewModel.errorMessage {
                            Text(error)
                                .font(.system(size: 12 * scale))
                                .foregroundColor(.red)
                                .padding(.horizontal)
                                .onTapGesture {
                                    viewModel.errorMessage = nil
                                }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityIdentifier("attack.errorMessage")
                        }

                        // Pending Matches Section (Your Turn)
                        if !viewModel.pendingMatches.isEmpty {
                            VStack(alignment: .leading, spacing: 12 * scale) {
                                Text("YOUR TURN")
                                    .font(.system(size: 12 * scale, weight: .bold))
                                    .foregroundColor(.orange)
                                    .padding(.horizontal)
                                    .accessibilityIdentifier("attack.section.yourTurn")

                                ForEach(viewModel.pendingMatches) { match in
                                    PendingMatchRow(
                                        match: match,
                                        onTap: { viewModel.openMatch(match) },
                                        onQuit: { viewModel.confirmQuitMatch(match) }
                                    )
                                }
                            }
                            .padding(.top, 10 * scale)
                        }

                        // Waiting Matches Section (Opponent's Turn)
                        if !viewModel.waitingMatches.isEmpty {
                            VStack(alignment: .leading, spacing: 12 * scale) {
                                Text("WAITING FOR OPPONENT")
                                    .font(.system(size: 12 * scale, weight: .bold))
                                    .foregroundColor(.gray)
                                    .padding(.horizontal)
                                    .accessibilityIdentifier("attack.section.waiting")

                                ForEach(viewModel.waitingMatches) { match in
                                    WaitingMatchRow(
                                        match: match,
                                        onQuit: { viewModel.confirmQuitMatch(match) }
                                    )
                                }
                            }
                            .padding(.top, 10 * scale)
                        }

                        // How to play
                        VStack(spacing: 8 * scale) {
                            Text("HOW TO PLAY")
                                .font(.system(size: 12 * scale, weight: .bold))
                                .foregroundColor(.white.opacity(0.5))
                                .accessibilityIdentifier("attack.howToPlay")

                            Text("Take turns trying to beat each other's score.\nFail to beat the score = get a letter.\nFirst to spell ATTACK loses!")
                                .font(.system(size: 12 * scale))
                                .foregroundColor(.white.opacity(0.4))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 30 * scale)

                        // Developer cleanup button - hidden in production
                        // Uncomment for debugging stuck matches:
                        // Button(action: { viewModel.showCleanupConfirmation = true }) {
                        //     Text("Clean Up Stuck Matches")
                        //         .font(.system(size: 12 * scale))
                        //         .foregroundColor(.red.opacity(0.6))
                        // }
                        // .padding(.top, 20 * scale)

                        Spacer()
                            .frame(height: 40 * scale)
                    }
                }
                .accessibilityIdentifier("attack.menu")
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                    .accessibilityIdentifier("attack.closeButton")
                }
            }
        }
        .onAppear {
            viewModel.loadPendingMatches()

            // Auto-start matchmaking if requested (from iMessage deep link)
            if autoStartMatch && !hasAutoStarted && viewModel.isGameCenterReady {
                hasAutoStarted = true
                #if DEBUG
                print("🎮 Auto-starting matchmaker from iMessage deep link")
                #endif
                // Small delay to let the view fully appear
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showMatchmaker = true
                }
            }
        }
        .onChange(of: viewModel.isGameCenterReady) { _, isReady in
            // Handle case where GameCenter wasn't ready on appear but becomes ready
            if autoStartMatch && !hasAutoStarted && isReady {
                hasAutoStarted = true
                #if DEBUG
                print("🎮 GameCenter now ready - auto-starting matchmaker")
                #endif
                showMatchmaker = true
            }
        }
        .onReceive(refreshTimer) { _ in
            // Auto-refresh matches every 5 seconds
            viewModel.loadPendingMatches()
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Refresh when app comes to foreground
            if newPhase == .active {
                viewModel.loadPendingMatches()
            }
        }
        .fullScreenCover(item: $viewModel.activeMatch) { match in
            AttackGameView(match: match, onDismiss: {
                viewModel.handleGameDismiss(matchID: match.matchID)
            })
        }
        .fullScreenCover(item: $viewModel.matchEndNotification) { notification in
            MatchEndCelebrationView(
                opponentName: notification.opponentName,
                didWin: notification.didWin,
                onDismiss: {
                    viewModel.matchEndNotification = nil
                }
            )
        }
        .fullScreenCover(isPresented: $showMatchmaker, onDismiss: {
            viewModel.presentQueuedUITestMatch()
        }) {
            matchmaker
        }
        .alert("Clean Up All Matches?", isPresented: $viewModel.showCleanupConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clean Up", role: .destructive) {
                viewModel.cleanupMatches()
            }
        } message: {
            Text("This will quit ALL active matches. Use this only if you have stuck/broken matches that won't go away.")
        }
        .alert("Quit Match?", isPresented: $viewModel.showQuitConfirmation) {
            Button("Cancel", role: .cancel) {
                viewModel.matchToQuit = nil
            }
            Button("Quit", role: .destructive) {
                viewModel.quitConfirmedMatch()
            }
        } message: {
            if let match = viewModel.matchToQuit {
                Text("Are you sure you want to quit the match against \(match.opponentPlayer()?.displayName ?? String(localized: "your opponent"))? This will count as a loss.")
            }
        }
    }
}

extension AttackMenuView {
    /// The Game Center matchmaker, or (DEBUG UI-test mode only) a stub that
    /// needs no signed-in account.
    @ViewBuilder
    private var matchmaker: some View {
        #if DEBUG
        if UITestMode.isActive {
            UITestMatchmakerStub(
                onCreateDemoMatch: {
                    viewModel.queueUITestDemoMatch()
                    showMatchmaker = false
                },
                onCancel: { showMatchmaker = false }
            )
        } else {
            gameCenterMatchmaker
        }
        #else
        gameCenterMatchmaker
        #endif
    }

    private var gameCenterMatchmaker: some View {
        GameCenterMatchmakerView(
            onMatchFound: { gkMatch in
                viewModel.handleMatchFound(gkMatch)
            },
            onError: { error in
                viewModel.errorMessage = error.localizedDescription
            },
            onCancel: {
                // User cancelled - nothing to do
            }
        )
    }
}

// MARK: - Pending Match Row

struct PendingMatchRow: View {
    let match: AttackMatch
    let onTap: () -> Void
    let onQuit: () -> Void

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        HStack(spacing: 8 * scale) {
            Button(action: onTap) {
                HStack {
                    // Opponent info
                    VStack(alignment: .leading, spacing: 4 * scale) {
                        Text("vs \(opponentName)")
                            .font(.system(size: 17 * scale, weight: .semibold))
                            .foregroundColor(.white)

                        Text("Round \(match.currentRoundNumber)")
                            .font(.system(size: 12 * scale))
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    // Letters display
                    VStack(alignment: .trailing, spacing: 4 * scale) {
                        AttackLettersInline(letterCount: myLetterCount)
                        Text("YOU")
                            .font(.system(size: 8 * scale))
                            .foregroundColor(.gray)
                    }
                }
                .padding(16 * scale)
                .background(Color.white.opacity(0.1))
                .cornerRadius(12 * scale)
            }
            .accessibilityIdentifier("attack.pending.\(match.matchID)")

            // Quit button
            Button(action: onQuit) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22 * scale))
                    .foregroundColor(.red.opacity(0.7))
            }
            .accessibilityIdentifier("attack.pending.\(match.matchID).quit")
        }
        .padding(.horizontal, 16 * scale)
    }

    private var opponentName: String {
        match.opponentPlayer()?.displayName ?? String(localized: "Opponent")
    }

    private var myLetterCount: Int {
        match.localPlayer()?.letterCount ?? 0
    }
}

// MARK: - Waiting Match Row

struct WaitingMatchRow: View {
    let match: AttackMatch
    let onQuit: () -> Void

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        HStack(spacing: 8 * scale) {
            HStack {
                // Opponent info
                VStack(alignment: .leading, spacing: 4 * scale) {
                    Text("vs \(opponentName)")
                        .font(.system(size: 17 * scale, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))

                    Text("Round \(match.currentRoundNumber) • Your score: \(yourScore)")
                        .font(.system(size: 12 * scale))
                        .foregroundColor(.gray)
                }

                Spacer()

                // Status indicator
                Image(systemName: "hourglass")
                    .font(.system(size: 18 * scale))
                    .foregroundColor(.gray)
            }
            .padding(16 * scale)
            .background(Color.white.opacity(0.05))
            .cornerRadius(12 * scale)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("attack.waiting.\(match.matchID)")

            // Quit button
            Button(action: onQuit) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22 * scale))
                    .foregroundColor(.red.opacity(0.7))
            }
            .accessibilityIdentifier("attack.waiting.\(match.matchID).quit")
        }
        .padding(.horizontal, 16 * scale)
    }

    private var opponentName: String {
        match.opponentPlayer()?.displayName ?? String(localized: "Opponent")
    }

    private var yourScore: Int {
        guard let localPlayerID = match.localPlayer()?.playerID,
              let round = match.currentRound,
              let attempt = round.attempts.first(where: { $0.playerID == localPlayerID }) else {
            return 0
        }
        return attempt.score
    }
}

// MARK: - View Model

/// Info for showing a match end notification
struct MatchEndNotification: Identifiable {
    let id = UUID()
    let opponentName: String
    let didWin: Bool
}

class AttackMenuViewModel: ObservableObject {
    @Published var pendingMatches: [AttackMatch] = []
    @Published var waitingMatches: [AttackMatch] = []
    @Published var activeMatch: AttackMatch?
    @Published var isGameCenterReady: Bool = false
    @Published var errorMessage: String?
    @Published var showQuitConfirmation: Bool = false
    @Published var matchToQuit: AttackMatch?
    @Published var showCleanupConfirmation: Bool = false
    @Published var matchEndNotification: MatchEndNotification?

    init() {
        if UITestMode.isActive {
            // DEBUG UI tests: fictional matches, opened and quit locally. No
            // Game Center registration, so no turn events arrive.
            isGameCenterReady = UITestMode.isGameCenterSignedIn
            if isGameCenterReady && UITestMode.seedsAttackFixtures {
                seedScreenshotDemoMatches()
                #if DEBUG
                let youID = GKLocalPlayer.local.gamePlayerID
                pendingMatches += [
                    UITestAttackFixtures.jordan(youID: youID),
                    UITestAttackFixtures.morgan(youID: youID),
                    UITestAttackFixtures.firstPlayer(id: "demo.sam", opponent: "Sam", youID: youID),
                ]
                #endif
            }
            switch UITestMode.route {
            case "matchEnd-win": matchEndNotification = MatchEndNotification(opponentName: "Riley", didWin: true)
            case "matchEnd-loss": matchEndNotification = MatchEndNotification(opponentName: "Riley", didWin: false)
            default: break
            }
            return
        }
        if ScreenshotMode.isActive {
            // App Store screenshot capture: deterministic, PII-free demo
            // content (fictional opponents) — no Game Center calls at all.
            isGameCenterReady = true
            seedScreenshotDemoMatches()
            return
        }
        isGameCenterReady = GKLocalPlayer.local.isAuthenticated
        AttackMatchManager.shared.registerForEvents()
        #if DEBUG
        print("🎮 GameCenter authenticated: \(isGameCenterReady)")
        #endif
    }

    /// Seeds fictional, deterministic matches for App Store screenshots
    /// (mirrors the Zap/Tri-Add demo-player convention: fake names, demo IDs).
    /// Only reachable via the `-WiseFlyerScreenshotScene` launch argument.
    private func seedScreenshotDemoMatches() {
        let youID = GKLocalPlayer.local.gamePlayerID  // anonymous when unauthenticated; never displayed
        let you = AttackPlayer(playerID: youID, displayName: "You", letters: [.A1, .T1], isCurrentTurn: true)
        let riley = AttackPlayer(playerID: "demo.riley", displayName: "Riley", letters: [.A1], isCurrentTurn: false)
        let casey = AttackPlayer(playerID: "demo.casey", displayName: "Casey", letters: [.A1, .T1, .T2], isCurrentTurn: false)

        let pendingRound = AttackRound(roundNumber: 3, seed: 42, attempts: [
            RoundAttempt(playerID: "demo.riley", score: 14, ghostData: nil, timestamp: Date(), isComplete: true)
        ], scoreToBeat: 14)
        let pending = AttackMatch(matchID: "demo.pending", createdAt: Date(), currentRoundNumber: 3,
                                  players: [riley, you], rounds: [pendingRound], status: .active)

        let waitingRound = AttackRound(roundNumber: 2, seed: 7, attempts: [
            RoundAttempt(playerID: youID, score: 12, ghostData: nil, timestamp: Date(), isComplete: true)
        ], scoreToBeat: 12)
        let waiting = AttackMatch(matchID: "demo.waiting", createdAt: Date(), currentRoundNumber: 2,
                                  players: [casey, you], rounds: [waitingRound], status: .active)

        pendingMatches = [pending]
        waitingMatches = [waiting]
    }

    /// Handle match found from GameCenter matchmaker
    func handleMatchFound(_ gkMatch: GKTurnBasedMatch) {
        // Set the GKMatch in the manager
        AttackMatchManager.shared.delegate = self

        // Decode or create the match
        if let data = gkMatch.matchData, !data.isEmpty,
           let attackMatch = try? AttackMatchCoder.decode(data) {
            // Existing match with data
            #if DEBUG
            print("✅ Loaded existing match: \(gkMatch.matchID)")
            #endif
            activeMatch = attackMatch
        } else {
            // New match - create initial state
            #if DEBUG
            print("✅ Creating new match: \(gkMatch.matchID)")
            #endif

            // Load and set as current match
            AttackMatchManager.shared.setCurrentMatch(
                AttackMatch(
                    matchID: gkMatch.matchID,
                    createdAt: Date(),
                    currentRoundNumber: 1,
                    players: [],
                    rounds: [],
                    status: .active
                )
            ) { [weak self] success in
                DispatchQueue.main.async {
                    if success, let match = AttackMatchManager.shared.currentMatch {
                        self?.activeMatch = match
                    }
                }
            }
        }

        // Refresh the matches list
        loadPendingMatches()
    }

    func loadPendingMatches() {
        // Screenshot capture shows seeded demo matches — never hit Game Center
        // (and never let the refresh timer clobber the staged content).
        // UI-test mode keeps its fixtures the same way.
        guard !ScreenshotMode.isActive, !UITestMode.isActive else { return }
        isGameCenterReady = GKLocalPlayer.local.isAuthenticated

        AttackMatchManager.shared.loadActiveMatches { [weak self] matches in
            DispatchQueue.main.async {
                let activeMatches = matches.filter { $0.status == .active }

                #if DEBUG
                print("📋 Categorizing \(activeMatches.count) active matches:")
                #endif

                // Check both server state AND local tracking
                let canPlay: (AttackMatch) -> Bool = { match in
                    let serverSaysOurTurn = match.isLocalPlayerTurn
                    let locallySubmitted = AttackMatchManager.shared.hasLocallySubmitted(
                        matchID: match.matchID,
                        roundNumber: match.currentRoundNumber
                    )
                    let canPlayResult = serverSaysOurTurn && !locallySubmitted

                    #if DEBUG
                    print("   Match \(match.matchID.prefix(8))...: round=\(match.currentRoundNumber), serverOurTurn=\(serverSaysOurTurn), locallySubmitted=\(locallySubmitted) → canPlay=\(canPlayResult)")
                    #endif

                    return canPlayResult
                }

                // Matches where it's our turn AND we haven't submitted
                self?.pendingMatches = activeMatches.filter { canPlay($0) }
                // Matches where we're waiting for opponent (either server says so, or we locally submitted)
                self?.waitingMatches = activeMatches.filter { !canPlay($0) }

                #if DEBUG
                print("📋 Result: \(self?.pendingMatches.count ?? 0) pending, \(self?.waitingMatches.count ?? 0) waiting")
                #endif
            }
        }
    }

    func findMatch() {
        AttackMatchManager.shared.delegate = self
        AttackMatchManager.shared.findMatch()
    }

    func openMatch(_ match: AttackMatch) {
        if UITestMode.isActive {
            // Fixtures have no GKTurnBasedMatch behind them: open locally, or
            // fail the way a Game Center load failure does.
            if UITestMode.route == "attackError" {
                errorMessage = String(localized: "Failed to load match")
            } else {
                activeMatch = match
            }
            return
        }
        // Load and set the GKMatch in AttackMatchManager before opening the game view
        // This also syncs isCurrentTurn from GameCenter's currentParticipant
        AttackMatchManager.shared.setCurrentMatch(match) { [weak self] success in
            DispatchQueue.main.async {
                if success {
                    // Use the synced match from manager (has updated isCurrentTurn)
                    self?.activeMatch = AttackMatchManager.shared.currentMatch ?? match
                } else {
                    self?.errorMessage = String(localized: "Failed to load match")
                }
            }
        }
    }

    /// Handle dismiss from game view
    func handleGameDismiss(matchID: String) {
        // Clear current match first
        activeMatch = nil

        // Refresh match list after a short delay to let GameCenter sync
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.loadPendingMatches()
        }

        // NOTE: Auto-open for immediate turns is disabled due to timing issues
        // with GameCenter propagation. The stale match data causes the wrong
        // round/ghost to be shown. Players need to manually tap from the menu.
    }

    func confirmQuitMatch(_ match: AttackMatch) {
        matchToQuit = match
        showQuitConfirmation = true
    }

    func quitConfirmedMatch() {
        guard let match = matchToQuit else { return }
        if UITestMode.isActive {
            pendingMatches.removeAll { $0.matchID == match.matchID }
            waitingMatches.removeAll { $0.matchID == match.matchID }
            matchToQuit = nil
            return
        }
        AttackMatchManager.shared.quitMatch(matchID: match.matchID) { [weak self] success in
            DispatchQueue.main.async {
                if success {
                    self?.loadPendingMatches()
                } else {
                    self?.errorMessage = String(localized: "Failed to quit match")
                }
                self?.matchToQuit = nil
            }
        }
    }

    /// A demo match made by the UI-test matchmaker stub, opened once the stub
    /// has dismissed (two full-screen covers cannot present at once).
    private var queuedUITestMatch: AttackMatch?

    func queueUITestDemoMatch() {
        #if DEBUG
        queuedUITestMatch = UITestAttackFixtures.firstPlayer(
            id: "demo.new", opponent: "Avery", youID: GKLocalPlayer.local.gamePlayerID)
        #endif
    }

    func presentQueuedUITestMatch() {
        guard let match = queuedUITestMatch else { return }
        queuedUITestMatch = nil
        activeMatch = match
    }

    func cleanupMatches() {
        AttackMatchManager.shared.cleanupAllMatches { [weak self] count in
            DispatchQueue.main.async {
                if count > 0 {
                    self?.errorMessage = String(localized: "Cleaned up \(count) matches")
                } else {
                    self?.errorMessage = String(localized: "No matches to clean up")
                }
                self?.loadPendingMatches()
            }
        }
    }
}

extension AttackMenuViewModel: AttackMatchManagerDelegate {
    func matchManager(_ manager: AttackMatchManager, didReceiveMatch match: AttackMatch) {
        DispatchQueue.main.async {
            // Always refresh the matches list
            self.loadPendingMatches()

            // Check if match is completed or abandoned - don't try to open
            if match.status == .completed {
                let localPlayerID = GKLocalPlayer.local.gamePlayerID
                let opponentName = match.opponentPlayer()?.displayName ?? "opponent"

                if let winner = match.winner(), winner.playerID == localPlayerID {
                    // We WON!
                    self.matchEndNotification = MatchEndNotification(opponentName: opponentName, didWin: true)
                    #if DEBUG
                    print("🎆 Local player WON! Showing celebration")
                    #endif
                    return
                } else if let loser = match.loser(), loser.playerID == localPlayerID {
                    // We LOST
                    self.matchEndNotification = MatchEndNotification(opponentName: opponentName, didWin: false)
                    #if DEBUG
                    print("💀 Local player LOST! Showing notification")
                    #endif
                    return
                }
                // Match completed but we're neither winner nor loser (shouldn't happen)
                // Just refresh the list, don't show any message
                return
            }

            // If match was abandoned (opponent quit), just refresh - don't open
            if match.status == .abandoned {
                #if DEBUG
                print("🚪 Match abandoned - opponent quit, just refreshing list")
                #endif
                return
            }

            // Check local submission tracking (in case server save failed)
            let hasLocallySubmitted = AttackMatchManager.shared.hasLocallySubmitted(
                matchID: match.matchID,
                roundNumber: match.currentRoundNumber
            )

            // Only open if it's actually our turn AND we haven't submitted locally
            if match.isLocalPlayerTurn && !hasLocallySubmitted {
                self.activeMatch = match
            }
            // Don't show error message - the match list already shows waiting state
        }
    }

    func matchManager(_ manager: AttackMatchManager, didFailWithError error: Error) {
        #if DEBUG
        print("❌ Match error: \(error.localizedDescription)")
        #endif
        DispatchQueue.main.async {
            self.errorMessage = error.localizedDescription
        }
    }

    func matchManager(_ manager: AttackMatchManager, playerWantsToQuit match: GKTurnBasedMatch) {
        DispatchQueue.main.async {
            self.loadPendingMatches()
        }
    }

    func matchManager(_ manager: AttackMatchManager, isNowPlayerTurn match: AttackMatch) {
        DispatchQueue.main.async {
            // Refresh the matches list and open the match
            self.loadPendingMatches()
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

// MARK: - Match End Celebration View

struct MatchEndCelebrationView: View {
    let opponentName: String
    let didWin: Bool
    let onDismiss: () -> Void

    @State private var showButton = false
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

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

                // SpriteKit scene for animations (includes text so fireworks appear in front)
                SpriteView(scene: createCelebrationScene(size: geometry.size, buttonTopY: buttonTopY))
                    .ignoresSafeArea()

                // Only the button in SwiftUI (at bottom)
                VStack {
                    Spacer()

                    Button(action: onDismiss) {
                        Text("Continue")
                            .font(.system(size: 17 * scale, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(width: 200 * scale)
                            .padding(.vertical, 14 * scale)
                            .background(Color.blue)
                            .cornerRadius(12 * scale)
                    }
                    .opacity(showButton ? 1.0 : 0)
                    .accessibilityIdentifier("matchEnd.continue")
                    .padding(.bottom, buttonBottomPadding)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("matchEnd.view")
        .accessibilityValue(Text(verbatim: didWin ? "win" : "lose"))
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(0.8)) {
                showButton = true
            }
        }
    }

    private func createCelebrationScene(size: CGSize, buttonTopY: CGFloat) -> SKScene {
        let scene = MatchEndCelebrationScene(size: size, didWin: didWin, opponentName: opponentName, buttonTopY: buttonTopY)
        scene.scaleMode = .aspectFill
        return scene
    }
}

/// SpriteKit scene for match end celebration
class MatchEndCelebrationScene: SKScene {
    private let didWin: Bool
    private let opponentName: String
    private let buttonTopY: CGFloat
    private var owl: SKSpriteNode?

    init(size: CGSize, didWin: Bool, opponentName: String, buttonTopY: CGFloat) {
        self.didWin = didWin
        self.opponentName = opponentName
        self.buttonTopY = buttonTopY
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        self.didWin = true
        self.opponentName = String(localized: "Opponent")
        self.buttonTopY = 150
        super.init(coder: aDecoder)
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)

        // Dark blue background
        backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.15, alpha: 1.0)

        // Add text labels first (lower zPosition so fireworks appear in front)
        setupTextLabels()

        if didWin {
            setupWinCelebration()
        } else {
            setupLoseCelebration()
        }
    }

    private func setupTextLabels() {
        // "YOU WIN!" or "YOU LOSE" label - low zPosition so fireworks appear in front
        let resultLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        resultLabel.text = didWin ? String(localized: "YOU WIN!") : String(localized: "YOU LOSE")
        resultLabel.fontSize = 52
        resultLabel.fontColor = didWin ? .green : .red
        resultLabel.position = CGPoint(x: frame.midX, y: frame.midY + 120)
        resultLabel.zPosition = 50
        resultLabel.alpha = 0

        // Add glow effect
        let glowLabel = resultLabel.copy() as! SKLabelNode
        glowLabel.fontColor = (didWin ? UIColor.green : UIColor.red).withAlphaComponent(0.5)
        glowLabel.position = CGPoint(x: frame.midX + 2, y: frame.midY + 118)
        glowLabel.zPosition = 49
        glowLabel.alpha = 0

        addChild(glowLabel)
        addChild(resultLabel)

        // "vs Opponent" label
        let vsLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        vsLabel.text = String(localized: "vs \(opponentName)")
        vsLabel.fontSize = 22
        vsLabel.fontColor = UIColor.white.withAlphaComponent(0.8)
        vsLabel.position = CGPoint(x: frame.midX, y: frame.midY + 70)
        vsLabel.zPosition = 50
        vsLabel.alpha = 0
        addChild(vsLabel)

        // Animate labels in
        let fadeIn = SKAction.fadeIn(withDuration: 0.4)

        // Scale animation - start small, end at normal size
        resultLabel.setScale(0.5)
        glowLabel.setScale(0.5)

        let scaleUp = SKAction.scale(to: 1.0, duration: 0.4)

        resultLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.3),
            SKAction.group([fadeIn, scaleUp])
        ]))

        glowLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.3),
            SKAction.group([fadeIn, scaleUp.copy() as! SKAction])
        ]))

        vsLabel.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.5),
            fadeIn
        ]))
    }

    private func setupWinCelebration() {
        // Create multiple fireworks sequences (zPosition 1000 - in front of text)
        FireworksNode.createFireworksCelebration(for: .platinum, in: self)

        // Add happy owl in center (below text)
        let owl = SKSpriteNode(imageNamed: "bird_1")
        owl.position = CGPoint(x: frame.midX, y: frame.midY - 20)
        owl.setScale(2.0)
        owl.zPosition = 100

        // Flapping animation
        let textures = [
            SKTexture(imageNamed: "bird_1"),
            SKTexture(imageNamed: "bird_2"),
            SKTexture(imageNamed: "bird_3")
        ]
        let flap = SKAction.animate(with: textures, timePerFrame: 0.15)
        owl.run(SKAction.repeatForever(flap))

        // Gentle bobbing
        let bob = SKAction.sequence([
            SKAction.moveBy(x: 0, y: 15, duration: 0.5),
            SKAction.moveBy(x: 0, y: -15, duration: 0.5)
        ])
        owl.run(SKAction.repeatForever(bob))

        addChild(owl)
    }

    private func setupLoseCelebration() {
        // Create owl that falls to floor
        let owl = SKSpriteNode(imageNamed: "bird_1")
        owl.position = CGPoint(x: frame.midX, y: frame.midY)
        owl.setScale(2.0)
        owl.zPosition = 100
        self.owl = owl
        addChild(owl)

        // Play death sound
        run(SKAction.playSoundFileNamed("TechyOwlFlyerEnd.mp3", waitForCompletion: false))

        // Bird lands on top of the continue button
        // buttonTopY is calculated from SwiftUI and passed in, accounting for safe areas
        let birdHalfHeight = (owl.size.height * 2.0) / 2  // owl is at 2.0 scale
        let landingY = buttonTopY + birdHalfHeight
        let fallDuration: TimeInterval = 0.8

        let fall = SKAction.moveTo(y: landingY, duration: fallDuration)
        fall.timingMode = .easeIn

        let rotate = SKAction.rotate(byAngle: -.pi * 2, duration: fallDuration)
        rotate.timingMode = .easeIn

        // After landing, lay flat (upside down, like crashed)
        let layFlat = SKAction.rotate(toAngle: .pi, duration: 0.15)
        layFlat.timingMode = .easeOut

        // Small squish effect on impact
        let squish = SKAction.sequence([
            SKAction.scaleY(to: 1.6, duration: 0.05),
            SKAction.scaleY(to: 2.0, duration: 0.1)
        ])

        owl.run(SKAction.sequence([
            SKAction.group([fall, rotate]),
            SKAction.group([layFlat, squish])
        ]))
    }
}

#Preview("Attack Menu") {
    AttackMenuView()
}

#Preview("Match Loss Notification") {
    MatchEndCelebrationView(
        opponentName: "TestOpponent",
        didWin: false,
        onDismiss: { print("Dismissed") }
    )
}

#Preview("Match Win Notification") {
    MatchEndCelebrationView(
        opponentName: "TestOpponent",
        didWin: true,
        onDismiss: { print("Dismissed") }
    )
}
