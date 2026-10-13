//
//  iMessageMatchProviderTests.swift
//  WiseFlyerMessagesTests
//
//  The iMessage Attack match engine (WiseFlyerMessages/iMessageMatchProvider):
//  create/join, local attempt recording + score guards, round resolution
//  (second player must BEAT the score), URL extraction of peer payloads,
//  player identity, and the UserDefaults persistence that lets an attempt
//  survive the extension being dismissed before the message is sent.
//
//  This bundle compiles Shared/ + WiseFlyerMessages/ sources directly (an
//  appex cannot be @testable-imported), hosted in WiseFlyer.app for keychain.
//

import XCTest

final class iMessageMatchProviderTests: XCTestCase {

    private var matchIDs: [String] = []

    override func tearDown() {
        let keys = UserDefaults.standard.dictionaryRepresentation().keys
        for id in matchIDs {
            for key in keys where key.contains(id) { UserDefaults.standard.removeObject(forKey: key) }
        }
        matchIDs = []
        super.tearDown()
    }

    // MARK: - Fixtures

    private func match(id: String? = nil, p2: Bool = true, p1Letters: Int = 0, p2Letters: Int = 0,
                       round1Attempts: [PortableAttempt] = [], turn: String = "p1") -> PortableAttackMatch {
        let matchID = id ?? UUID().uuidString
        if !matchIDs.contains(matchID) { matchIDs.append(matchID) }
        return PortableAttackMatch(
            matchID: matchID,
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            currentRoundNumber: 1,
            player1: PortablePlayer(playerID: "p1", displayName: "Ada", letters: Array(AttackLetter.sequence.prefix(p1Letters))),
            player2: p2 ? PortablePlayer(playerID: "p2", displayName: "Bo", letters: Array(AttackLetter.sequence.prefix(p2Letters))) : nil,
            rounds: [PortableRound(roundNumber: 1, seed: 11, attempts: round1Attempts,
                                   scoreToBeat: round1Attempts.first?.score)],
            status: .active,
            currentTurnPlayerID: turn
        )
    }

    private func provider(existing: PortableAttackMatch?, me: String = "p1", name: String = "Ada") -> iMessageMatchProvider {
        iMessageMatchProvider(conversation: nil, extensionContext: nil, existingMatch: existing, playerID: me, playerName: name)
    }

    private func ghost(_ score: Int) -> GhostReplayData {
        GhostReplayData(finalScore: score, deathTimestamp: 2,
                        snapshots: [GhostSnapshot(timestampMs: 0, yPosition: 5, didTap: true),
                                    GhostSnapshot(timestampMs: 66, yPosition: 9, didTap: false)])
    }

    private func attempt(_ id: String, _ score: Int) -> PortableAttempt {
        PortableAttempt(playerID: id, score: score, isComplete: true)
    }

    // MARK: - Create / join

    func testNewMatchHasLocalPlayerOneAndFirstRound() {
        let p = provider(existing: nil, me: "me-123", name: "Me")
        matchIDs.append(p.match.matchID)
        XCTAssertNotNil(UUID(uuidString: p.match.matchID))
        XCTAssertEqual(p.match.player1.playerID, "me-123")
        XCTAssertEqual(p.match.player1.displayName, "Me")
        XCTAssertNil(p.match.player2)
        XCTAssertEqual(p.match.currentRoundNumber, 1)
        XCTAssertEqual(p.match.rounds.map(\.roundNumber), [1])
        XCTAssertEqual(p.match.currentTurnPlayerID, "me-123")
        XCTAssertEqual(p.match.status, .active)
        XCTAssertEqual(p.localPlayerID, "me-123")
        XCTAssertEqual(p.localPlayerDisplayName, "Me")
    }

    func testJoinFillsPlayerTwoAndHandsThemTheTurn() {
        let p = provider(existing: match(p2: false, round1Attempts: [attempt("p1", 4)], turn: ""), me: "p2", name: "Bo")
        p.joinMatch(playerID: "p2", playerName: "Bo")
        XCTAssertEqual(p.match.player2?.playerID, "p2")
        XCTAssertEqual(p.match.player2?.displayName, "Bo")
        XCTAssertEqual(p.match.currentTurnPlayerID, "p2")
        XCTAssertTrue(p.match.isPlayerTurn("p2"))
    }

