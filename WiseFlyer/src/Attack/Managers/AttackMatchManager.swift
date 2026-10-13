//
//  AttackMatchManager.swift
//  WiseFlyer
//
//  Manages Wise Flyer Attack multiplayer matches using GameCenter's
//  GKTurnBasedMatch API for asynchronous turn-based gameplay.
//

import Foundation
import GameKit
import UIKit

// MARK: - Delegate Protocol

/// Delegate for Attack match events
protocol AttackMatchManagerDelegate: AnyObject {
    /// Called when a match is received (new or loaded)
    func matchManager(_ manager: AttackMatchManager, didReceiveMatch match: AttackMatch)

    /// Called when an error occurs
    func matchManager(_ manager: AttackMatchManager, didFailWithError error: Error)

    /// Called when a player wants to quit a match
    func matchManager(_ manager: AttackMatchManager, playerWantsToQuit match: GKTurnBasedMatch)

    /// Called when it becomes the local player's turn
    func matchManager(_ manager: AttackMatchManager, isNowPlayerTurn match: AttackMatch)
}

// MARK: - Attack Match Manager

/// Singleton manager for Wise Flyer Attack multiplayer matches.
class AttackMatchManager: NSObject {

    // MARK: - Singleton

    static let shared = AttackMatchManager()

    // MARK: - Properties

    /// Delegate for match events
    weak var delegate: AttackMatchManagerDelegate?

    /// Currently active GameKit match
    private(set) var currentGKMatch: GKTurnBasedMatch?

    /// Currently active decoded match
    private(set) var currentMatch: AttackMatch?

    /// Store backing the submission tracking below. Always `.standard` in the
    /// app; tests point it at an isolated suite (testability seam only).
    var submissionDefaults: UserDefaults = .standard

    /// Track matches where we've submitted (persisted to survive app restarts)
    /// Key format: matchID -> roundNumber we submitted for
    private var submittedMatchRounds: [String: Int] {
        get {
            submissionDefaults.dictionary(forKey: "AttackSubmittedRounds") as? [String: Int] ?? [:]
        }
        set {
            submissionDefaults.set(newValue, forKey: "AttackSubmittedRounds")
        }
    }

    /// Whether the manager is ready (player authenticated)
    var isReady: Bool {
        return isAuthenticatedProvider()
    }

    // MARK: - GameKit Seams
    // Each defaults to the real GameKit call; tests substitute canned data so
    // the orchestration can run without an authenticated Game Center session.

    /// Whether the local player is authenticated.
    var isAuthenticatedProvider: () -> Bool = { GKLocalPlayer.local.isAuthenticated }

    /// The local player's gamePlayerID.
    var localPlayerIDProvider: () -> String = { AttackMatch.localPlayerIDProvider() }

    /// `GKTurnBasedMatch.find(for:)`.
    var findMatchProvider: (GKMatchRequest, @escaping (GKTurnBasedMatch?, Error?) -> Void) -> Void = { request, completion in
        GKTurnBasedMatch.find(for: request, withCompletionHandler: completion)
    }

    /// `GKTurnBasedMatch.load(withID:)`.
    var loadMatchProvider: (String, @escaping (GKTurnBasedMatch?, Error?) -> Void) -> Void = { id, completion in
        GKTurnBasedMatch.load(withID: id, withCompletionHandler: completion)
    }

    /// `GKTurnBasedMatch.loadMatches`.
    var loadMatchesProvider: (@escaping ([GKTurnBasedMatch]?, Error?) -> Void) -> Void = { completion in
        GKTurnBasedMatch.loadMatches(completionHandler: completion)
    }

    /// Check if we've already submitted for this match's current round locally
    func hasLocallySubmitted(matchID: String, roundNumber: Int) -> Bool {
        return submittedMatchRounds[matchID] == roundNumber
    }

    /// Mark that we've submitted for a match round (persisted)
    func markAsSubmitted(matchID: String, roundNumber: Int) {
        var current = submittedMatchRounds
        current[matchID] = roundNumber
        submittedMatchRounds = current
    }

    /// Clear submission tracking for a match (when opponent plays)
    func clearSubmissionTracking(matchID: String) {
        var current = submittedMatchRounds
        current.removeValue(forKey: matchID)
        submittedMatchRounds = current
    }

    /// Clear all submission tracking for ended/abandoned matches
    func cleanupSubmissionTracking(activeMatchIDs: Set<String>) {
        var current = submittedMatchRounds
        for matchID in current.keys where !activeMatchIDs.contains(matchID) {
            current.removeValue(forKey: matchID)
        }
        submittedMatchRounds = current
    }

    // MARK: - Initialization

    private override init() {
        super.init()
    }

    /// Register for turn-based match notifications
    func registerForEvents() {
        GKLocalPlayer.local.register(self)
        #if DEBUG
        print("🎮 AttackMatchManager registered for events")
        #endif
    }

    // MARK: - Find/Create Match

    /// Show the turn-based matchmaker UI
    func findMatch() {
        guard isReady else {
            delegate?.matchManager(self, didFailWithError: AttackMatchError.notAuthenticated)
            return
        }

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.inviteMessage = String(localized: "Let's play Wise Flyer Attack! Can you beat my score?")

        let viewController = GKTurnBasedMatchmakerViewController(matchRequest: request)
        viewController.turnBasedMatchmakerDelegate = self

        presentViewController(viewController)
    }

    /// Create a match and get the match ID (for iMessage integration)
    /// - Parameter completion: Called with match ID on success
    func createMatch(completion: @escaping (String?) -> Void) {
        guard isReady else {
            completion(nil)
            return
        }

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2

        findMatchProvider(request) { [weak self] match, error in
            if let match = match {
                self?.handleNewMatch(match)
                completion(match.matchID)
            } else {
                completion(nil)
            }
        }
    }

    /// Load a specific match by ID (for deep linking)
    /// - Parameters:
    ///   - matchID: The match ID to load
    ///   - completion: Called with the decoded match or nil
    func loadMatch(id matchID: String, completion: @escaping (AttackMatch?) -> Void) {
        loadMatchProvider(matchID) { [weak self] match, error in
            guard let match = match, let self = self else {
                completion(nil)
                return
            }

            self.currentGKMatch = match

            if let data = match.matchData, !data.isEmpty {
                do {
                    let attackMatch = try AttackMatchCoder.decode(data)
                    self.currentMatch = attackMatch
                    completion(attackMatch)
                } catch {
                    completion(nil)
                }
            } else {
                completion(nil)
            }
        }
    }

    /// Set the current match for gameplay (called when opening a match from menu)
    /// This loads the GKTurnBasedMatch and re-decodes the match data to ensure freshness
    /// Also syncs player turn state from GameCenter's currentParticipant
    /// - Parameters:
    ///   - attackMatch: The decoded AttackMatch (used as fallback if no data in GKMatch)
    ///   - completion: Called when the GKMatch is loaded and set, returns the updated match
    func setCurrentMatch(_ attackMatch: AttackMatch, completion: @escaping (Bool) -> Void) {
        #if DEBUG
        print("🎮 Setting current match: \(attackMatch.matchID.prefix(8))...")
        #endif

        loadMatchProvider(attackMatch.matchID) { [weak self] gkMatch, error in
            guard let self = self, let gkMatch = gkMatch else {
                #if DEBUG
                print("❌ Failed to load GKMatch: \(error?.localizedDescription ?? "unknown")")
                #endif
                completion(false)
                return
            }

            self.currentGKMatch = gkMatch

            // Re-decode match data from GameCenter to ensure we have the latest
            // This is critical to avoid stale round/ghost data
            var freshMatch: AttackMatch
            if let data = gkMatch.matchData, !data.isEmpty,
               let decodedMatch = try? AttackMatchCoder.decode(data) {
                freshMatch = decodedMatch
                #if DEBUG
                print("✅ Re-decoded fresh match data from GameCenter")
                #endif
            } else {
                // Fallback to passed match if no data in GameCenter
                freshMatch = attackMatch
                #if DEBUG
                print("⚠️ Using passed match data (no fresh data in GameCenter)")
                #endif
            }

            // Sync player turn state from GameCenter
            freshMatch = self.updatePlayersFromGKMatch(freshMatch, gkMatch: gkMatch)
            self.currentMatch = freshMatch

            #if DEBUG
            print("✅ Current match set: round \(freshMatch.currentRoundNumber), \(freshMatch.currentRound?.attempts.count ?? 0) attempts")
            #endif
            completion(true)
        }
    }