    func testJoiningAFullMatchDoesNotReplacePlayerTwo() {
        let p = provider(existing: match(), me: "p3", name: "Eve")
        p.joinMatch(playerID: "p3", playerName: "Eve")
        XCTAssertEqual(p.match.player2?.playerID, "p2")
        XCTAssertEqual(p.localPlayerID, "p3")
    }

    // MARK: - recordAttemptLocally

    func testImplausibleScoresAreRejected() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: -1, ghostData: nil)
        p.recordAttemptLocally(score: 10_000, ghostData: nil)
        XCTAssertTrue(p.match.rounds[0].attempts.isEmpty)
    }

    func testBoundaryScoresAreAccepted() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 9999, ghostData: nil)
        XCTAssertEqual(p.match.rounds[0].attempts.map(\.score), [9999])
        let q = provider(existing: match())
        q.recordAttemptLocally(score: 0, ghostData: nil)
        XCTAssertEqual(q.match.rounds[0].attempts.map(\.score), [0])
    }

    func testScoreThatDisagreesWithGhostIsRejected() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 8, ghostData: ghost(3))
        XCTAssertTrue(p.match.rounds[0].attempts.isEmpty)
        XCTAssertFalse(p.hasPendingAttempt())
    }

    func testFirstAttemptSetsScoreToBeatAndPassesTurn() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 6, ghostData: ghost(6))
        let round = p.match.rounds[0]
        XCTAssertEqual(round.attempts.map(\.playerID), ["p1"])
        XCTAssertEqual(round.scoreToBeat, 6)
        XCTAssertEqual(p.match.currentTurnPlayerID, "p2")
        XCTAssertNotNil(round.attempts[0].ghostData)
    }

    func testFirstAttemptBeforeOpponentJoinsLeavesTurnEmpty() {
        let p = provider(existing: match(p2: false))
        p.recordAttemptLocally(score: 2, ghostData: nil)
        XCTAssertEqual(p.match.currentTurnPlayerID, "")
    }

    func testPlayerTwoFirstAttemptPassesTurnToPlayerOne() {
        let p = provider(existing: match(turn: "p2"), me: "p2", name: "Bo")
        p.recordAttemptLocally(score: 2, ghostData: nil)
        XCTAssertEqual(p.match.currentTurnPlayerID, "p1")
    }

    func testDuplicateAttemptIsIgnored() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 6, ghostData: nil)
        p.recordAttemptLocally(score: 9, ghostData: nil)
        XCTAssertEqual(p.match.rounds[0].attempts.map(\.score), [6])
    }

    // MARK: - Round resolution ("must BEAT")

    func testSecondPlayerBeatingScoreGivesFirstPlayerALetter() {
        let p = provider(existing: match(round1Attempts: [attempt("p2", 5)]))
        p.recordAttemptLocally(score: 6, ghostData: nil)
        XCTAssertEqual(p.match.player2?.letters, [.A1])
        XCTAssertTrue(p.match.player1.letters.isEmpty)
        XCTAssertEqual(p.match.currentRoundNumber, 2, "new round starts")
        XCTAssertEqual(p.match.currentTurnPlayerID, "p2", "loser goes first")
    }

    func testTieCountsAsFailingToBeat() {
        let p = provider(existing: match(round1Attempts: [attempt("p2", 5)]))
        p.recordAttemptLocally(score: 5, ghostData: nil)
        XCTAssertEqual(p.match.player1.letters, [.A1], "iMessage rule: second player must strictly beat")
        XCTAssertEqual(p.match.currentTurnPlayerID, "p1")
    }

    func testSixthLetterCompletesMatchAndReportsWinner() {
        let p = provider(existing: match(p1Letters: 5, round1Attempts: [attempt("p2", 5)]))
        var winner: String?
        var turnCompleted = false
        p.onMatchComplete = { _, id in winner = id }
        p.onTurnComplete = { _ in turnCompleted = true }

        p.recordAttemptLocally(score: 1, ghostData: nil)
        XCTAssertEqual(p.match.status, .completed)
        XCTAssertEqual(p.match.rounds.count, 1, "no new round after the match ends")

        p.sendTurn()
        XCTAssertEqual(winner, "p2")
        XCTAssertFalse(turnCompleted)
    }

    func testActiveMatchSendTurnReportsTurnComplete() {
        let p = provider(existing: match())
        var sent: PortableAttackMatch?
        p.onTurnComplete = { sent = $0 }
        p.submitAttempt(score: 3, ghostData: nil) { XCTAssertTrue($0) }
        XCTAssertEqual(sent?.rounds[0].attempts.first?.score, 3)
    }

    func testQuitAbandonsMatch() {
        let p = provider(existing: match())
        p.quitMatch()
        XCTAssertEqual(p.match.status, .abandoned)
    }

    // MARK: - advanceToNextRound (viewing a received result)

    func testAdvanceAssignsMissingLetterOnceAndStartsNextRound() {
        // Received from the peer: round complete, but no letter applied locally.
        let p = provider(existing: match(round1Attempts: [attempt("p1", 4), attempt("p2", 2)]))
        p.advanceToNextRound()
        XCTAssertEqual(p.match.player2?.letters, [.A1])
        XCTAssertEqual(p.match.currentRoundNumber, 2)
        XCTAssertEqual(p.match.currentTurnPlayerID, "p2")
        p.advanceToNextRound()  // round 2 is empty: nothing more happens
        XCTAssertEqual(p.match.player2?.letters, [.A1])
        XCTAssertEqual(p.match.rounds.count, 2)
    }

    func testAdvanceDoesNotDoubleAssignAndReusesExistingNextRound() {
        var m = match(p2Letters: 1, round1Attempts: [attempt("p1", 4), attempt("p2", 2)])
        m.rounds.append(PortableRound(roundNumber: 2, seed: 12))
        let p = provider(existing: m)
        p.advanceToNextRound()
        XCTAssertEqual(p.match.player2?.letters, [.A1], "letter already applied by the sender")
        XCTAssertEqual(p.match.currentRoundNumber, 2)
        XCTAssertEqual(p.match.rounds.count, 2, "existing round 2 reused, not duplicated")
    }

    func testAdvanceOnIncompleteRoundIsNoOp() {
        let p = provider(existing: match(round1Attempts: [attempt("p1", 4)]))
        p.advanceToNextRound()
        XCTAssertEqual(p.match.currentRoundNumber, 1)
        p.setCurrentRound(1)
        XCTAssertEqual(p.match.currentRoundNumber, 1)
    }

    // MARK: - extractMatch(from:) (validated wiseflyer://imessage-attack?…)

    private func url(_ m: PortableAttackMatch) -> URL {
        URL(string: "wiseflyer://imessage-attack?" + m.encodeToURLString()!.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!
    }

    func testExtractMatchRoundtrip() throws {
        let m = match(round1Attempts: [attempt("p1", 7)])
        let extracted = try XCTUnwrap(iMessageMatchProvider.extractMatch(from: url(m)))
        XCTAssertEqual(extracted.matchID, m.matchID)
        XCTAssertEqual(extracted.rounds[0].attempts.map(\.score), [7])
        XCTAssertEqual(extracted.player2?.displayName, "Bo")
    }

    func testExtractMatchRejectsForeignURLs() {
        let payload = match().encodeToURLString()!
        for s in ["https://imessage-attack?x", "wiseflyer://attack?x", "wiseflyer://imessage-attack",
                  "wiseflyer://imessage-attack/extra/path?x"] {
            XCTAssertNil(iMessageMatchProvider.extractMatch(from: URL(string: s)!), s)
        }
        XCTAssertNil(iMessageMatchProvider.extractMatch(from: URL(string: "wiseflyer://imessage-attack?garbage")!))
        XCTAssertNotNil(iMessageMatchProvider.extractMatch(from: URL(string: "wiseflyer://imessage-attack?" + payload)!),
                        "control: unescaped base64 payload is accepted")
    }

    private func jsonURL(_ m: PortableAttackMatch) throws -> URL {
        let json = try JSONEncoder().encode(m)
        let c = "c" + (try (json as NSData).compressed(using: .lzfse) as Data).base64EncodedString()
        return URL(string: "wiseflyer://imessage-attack?" + c.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!
    }

    func testExtractMatchRejectsInvariantViolations() throws {
        var negative = match(); negative.rounds[0].attempts = [PortableAttempt(playerID: "p1", score: -3, isComplete: true)]
        var threeAttempts = match(); threeAttempts.rounds[0].attempts = [attempt("p1", 1), attempt("p2", 2), attempt("p3", 3)]
        var missingRound = match(); missingRound.currentRoundNumber = 4
        var zeroRound = match(); zeroRound.currentRoundNumber = 0
        var sevenLetters = match(); sevenLetters.player2?.letters = AttackLetter.sequence + [.K]
        var noRounds = match(); noRounds.rounds = []
        for (name, m) in [("negative", negative), ("3 attempts", threeAttempts), ("missing round", missingRound),
                          ("round 0", zeroRound), ("7 letters", sevenLetters), ("no rounds", noRounds)] {
            XCTAssertNil(iMessageMatchProvider.extractMatch(from: try jsonURL(m)), name)
        }
    }

    // MARK: - Identity

    func testGeneratePlayerIDIsStableAndWellFormed() throws {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        let key = "WiseFlyerMessagePlayerID_\(deviceID)"
        let saved = SecureStorage.getString(forKey: key)
        defer {
            if let saved { _ = SecureStorage.setString(saved, forKey: key) } else { SecureStorage.removeValue(forKey: key) }
        }
        SecureStorage.removeValue(forKey: key)

        let id = iMessageMatchProvider.generatePlayerID()
        XCTAssertEqual(iMessageMatchProvider.generatePlayerID(), id, "same device → same player")
        XCTAssertTrue(id.hasPrefix(String(deviceID.prefix(8)) + "-"))
        XCTAssertNotNil(UUID(uuidString: String(id.dropFirst(9))))
        XCTAssertEqual(SecureStorage.getString(forKey: key), id, "persisted in the keychain")
    }

    func testGeneratePlayerIDMigratesLegacyUserDefaultsID() {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        let key = "WiseFlyerMessagePlayerID_\(deviceID)"
        let saved = SecureStorage.getString(forKey: key)
        defer {
            if let saved { _ = SecureStorage.setString(saved, forKey: key) } else { SecureStorage.removeValue(forKey: key) }
            UserDefaults.standard.removeObject(forKey: key)
        }
        SecureStorage.removeValue(forKey: key)
        UserDefaults.standard.set("legacy-id-from-1.x", forKey: key)

        XCTAssertEqual(iMessageMatchProvider.generatePlayerID(), "legacy-id-from-1.x", "existing players keep their identity")
        XCTAssertNil(UserDefaults.standard.string(forKey: key))
    }

    func testPlayerNameSanitisation() {
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName("Ada’s iPhone"), "Ada’s iPhone")
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName("Ada\u{0000}\u{0007}\nLove\tlace"), "AdaLovelace")
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName("Z\u{200B}e\u{200D}r\u{FEFF}o\u{202E}"), "Zero",
                       "zero-width and bidi-override characters are stripped")
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName(String(repeating: "x", count: 50)).count, 20)
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName("🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉🦉").count, 20)
        XCTAssertEqual(iMessageMatchProvider.sanitizePlayerName(""), "")
        let device = iMessageMatchProvider.getLocalPlayerName()
        XCTAssertLessThanOrEqual(device.count, 20)
        XCTAssertFalse(device.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) })
    }

    // MARK: - Pending attempt persistence (extension dismissed before sending)

    func testPendingAttemptSurvivesRelaunchAndIsReRecorded() throws {
        let m = match()
        let first = provider(existing: m)
        first.recordAttemptLocally(score: 7, ghostData: ghost(7))
        XCTAssertTrue(first.hasPendingAttempt())

        // Extension relaunched from the original (pre-attempt) message URL.
        let relaunched = provider(existing: m)
        XCTAssertTrue(relaunched.hasPendingAttempt())
        XCTAssertTrue(relaunched.match.rounds[0].attempts.isEmpty)
        relaunched.restorePendingAttemptIfNeeded()
        let restored = try XCTUnwrap(relaunched.match.rounds[0].attempts.first)
        XCTAssertEqual(restored.playerID, "p1")
        XCTAssertEqual(restored.score, 7)
        XCTAssertEqual(restored.ghostData?.snapshots.count, 2)
        XCTAssertEqual(relaunched.match.rounds[0].scoreToBeat, 7)
    }

    func testPendingAttemptOfAnotherPlayerIsNotRestored() {
        let m = match()
        provider(existing: m, me: "p2", name: "Bo").savePendingAttempt(score: 3, ghostData: ghost(3))
        let mine = provider(existing: m, me: "p1")
        mine.restorePendingAttemptIfNeeded()
        XCTAssertTrue(mine.match.rounds[0].attempts.isEmpty)
    }

    func testPendingIsKeptUntilOpponentRespondsThenCleared() {
        let m = match()
        let p = provider(existing: m)
        p.recordAttemptLocally(score: 4, ghostData: ghost(4))

        // Our attempt is in the match but the round is incomplete: keep it (unsent).
        let reopened = provider(existing: p.match)
        reopened.restorePendingAttemptIfNeeded()
        XCTAssertTrue(reopened.hasPendingAttempt())

        // Opponent answered: the round is complete → confirmed delivered, clear.
        var answered = p.match
        answered.rounds[0].attempts.append(attempt("p2", 9))
        let confirmed = provider(existing: answered)
        confirmed.restorePendingAttemptIfNeeded()
        XCTAssertFalse(confirmed.hasPendingAttempt())
    }

    func testPreviousRoundPendingIsClearedOnceMatchMovedOn() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 4, ghostData: ghost(4))
        var later = p.match
        later.rounds[0].attempts.append(attempt("p2", 9))
        later.startNewRound(firstPlayerID: "p1")
        let q = provider(existing: later)
        q.restorePendingAttemptIfNeeded()
        XCTAssertFalse(q.hasPendingAttempt(), "round-1 pending is confirmed and round 2 has none")
    }

    // MARK: - Saved match state (consecutive turns)

    func testSavedStateRestoresWhenMoreRecentThanURL() {
        let urlState = match()
        let p = provider(existing: urlState)
        p.recordAttemptLocally(score: 3, ghostData: nil)
        p.saveMatchState()

        var fromURL = urlState
        XCTAssertTrue(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &fromURL, localPlayerID: "p1"))
        XCTAssertEqual(fromURL.rounds[0].attempts.map(\.score), [3])
    }

    func testSavedStateOlderThanURLIsDiscarded() {
        let p = provider(existing: match())
        p.saveMatchState()  // 0 attempts

        var newer = p.match
        newer.rounds[0].attempts = [attempt("p2", 4)]
        XCTAssertFalse(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &newer, localPlayerID: "p1"))
        XCTAssertEqual(newer.rounds[0].attempts.map(\.playerID), ["p2"], "URL state kept")
        var again = newer
        XCTAssertFalse(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &again, localPlayerID: "p1"),
                       "stale saved state was cleared")
    }

    func testSavedStateIsScopedToItsMatch() {
        let p = provider(existing: match())
        p.recordAttemptLocally(score: 3, ghostData: nil)
        p.saveMatchState()
        var other = match()
        XCTAssertFalse(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &other, localPlayerID: "p1"))
        XCTAssertTrue(other.rounds[0].attempts.isEmpty)
    }

    func testSavedStateWithOurAttemptBeatsURLWithoutIt() {
        let base = match(round1Attempts: [attempt("p2", 2)])
        // Same round & attempt count, but saved has OUR attempt and URL doesn't:
        var saved = base
        saved.rounds[0].attempts = [attempt("p1", 8)]
        provider(existing: saved).saveMatchState()
        var url = base
        XCTAssertTrue(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &url, localPlayerID: "p1"))
        XCTAssertEqual(url.rounds[0].attempts.map(\.playerID), ["p1"])
        var asOpponent = base
        provider(existing: saved).saveMatchState()
        XCTAssertFalse(iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &asOpponent, localPlayerID: "p2"),
                       "for the other player the saved state is not newer")
    }

    func testCorruptStateIsNeverSaved() {
        var corrupt = match()
        corrupt.currentRoundNumber = 5
        let p = provider(existing: corrupt)
        p.saveMatchState()
        XCTAssertNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(corrupt.matchID)"))
    }

    // MARK: - Pending match result

    func testPendingMatchResultOnlyForCompletedMatches() throws {
        let active = provider(existing: match())
        active.savePendingMatchResult()
        XCTAssertFalse(active.hasPendingMatchResult())

        let p = provider(existing: match(p1Letters: 5, round1Attempts: [attempt("p2", 5)]))
        p.recordAttemptLocally(score: 0, ghostData: nil)
        XCTAssertEqual(p.match.status, .completed)
        p.savePendingMatchResult()
        XCTAssertTrue(p.hasPendingMatchResult())
        let restored = try XCTUnwrap(iMessageMatchProvider.restorePendingMatchResult(matchID: p.match.matchID))
        XCTAssertEqual(restored.status, .completed)
        XCTAssertEqual(restored.player1.letters.count, 6)

        iMessageMatchProvider.clearPendingMatchResult(matchID: p.match.matchID)
        XCTAssertFalse(p.hasPendingMatchResult())
        XCTAssertNil(iMessageMatchProvider.restorePendingMatchResult(matchID: p.match.matchID))
    }

    func testClearAllPendingDataRemovesEveryKey() {
        let p = provider(existing: match(p1Letters: 5, round1Attempts: [attempt("p2", 5)]))
        p.recordAttemptLocally(score: 1, ghostData: ghost(1))
        p.saveMatchState()
        p.savePendingMatchResult()
        let id = p.match.matchID
        XCTAssertTrue(p.hasPendingAttempt())
        XCTAssertTrue(p.hasPendingMatchResult())
        XCTAssertNotNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(id)"))

        p.clearAllPendingData()

        XCTAssertFalse(p.hasPendingAttempt())
        XCTAssertFalse(p.hasPendingMatchResult())
        XCTAssertNil(UserDefaults.standard.string(forKey: "SavedMatchState_\(id)"))
        let leftovers = UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.contains(id) }
        XCTAssertEqual(leftovers, [], "no per-match keys left behind")
    }

    // MARK: - Guards on inconsistent state

    func testRecordingWithoutAMatchingRoundIsIgnored() {
        var m = match()
        m.currentRoundNumber = 9
        let p = provider(existing: m)
        p.recordAttemptLocally(score: 3, ghostData: nil)
        XCTAssertTrue(p.match.rounds[0].attempts.isEmpty)
    }

    func testAdvancingWithoutAMatchingRoundIsIgnored() {
        var m = match(round1Attempts: [attempt("p1", 4), attempt("p2", 2)])
        m.currentRoundNumber = 9
        let p = provider(existing: m)
        p.advanceToNextRound()
        XCTAssertEqual(p.match.rounds.count, 1)
        XCTAssertEqual(p.match.currentRoundNumber, 9)
        XCTAssertEqual(p.match.player2?.letters, [])
    }

    func testAdvanceGivesTheFirstPlayerTheLetterWhenTheSecondBeatsThem() {
        let p = provider(existing: match(round1Attempts: [attempt("p1", 2), attempt("p2", 5)]))
        p.advanceToNextRound()
        XCTAssertEqual(p.match.player1.letters, [.A1], "second player beat the score: first player loses the round")
        XCTAssertEqual(p.match.player2?.letters, [])
        XCTAssertEqual(p.match.currentRoundNumber, 2)
        XCTAssertEqual(p.match.currentTurnPlayerID, "p1", "the loser goes first")

        // Not applied twice when asked again after the letter is in.
        p.setCurrentRound(1)
        p.advanceToNextRound()
        XCTAssertEqual(p.match.player1.letters, [.A1])
    }

    func testCorruptSavedStateIsDiscardedAndCleared() {
        let urlState = match()
        var corrupt = urlState
        corrupt.currentRoundNumber = 5        // no such round
        let key = "SavedMatchState_\(urlState.matchID)"
        UserDefaults.standard.set(corrupt.encodeToURLString(), forKey: key)

        var target = urlState
        let restored = iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &target, localPlayerID: "p1")
        XCTAssertFalse(restored)
        XCTAssertEqual(target.currentRoundNumber, 1, "URL state is kept")
        XCTAssertNil(UserDefaults.standard.string(forKey: key), "the corrupt blob is removed")
    }
}