    /// Load all active matches for the current player
    func loadActiveMatches(completion: @escaping ([AttackMatch]) -> Void) {
        loadMatchesProvider { [weak self] matches, error in
            guard let self = self, let matches = matches else {
                #if DEBUG
                print("🎮 loadActiveMatches: no matches or error: \(error?.localizedDescription ?? "nil")")
                #endif
                completion([])
                return
            }

            #if DEBUG
            print("🎮 Loading \(matches.count) matches from GameCenter...")
            #endif
            var attackMatches: [AttackMatch] = []

            let localPlayerID = localPlayerIDProvider()

            for match in matches {
                #if DEBUG
                print("🎮 Match \(match.matchID):")
                print("   - Status: \(match.status.rawValue)")
                print("   - Participants: \(match.participants.count)")
                #endif
                for (i, p) in match.participants.enumerated() {
                    #if DEBUG
                    print("     [\(i)] player: \(p.player?.displayName ?? "nil") (\(p.player?.gamePlayerID ?? "nil")), status: \(p.status.rawValue)")
                    #endif
                }
                #if DEBUG
                print("   - Current participant: \(match.currentParticipant?.player?.displayName ?? "nil")")
                print("   - Has match data: \(match.matchData?.isEmpty == false)")
                #endif

                // Skip ended matches
                if match.status == .ended {
                    #if DEBUG
                    print("   ⏭️ Skipping ended match")
                    #endif
                    continue
                }

                // Skip matches where local player has quit or declined
                let localParticipant = match.participants.first { $0.player?.gamePlayerID == localPlayerID }
                if let status = localParticipant?.status {
                    // Status values: unknown=0, invited=1, declined=2, matching=3, active=4, done=5
                    if status == .declined {
                        #if DEBUG
                        print("   ⏭️ Skipping - local player declined")
                        #endif
                        continue
                    }
                }

                // Check if local player's matchOutcome indicates they quit
                if let outcome = localParticipant?.matchOutcome, outcome == .quit {
                    #if DEBUG
                    print("   ⏭️ Skipping - local player quit")
                    #endif
                    continue
                }

                if let data = match.matchData, !data.isEmpty {
                    // Existing match with saved data
                    if var attackMatch = try? AttackMatchCoder.decode(data) {
                        // Update players from GKTurnBasedMatch in case they weren't all resolved when saved
                        attackMatch = self.updatePlayersFromGKMatch(attackMatch, gkMatch: match)

                        // Clear submission tracking if round has advanced
                        // (opponent played and new round started)
                        let trackedRound = self.submittedMatchRounds[attackMatch.matchID]
                        if let tracked = trackedRound, tracked != attackMatch.currentRoundNumber {
                            #if DEBUG
                            print("🔄 Round advanced from \(tracked) to \(attackMatch.currentRoundNumber) - clearing submission tracking")
                            #endif
                            self.clearSubmissionTracking(matchID: attackMatch.matchID)
                        }

                        attackMatches.append(attackMatch)
                    }
                } else {
                    // Match with no data yet - create initial state
                    // Only include if match status is open/matching
                    if match.status == .open || match.status == .matching {
                        let attackMatch = self.createNewMatch(gkMatch: match)
                        attackMatches.append(attackMatch)
                    }
                }
            }

            #if DEBUG
            print("🎮 Loaded \(attackMatches.count) active matches from \(matches.count) total")
            #endif

            // Cleanup stale submission tracking for ended/abandoned matches
            let activeMatchIDs = Set(attackMatches.map { $0.matchID })
            self.cleanupSubmissionTracking(activeMatchIDs: activeMatchIDs)

            completion(attackMatches)
        }
    }

    // MARK: - Player Sync

    /// Updates the players in an AttackMatch from the GKTurnBasedMatch participants
    /// This ensures all resolved players are included even if they weren't when the match was saved
    /// Also syncs isCurrentTurn based on GameCenter's currentParticipant
    func updatePlayersFromGKMatch(_ attackMatch: AttackMatch, gkMatch: GKTurnBasedMatch) -> AttackMatch {
        var updatedMatch = attackMatch
        let currentParticipantID = gkMatch.currentParticipant?.player?.gamePlayerID

        #if DEBUG
        print("🔧 Updating match from GK data:")
        print("   - Current round number: \(attackMatch.currentRoundNumber)")
        print("   - Rounds count: \(attackMatch.rounds.count)")
        print("   - Rounds: \(attackMatch.rounds.map { "Round \($0.roundNumber)" })")
        print("   - GK currentParticipant: \(currentParticipantID ?? "nil")")
        #endif

        // Remove any placeholder players (those with IDs starting with "pending_")
        updatedMatch.players.removeAll { $0.playerID.hasPrefix("pending_") }

        // Build a set of existing real player IDs
        let existingPlayerIDs = Set(updatedMatch.players.map { $0.playerID })

        // Update isCurrentTurn for existing players based on GameCenter's currentParticipant
        // This is critical when SKATE rules change who goes first between rounds
        for i in 0..<updatedMatch.players.count {
            let player = updatedMatch.players[i]
            let shouldBeCurrentTurn = player.playerID == currentParticipantID
            if player.isCurrentTurn != shouldBeCurrentTurn {
                #if DEBUG
                print("🔄 Updating isCurrentTurn for \(player.displayName): \(player.isCurrentTurn) → \(shouldBeCurrentTurn)")
                #endif
                updatedMatch.players[i].isCurrentTurn = shouldBeCurrentTurn
            }
        }

        // Add any missing players from GKTurnBasedMatch participants
        for participant in gkMatch.participants {
            if let player = participant.player {
                if !existingPlayerIDs.contains(player.gamePlayerID) {
                    // This player is missing from the saved match data - add them
                    let isCurrentTurn = player.gamePlayerID == currentParticipantID
                    let newPlayer = AttackPlayer(
                        playerID: player.gamePlayerID,
                        displayName: player.displayName,
                        letters: [],
                        isCurrentTurn: isCurrentTurn
                    )
                    updatedMatch.players.append(newPlayer)
                    #if DEBUG
                    print("🎮 Added missing player: \(player.displayName) (\(player.gamePlayerID))")
                    #endif
                }
            }
        }

        // Ensure we have at least one round
        if updatedMatch.rounds.isEmpty {
            #if DEBUG
            print("⚠️ Match has no rounds - creating round 1")
            #endif
            let firstRound = AttackRound(
                roundNumber: 1,
                seed: SeededRandom.generateSeed(),
                attempts: [],
                scoreToBeat: nil
            )
            updatedMatch.rounds.append(firstRound)
            updatedMatch.currentRoundNumber = 1
        }

        // Fix round numbers if they don't match currentRoundNumber
        // (This can happen if rounds were serialized incorrectly)
        if updatedMatch.currentRound == nil && !updatedMatch.rounds.isEmpty {
            #if DEBUG
            print("⚠️ Current round not found - fixing round numbers")
            #endif
            // Renumber rounds sequentially
            for i in 0..<updatedMatch.rounds.count {
                updatedMatch.rounds[i] = AttackRound(
                    roundNumber: i + 1,
                    seed: updatedMatch.rounds[i].seed,
                    attempts: updatedMatch.rounds[i].attempts,
                    scoreToBeat: updatedMatch.rounds[i].scoreToBeat
                )
            }
            // Set currentRoundNumber to the last round
            updatedMatch.currentRoundNumber = updatedMatch.rounds.count
            #if DEBUG
            print("   - Fixed to \(updatedMatch.rounds.count) rounds, current: \(updatedMatch.currentRoundNumber)")
            #endif
        }

        return updatedMatch
    }

    // MARK: - Match Handling

    func handleNewMatch(_ gkMatch: GKTurnBasedMatch) {
        currentGKMatch = gkMatch

        if let existingData = gkMatch.matchData, !existingData.isEmpty {
            // Existing match - decode state
            do {
                var attackMatch = try AttackMatchCoder.decode(existingData)
                // Update players from GKTurnBasedMatch in case they weren't all resolved when saved
                attackMatch = updatePlayersFromGKMatch(attackMatch, gkMatch: gkMatch)
                currentMatch = attackMatch
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            } catch {
                delegate?.matchManager(self, didFailWithError: error)
            }
        } else {
            // New match - create initial state (don't save until player submits their score)
            let attackMatch = createNewMatch(gkMatch: gkMatch)
            currentMatch = attackMatch
            // NOTE: Don't call saveAndAdvanceTurn here - wait for player to submit their score
            delegate?.matchManager(self, didReceiveMatch: attackMatch)
        }
    }

    func createNewMatch(gkMatch: GKTurnBasedMatch) -> AttackMatch {
        // Determine whose turn it is based on GameCenter's currentParticipant
        let currentParticipantID = gkMatch.currentParticipant?.player?.gamePlayerID

        #if DEBUG
        print("🎮 Creating new match:")
        print("   - Local player ID: \(localPlayerIDProvider())")
        print("   - Current participant ID: \(currentParticipantID ?? "nil")")
        print("   - Participant count: \(gkMatch.participants.count)")
        #endif

        var players: [AttackPlayer] = []
        for (index, participant) in gkMatch.participants.enumerated() {
            if let player = participant.player {
                // Resolved player
                let isCurrentTurn = player.gamePlayerID == currentParticipantID
                #if DEBUG
                print("   - Participant \(index): \(player.displayName) (\(player.gamePlayerID)), isCurrentTurn: \(isCurrentTurn)")
                #endif
                players.append(AttackPlayer(
                    playerID: player.gamePlayerID,
                    displayName: player.displayName,
                    letters: [],
                    isCurrentTurn: isCurrentTurn
                ))
            } else {
                // Unresolved participant - use placeholder (will be updated when they join)
                #if DEBUG
                print("   - Participant \(index): UNRESOLVED")
                #endif
                let placeholderID = "pending_\(index)"
                players.append(AttackPlayer(
                    playerID: placeholderID,
                    displayName: "Waiting...",
                    letters: [],
                    isCurrentTurn: false
                ))
            }
        }

        // If current participant is the local player, it's our turn
        let isOurTurn = currentParticipantID == localPlayerIDProvider()
        #if DEBUG
        print("   - Is our turn: \(isOurTurn)")
        #endif

        // First player generates seed for round 1
        let firstRound = AttackRound(
            roundNumber: 1,
            seed: SeededRandom.generateSeed(),
            attempts: [],
            scoreToBeat: nil
        )

        return AttackMatch(
            matchID: gkMatch.matchID,
            createdAt: Date(),
            currentRoundNumber: 1,
            players: players,
            rounds: [firstRound],
            status: .active
        )
    }

    // MARK: - Turn Management

    /// Maximum plausible score for validation
    private static let maxPlausibleScore = 9999

    /// True when a submitted score is inside the plausible 0...9999 range.
    static func isPlausibleScore(_ score: Int) -> Bool {
        score >= 0 && score <= maxPlausibleScore
    }

    /// Submit the current player's round attempt
    /// - Parameters:
    ///   - score: Score achieved
    ///   - ghostData: Ghost replay data for this attempt
    func submitRoundAttempt(score: Int, ghostData: GhostReplayData) {
        // Validate score is within plausible range
        guard Self.isPlausibleScore(score) else {
            #if DEBUG
            print("🔴 Rejected implausible score: \(score)")
            #endif
            return
        }

        // Cross-validate score with ghost replay data
        guard ghostData.finalScore == score else {
            #if DEBUG
            print("🔴 Score mismatch: submitted \(score), ghost says \(ghostData.finalScore)")
            #endif
            return
        }

        guard var currentMatch = currentMatch,
              currentGKMatch != nil else {
            #if DEBUG
            print("❌ Cannot submit: no active match")
            #endif
            return
        }

        let localPlayerID = localPlayerIDProvider()

        // Find current round index (use last round)
        guard !currentMatch.rounds.isEmpty else {
            #if DEBUG
            print("❌ Cannot submit: no current round")
            #endif
            return
        }

        let roundIndex = currentMatch.rounds.count - 1
        var currentRound = currentMatch.rounds[roundIndex]

        // Capture the round number we're submitting for BEFORE processRoundEnd may change it
        let submittedRoundNumber = currentMatch.currentRoundNumber

        // Create attempt
        let attempt = RoundAttempt(
            playerID: localPlayerID,
            score: score,
            ghostData: ghostData,
            timestamp: Date(),
            isComplete: true
        )

        currentRound.attempts.append(attempt)

        // Process based on attempt count
        if currentRound.attempts.count == 1 {
            // First attempt - set score to beat
            currentRound.scoreToBeat = score
            #if DEBUG
            print("📊 First attempt complete - Score to beat: \(score)")
            #endif

            // Update the round in match BEFORE any new rounds are added
            currentMatch.rounds[roundIndex] = currentRound
        } else {
            // Second attempt - update round first, then process round end
            currentMatch.rounds[roundIndex] = currentRound

            // Determine letter assignment and potentially start new round
            processRoundEnd(&currentMatch, round: &currentRound)
        }

        // Save the match state
        self.currentMatch = currentMatch

        // Track that we've submitted for the round we just played (not the new round)
        // This prevents replaying the same round if the async save is slow
        markAsSubmitted(matchID: currentMatch.matchID, roundNumber: submittedRoundNumber)
        #if DEBUG
        print("📝 Marked round \(submittedRoundNumber) as submitted for match \(currentMatch.matchID.prefix(8))")
        #endif

        // Advance turn
        saveAndAdvanceTurn(match: currentMatch)
    }

    func processRoundEnd(_ match: inout AttackMatch, round: inout AttackRound) {
        guard round.attempts.count == 2 else { return }

        let firstAttempt = round.attempts[0]
        let secondAttempt = round.attempts[1]

        // Determine who gets a letter
        let loserID: String?
        if secondAttempt.score < firstAttempt.score {
            loserID = secondAttempt.playerID
            #if DEBUG
            print("📉 Second player failed to beat score")
            #endif
        } else if secondAttempt.score > firstAttempt.score {
            loserID = firstAttempt.playerID
            #if DEBUG
            print("📈 Second player beat the score!")
            #endif
        } else {
            loserID = nil
            #if DEBUG
            print("🤝 Tie - no letter assigned")
            #endif
        }

        // Assign letter if there's a loser
        if let loserID = loserID {
            match.assignLetter(to: loserID)
        }

        // Check for match completion
        match.checkForMatchEnd()

        // If match continues, start new round
        // SKATE rules: loser goes first (sets the score) in the next round
        // On tie, the first player (score setter) goes first again
        if match.status == .active {
            let firstPlayerNextRound: String
            if let loserID = loserID {
                // Loser sets the score next round
                firstPlayerNextRound = loserID
                #if DEBUG
                print("🔄 Loser (\(loserID)) goes first next round")
                #endif
            } else {
                // Tie - first player goes first again
                firstPlayerNextRound = firstAttempt.playerID
                #if DEBUG
                print("🔄 Tie - same player (\(firstAttempt.playerID)) goes first again")
                #endif
            }
            match.startNewRound(firstPlayerID: firstPlayerNextRound)
        }
    }

    func saveAndAdvanceTurn(match: AttackMatch) {
        guard let gkMatch = currentGKMatch else { return }

        do {
            let data = try AttackMatchCoder.encode(match)

            if match.status == .completed {
                // Set matchOutcome for each participant before ending
                let loserID = match.loser()?.playerID
                let winnerID = match.winner()?.playerID

                for participant in gkMatch.participants {
                    if let playerID = participant.player?.gamePlayerID {
                        if playerID == winnerID {
                            participant.matchOutcome = .won
                        } else if playerID == loserID {
                            participant.matchOutcome = .lost
                        } else {
                            participant.matchOutcome = .tied
                        }
                    } else {
                        // Unresolved player - mark as quit/none
                        participant.matchOutcome = .none
                    }
                }

                #if DEBUG
                print("🏆 Ending match - Winner: \(match.winner()?.displayName ?? "nil"), Loser: \(match.loser()?.displayName ?? "nil")")
                #endif

                // End the match
                gkMatch.endMatchInTurn(
                    withMatch: data,
                    completionHandler: { [weak self] error in
                        if let error = error {
                            #if DEBUG
                            print("❌ Failed to end match: \(error.localizedDescription)")
                            #endif
                            self?.delegate?.matchManager(self!, didFailWithError: error)
                        } else {
                            #if DEBUG
                            print("🏆 Match ended successfully")
                            #endif
                        }
                    }
                )
            } else {
                // Determine who should play next based on the current round state
                // - If current round needs second player → pass to opponent
                // - If new round was created → pass to whoever goes first (the loser, or same player on tie)
                let nextPlayerID: String
                if let currentRound = match.currentRound {
                    if currentRound.attempts.isEmpty {
                        // New round with no attempts - find who should go first
                        // Check which player is marked as current turn
                        if let firstPlayer = match.players.first(where: { $0.isCurrentTurn }) {
                            nextPlayerID = firstPlayer.playerID
                            #if DEBUG
                            print("🔄 New round - passing to first player: \(firstPlayer.displayName)")
                            #endif
                        } else {
                            // Fallback: pass to opponent
                            nextPlayerID = match.opponentPlayer()?.playerID ?? ""
                            #if DEBUG
                            print("🔄 New round - fallback to opponent")
                            #endif
                        }
                    } else if currentRound.attempts.count == 1 {
                        // First player done, pass to second player (opponent)
                        nextPlayerID = match.opponentPlayer()?.playerID ?? ""
                        #if DEBUG
                        print("🔄 First player done - passing to opponent to try to beat")
                        #endif
                    } else {
                        // Shouldn't happen (round complete = new round created)
                        nextPlayerID = match.opponentPlayer()?.playerID ?? ""
                    }
                } else {
                    nextPlayerID = match.opponentPlayer()?.playerID ?? ""
                }

                // Find the GK participant for the next player
                let nextParticipants = gkMatch.participants.filter {
                    $0.player?.gamePlayerID == nextPlayerID
                }

                // If we couldn't find the player, fall back to opponent
                let finalNextParticipants = nextParticipants.isEmpty
                    ? gkMatch.participants.filter { $0.player?.gamePlayerID != localPlayerIDProvider() }
                    : nextParticipants

                gkMatch.endTurn(
                    withNextParticipants: finalNextParticipants,
                    turnTimeout: GKTurnTimeoutDefault,
                    match: data,
                    completionHandler: { [weak self] error in
                        if let error = error {
                            self?.delegate?.matchManager(self!, didFailWithError: error)
                        } else {
                            #if DEBUG
                            print("➡️ Turn ended, passed to next player")
                            #endif
                        }
                    }
                )
            }
        } catch {
            delegate?.matchManager(self, didFailWithError: error)
        }
    }

    // MARK: - Match Actions

    /// Quit the current match
    func quitCurrentMatch() {
        guard let gkMatch = currentGKMatch else { return }

        // If it's our turn, end match. Otherwise, just quit.
        if gkMatch.currentParticipant?.player?.gamePlayerID == localPlayerIDProvider() {
            gkMatch.participantQuitInTurn(
                with: .quit,
                nextParticipants: gkMatch.participants.filter {
                    $0.player?.gamePlayerID != localPlayerIDProvider()
                },
                turnTimeout: GKTurnTimeoutDefault,
                match: gkMatch.matchData ?? Data(),
                completionHandler: nil
            )
        } else {
            gkMatch.participantQuitOutOfTurn(with: .quit, withCompletionHandler: nil)
        }

        currentGKMatch = nil
        currentMatch = nil
    }

    /// Force remove/end all stuck matches (for cleanup)
    func cleanupAllMatches(completion: @escaping (Int) -> Void) {
        loadMatchesProvider { [weak self] matches, error in
            guard let self = self, let matches = matches else {
                #if DEBUG
                print("❌ Failed to load matches for cleanup: \(error?.localizedDescription ?? "unknown")")
                #endif
                completion(0)
                return
            }

            let localPlayerID = localPlayerIDProvider()
            var cleanedCount = 0
            let group = DispatchGroup()

            #if DEBUG
            print("🧹 Attempting to clean up \(matches.count) matches...")
            #endif

            for match in matches {
                // Skip already ended matches
                if match.status == .ended {
                    #if DEBUG
                    print("⏭️ Skipping ended match: \(match.matchID)")
                    #endif
                    continue
                }

                group.enter()

                // Set all participants to quit outcome
                for participant in match.participants {
                    participant.matchOutcome = .quit
                }

                // Determine the best cleanup approach
                let isOurTurn = match.currentParticipant?.player?.gamePlayerID == localPlayerID
                let hasCurrentParticipant = match.currentParticipant != nil

                #if DEBUG
                print("🔍 Match \(match.matchID.prefix(8))...: isOurTurn=\(isOurTurn), hasCurrentParticipant=\(hasCurrentParticipant), status=\(match.status.rawValue)")
                #endif

                if isOurTurn {
                    // It's our turn - try to quit in turn
                    let nextParticipants = match.participants.filter { $0.player?.gamePlayerID != localPlayerID }
                    match.participantQuitInTurn(
                        with: .quit,
                        nextParticipants: nextParticipants,
                        turnTimeout: 0,
                        match: match.matchData ?? Data()
                    ) { error in
                        if error == nil {
                            cleanedCount += 1
                            #if DEBUG
                            print("✅ Cleaned up match (in turn): \(match.matchID)")
                            #endif
                            group.leave()
                        } else {
                            #if DEBUG
                            print("⚠️ Failed quitInTurn for \(match.matchID): \(error?.localizedDescription ?? ""), trying remove...")
                            #endif
                            // Try to remove the match entirely as fallback
                            match.remove { removeError in
                                if removeError == nil {
                                    cleanedCount += 1
                                    #if DEBUG
                                    print("✅ Removed match: \(match.matchID)")
                                    #endif
                                } else {
                                    #if DEBUG
                                    print("❌ Failed to remove match \(match.matchID): \(removeError?.localizedDescription ?? "")")
                                    #endif
                                }
                                group.leave()
                            }
                        }
                    }
                } else if hasCurrentParticipant {
                    // Not our turn but has a current participant - quit out of turn
                    match.participantQuitOutOfTurn(with: .quit) { error in
                        if error == nil {
                            cleanedCount += 1
                            #if DEBUG
                            print("✅ Cleaned up match (out of turn): \(match.matchID)")
                            #endif
                            group.leave()
                        } else {
                            #if DEBUG
                            print("⚠️ Failed quitOutOfTurn for \(match.matchID): \(error?.localizedDescription ?? ""), trying remove...")
                            #endif
                            // Try to remove the match entirely as fallback
                            match.remove { removeError in
                                if removeError == nil {
                                    cleanedCount += 1
                                    #if DEBUG
                                    print("✅ Removed match: \(match.matchID)")
                                    #endif
                                } else {
                                    #if DEBUG
                                    print("❌ Failed to remove match \(match.matchID): \(removeError?.localizedDescription ?? "")")
                                    #endif
                                }
                                group.leave()
                            }
                        }
                    }
                } else {
                    // No current participant - try to remove directly
                    #if DEBUG
                    print("🔧 Match has no current participant, trying remove...")
                    #endif
                    match.remove { error in
                        if error == nil {
                            cleanedCount += 1
                            #if DEBUG
                            print("✅ Removed orphan match: \(match.matchID)")
                            #endif
                        } else {
                            #if DEBUG
                            print("❌ Failed to remove orphan match \(match.matchID): \(error?.localizedDescription ?? "")")
                            #endif
                        }
                        group.leave()
                    }
                }
            }

            group.notify(queue: .main) {
                // Clear all local submission tracking
                self.submittedMatchRounds = [:]
                #if DEBUG
                print("🧹 Cleanup complete: \(cleanedCount) matches cleaned, submission tracking cleared")
                #endif
                completion(cleanedCount)
            }
        }
    }

    /// Quit a specific match by ID
    func quitMatch(matchID: String, completion: @escaping (Bool) -> Void) {
        // Clear local submission tracking for this match
        clearSubmissionTracking(matchID: matchID)

        loadMatchProvider(matchID) { match, error in
            guard let match = match else {
                #if DEBUG
                print("❌ Could not load match to quit: \(error?.localizedDescription ?? "unknown")")
                #endif
                completion(false)
                return
            }

            let localPlayerID = self.localPlayerIDProvider()
            let isOurTurn = match.currentParticipant?.player?.gamePlayerID == localPlayerID

            // Helper to try remove as fallback
            let tryRemove: () -> Void = {
                match.remove { removeError in
                    if removeError == nil {
                        #if DEBUG
                        print("✅ Removed match: \(matchID)")
                        #endif
                        completion(true)
                    } else {
                        #if DEBUG
                        print("❌ Failed to remove match: \(removeError?.localizedDescription ?? "")")
                        #endif
                        completion(false)
                    }
                }
            }

            if isOurTurn {
                match.participantQuitInTurn(
                    with: .quit,
                    nextParticipants: match.participants.filter {
                        $0.player?.gamePlayerID != localPlayerID
                    },
                    turnTimeout: GKTurnTimeoutDefault,
                    match: match.matchData ?? Data()
                ) { error in
                    if error == nil {
                        #if DEBUG
                        print("✅ Quit match successfully (in turn)")
                        #endif
                        completion(true)
                    } else {
                        #if DEBUG
                        print("⚠️ Failed to quit in turn: \(error?.localizedDescription ?? ""), trying remove...")
                        #endif
                        tryRemove()
                    }
                }
            } else {
                match.participantQuitOutOfTurn(with: .quit) { error in
                    if error == nil {
                        #if DEBUG
                        print("✅ Quit match successfully (out of turn)")
                        #endif
                        completion(true)
                    } else {
                        #if DEBUG
                        print("⚠️ Failed to quit out of turn: \(error?.localizedDescription ?? ""), trying remove...")
                        #endif
                        tryRemove()
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func presentViewController(_ viewController: UIViewController) {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootVC = windowScene.windows.first?.rootViewController else {
            #if DEBUG
            print("❌ Could not find root view controller")
            #endif
            return
        }

        // Find the topmost presented view controller
        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }

        topVC.present(viewController, animated: true)
    }
}

// MARK: - GKTurnBasedMatchmakerViewControllerDelegate

extension AttackMatchManager: GKTurnBasedMatchmakerViewControllerDelegate {

    func turnBasedMatchmakerViewControllerWasCancelled(_ viewController: GKTurnBasedMatchmakerViewController) {
        viewController.dismiss(animated: true)
    }

    func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        delegate?.matchManager(self, didFailWithError: error)
    }

    func turnBasedMatchmakerViewController(_ viewController: GKTurnBasedMatchmakerViewController, didFind match: GKTurnBasedMatch) {
        viewController.dismiss(animated: true)
        handleNewMatch(match)
    }
}

// MARK: - GKLocalPlayerListener

extension AttackMatchManager: GKLocalPlayerListener {

    func player(_ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool) {
        #if DEBUG
        print("📬 Received turn event for match: \(match.matchID), didBecomeActive: \(didBecomeActive), status: \(match.status.rawValue)")
        #endif

        // Check if match has ended or a participant quit
        let hasQuitParticipant = match.participants.contains { participant in
            participant.matchOutcome == .quit
        }
        let isMatchEnded = match.status == .ended

        if isMatchEnded || hasQuitParticipant {
            #if DEBUG
            print("📬 Match ended or has quit participant - not opening")
            #endif
            // Just notify delegate to refresh the list, don't try to open
            if let data = match.matchData, !data.isEmpty,
               var attackMatch = try? AttackMatchCoder.decode(data) {
                attackMatch = updatePlayersFromGKMatch(attackMatch, gkMatch: match)
                attackMatch.status = .abandoned  // Mark as abandoned since someone quit
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            }
            return
        }

        currentGKMatch = match

        if let data = match.matchData, !data.isEmpty {
            // Existing match with data - decode it
            do {
                var attackMatch = try AttackMatchCoder.decode(data)
                // Update players from GKTurnBasedMatch in case they weren't all resolved when saved
                attackMatch = updatePlayersFromGKMatch(attackMatch, gkMatch: match)
                currentMatch = attackMatch

                // Clear submission tracking since opponent has played
                clearSubmissionTracking(matchID: attackMatch.matchID)

                if didBecomeActive {
                    delegate?.matchManager(self, isNowPlayerTurn: attackMatch)
                } else {
                    delegate?.matchManager(self, didReceiveMatch: attackMatch)
                }
            } catch {
                delegate?.matchManager(self, didFailWithError: error)
            }
        } else {
            // New match with empty data - create initial state
            #if DEBUG
            print("📬 Match has no data - creating new match state")
            #endif
            let attackMatch = createNewMatch(gkMatch: match)
            currentMatch = attackMatch

            if didBecomeActive {
                delegate?.matchManager(self, isNowPlayerTurn: attackMatch)
            } else {
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            }
        }
    }

    func player(_ player: GKPlayer, wantsToQuitMatch match: GKTurnBasedMatch) {
        delegate?.matchManager(self, playerWantsToQuit: match)
    }

    func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        #if DEBUG
        print("🏁 Match ended: \(match.matchID)")
        #endif
        if match.matchID == currentGKMatch?.matchID {
            // Refresh the match data
            if let data = match.matchData, let attackMatch = try? AttackMatchCoder.decode(data) {
                currentMatch = attackMatch
                delegate?.matchManager(self, didReceiveMatch: attackMatch)
            }
        }
    }
}

// MARK: - Error Types

enum AttackMatchError: LocalizedError {
    case notAuthenticated
    case noMatchData
    case encodingFailed
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return String(localized: "Please sign in to Game Center to play Attack mode.")
        case .noMatchData:
            return String(localized: "Could not load match data.")
        case .encodingFailed:
            return String(localized: "Failed to save match state.")
        case .decodingFailed:
            return String(localized: "Failed to load match state.")
        }
    }
}
