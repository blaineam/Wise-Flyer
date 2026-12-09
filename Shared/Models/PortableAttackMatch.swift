//
//  PortableAttackMatch.swift
//  WiseFlyerCore
//
//  Platform-agnostic Attack match models that can be used by both
//  GameCenter (main app) and iMessage extension.
//

import Foundation

// MARK: - Player

/// Represents a player in an Attack match
public struct PortablePlayer: Codable, Identifiable, Sendable {
    /// Platform-specific player ID (GameCenter or iMessage device ID)
    public let playerID: String

    /// Display name
    public let displayName: String

    /// Letters this player has accumulated
    public var letters: [AttackLetter]

    public var id: String { playerID }

    /// Number of letters the player has
    public var letterCount: Int { letters.count }

    /// True if the player has lost (has all 6 letters)
    public var hasLost: Bool { letters.count >= AttackLetter.sequence.count }

    public init(playerID: String, displayName: String, letters: [AttackLetter] = []) {
        self.playerID = playerID
        self.displayName = displayName
        self.letters = letters
    }
}

// MARK: - Round Attempt

/// A single player's attempt at a round
public struct PortableAttempt: Codable, Sendable {
    /// Which player made this attempt
    public let playerID: String

    /// Score achieved (pipes passed)
    public var score: Int

    /// Ghost replay data for this attempt
    public var ghostData: GhostReplayData?

    /// When this attempt was made
    public var timestamp: Date

    /// Whether this attempt is complete
    public var isComplete: Bool

    public init(playerID: String, score: Int, ghostData: GhostReplayData? = nil, timestamp: Date = Date(), isComplete: Bool = false) {
        self.playerID = playerID
        self.score = score
        self.ghostData = ghostData
        self.timestamp = timestamp
        self.isComplete = isComplete
    }
}

// MARK: - Attack Round

/// A single round in an Attack match.
/// Each round has a unique seed and up to 2 attempts (one per player).
public struct PortableRound: Codable, Identifiable, Sendable {
    /// Round number (1-based)
    public let roundNumber: Int

    /// Seed for deterministic pipe generation - same for both players
    public let seed: UInt64

    /// Attempts made in this round (max 2)
    public var attempts: [PortableAttempt]

    /// Score the second player must beat (set after first attempt)
    public var scoreToBeat: Int?

    public var id: Int { roundNumber }

    /// True if both players have completed their attempts
    public var isComplete: Bool {
        attempts.count == 2 && attempts.allSatisfy { $0.isComplete }
    }

    /// Get the attempt for a specific player
    public func attempt(for playerID: String) -> PortableAttempt? {
        attempts.first { $0.playerID == playerID }
    }

    /// Determine who lost this round (returns playerID of loser, nil if tie)
    public func loserPlayerID() -> String? {
        guard attempts.count == 2 else { return nil }
        let first = attempts[0]
        let second = attempts[1]

        if second.score < first.score {
            return second.playerID  // Second player failed to beat
        } else if second.score > first.score {
            return first.playerID   // First player got beaten
        }
        return nil  // Tie - no loser
    }

    public init(roundNumber: Int, seed: UInt64, attempts: [PortableAttempt] = [], scoreToBeat: Int? = nil) {
        self.roundNumber = roundNumber
        self.seed = seed
        self.attempts = attempts
        self.scoreToBeat = scoreToBeat
    }
}

// MARK: - Attack Match

/// Complete state of an Attack match between two players.
/// This is platform-agnostic and can be serialized for both GameCenter and iMessage.
public struct PortableAttackMatch: Codable, Identifiable, Sendable {
    /// Unique match identifier
    public let matchID: String

    /// When the match was created
    public let createdAt: Date

    /// Current round number
    public var currentRoundNumber: Int

    /// Player 1 (match creator)
    public var player1: PortablePlayer

    /// Player 2 (opponent) - nil until they join
    public var player2: PortablePlayer?

    /// All rounds played so far
    public var rounds: [PortableRound]

    /// Current match status
    public var status: AttackMatchStatus

    /// ID of player whose turn it is
    public var currentTurnPlayerID: String

    public var id: String { matchID }

    // MARK: - Computed Properties

    /// Get the current round
    public var currentRound: PortableRound? {
        rounds.first { $0.roundNumber == currentRoundNumber }
    }

    /// Get a player by ID
    public func player(for id: String) -> PortablePlayer? {
        if player1.playerID == id { return player1 }
        if player2?.playerID == id { return player2 }
        return nil
    }

    /// Get the opponent of a player
    public func opponent(for id: String) -> PortablePlayer? {
        if player1.playerID == id { return player2 }
        if player2?.playerID == id { return player1 }
        return nil
    }

    /// Check if it's a specific player's turn
    public func isPlayerTurn(_ playerID: String) -> Bool {
        guard let round = currentRound else { return currentTurnPlayerID == playerID }

        let hasSubmitted = round.attempts.contains { $0.playerID == playerID && $0.isComplete }
        if hasSubmitted { return false }

        if round.attempts.isEmpty {
            return currentTurnPlayerID == playerID
        }

        return round.attempts[0].playerID != playerID
    }

    // MARK: - Mutations

    /// Assign a letter to a player
    public mutating func assignLetter(to playerID: String) {
        let nextIndex: Int
        if player1.playerID == playerID {
            nextIndex = player1.letterCount
            if nextIndex < AttackLetter.sequence.count {
                player1.letters.append(AttackLetter.sequence[nextIndex])
            }
        } else if player2?.playerID == playerID {
            nextIndex = player2?.letterCount ?? 0
            if nextIndex < AttackLetter.sequence.count {
                player2?.letters.append(AttackLetter.sequence[nextIndex])
            }
        }
    }

    /// Start a new round with the given player going first
    public mutating func startNewRound(firstPlayerID: String) {
        currentRoundNumber += 1
        let newRound = PortableRound(
            roundNumber: currentRoundNumber,
            seed: SeededRandom.generateSeed(),
            attempts: [],
            scoreToBeat: nil
        )
        rounds.append(newRound)
        currentTurnPlayerID = firstPlayerID
    }

    /// Check if match should end and update status
    public mutating func checkForMatchEnd() {
        if player1.hasLost || (player2?.hasLost ?? false) {
            status = .completed
        }
    }

    // MARK: - Serialization

    /// Encode match to compact binary format for iMessage
    /// Format: version(1) + matchID(36) + createdAt(8) + roundNum(2) + turnPlayerLen(1) + turnPlayerID + player1 + player2? + rounds
    public func encodeToURLString() -> String? {
        var data = Data()

        // Version byte for format evolution
        data.append(2) // Binary format v2

        // Match ID (36 chars UUID, store as raw bytes from UTF8)
        let matchIDData = Data(matchID.utf8)
        data.append(UInt8(matchIDData.count))
        data.append(matchIDData)

        // Created timestamp (8 bytes double)
        var timestamp = createdAt.timeIntervalSince1970
        data.append(Data(bytes: &timestamp, count: 8))

        // Current round number (2 bytes)
        var roundNum = UInt16(currentRoundNumber)
        data.append(Data(bytes: &roundNum, count: 2))

        // Status (1 byte)
        data.append(status == .active ? 0 : 1)

        // Current turn player ID
        let turnData = Data(currentTurnPlayerID.utf8)
        data.append(UInt8(turnData.count))
        data.append(turnData)

        // Encode player 1
        encodePlayer(player1, to: &data)

        // Encode player 2 (with presence flag)
        if let p2 = player2 {
            data.append(1)
            encodePlayer(p2, to: &data)
        } else {
            data.append(0)
        }

        // Encode rounds - only include ghost data for current round to save space
        data.append(UInt8(rounds.count))
        for round in rounds {
            let includeGhosts = (round.roundNumber == currentRoundNumber)
            encodeRound(round, includeGhostData: includeGhosts, to: &data)
        }

        // Compress
        guard let compressed = try? (data as NSData).compressed(using: .lzfse) as Data else {
            return nil
        }

        return "b" + compressed.base64EncodedString()
    }

    private func encodePlayer(_ player: PortablePlayer, to data: inout Data) {
        // Player ID length + data
        let idData = Data(player.playerID.utf8)
        data.append(UInt8(idData.count))
        data.append(idData)

        // Display name length + data
        let nameData = Data(player.displayName.utf8)
        data.append(UInt8(nameData.count))
        data.append(nameData)

        // Letters count
        data.append(UInt8(player.letters.count))
    }

    private func encodeRound(_ round: PortableRound, includeGhostData: Bool, to data: inout Data) {
        // Round number (2 bytes)
        var roundNum = UInt16(round.roundNumber)
        data.append(Data(bytes: &roundNum, count: 2))

        // Seed (8 bytes)
        var seed = round.seed
        data.append(Data(bytes: &seed, count: 8))

        // Score to beat (-1 if nil)
        var score = Int16(round.scoreToBeat ?? -1)
        data.append(Data(bytes: &score, count: 2))

        // Attempts - only include ghost for first attempt in current round (opponent needs to see it)
        data.append(UInt8(round.attempts.count))
        for (index, attempt) in round.attempts.enumerated() {
            // Only include ghost data for first attempt of current round
            let includeGhost = includeGhostData && index == 0
            encodeAttempt(attempt, includeGhostData: includeGhost, to: &data)
        }
    }

    private func encodeAttempt(_ attempt: PortableAttempt, includeGhostData: Bool = true, to data: inout Data) {
        // Player ID
        let idData = Data(attempt.playerID.utf8)
        data.append(UInt8(idData.count))
        data.append(idData)

        // Score (2 bytes)
        var score = Int16(attempt.score)
        data.append(Data(bytes: &score, count: 2))

        // Timestamp (8 bytes)
        var ts = attempt.timestamp.timeIntervalSince1970
        data.append(Data(bytes: &ts, count: 8))

        // Is complete (1 byte)
        data.append(attempt.isComplete ? 1 : 0)

        // Ghost data (compact binary) - only include if requested
        if includeGhostData, let ghost = attempt.ghostData {
            data.append(1)
            encodeGhost(ghost, to: &data)
        } else {
            data.append(0)
        }
    }

    private func encodeGhost(_ ghost: GhostReplayData, to data: inout Data) {
        // Final score (2 bytes)
        var score = Int16(ghost.finalScore)
        data.append(Data(bytes: &score, count: 2))

        // Death timestamp (4 bytes float)
        var deathTime = Float(ghost.deathTimestamp)
        data.append(Data(bytes: &deathTime, count: 4))

        // Downsample snapshots to every 3rd frame (~20fps is enough for smooth replay)
        let sampledSnapshots = ghost.snapshots.enumerated().compactMap { index, snap in
            index % 3 == 0 ? snap : nil
        }

        // Snapshots count (2 bytes)
        var count = UInt16(sampledSnapshots.count)
        data.append(Data(bytes: &count, count: 2))

        // Compact encoding: all deltas from previous (first delta is from t=0)
        // Format: [delta(1) + yPos(2)]... + tapBits(ceil(n/8) bytes)
        guard !sampledSnapshots.isEmpty else { return }

        // Y positions (2 bytes each) and timestamp deltas (1 byte each, from previous)
        var prevTs: UInt16 = 0
        for snap in sampledSnapshots {
            // Delta timestamp (1 byte, clamped to 255)
            let delta = UInt8(min(255, Int(snap.timestampMs) - Int(prevTs)))
            data.append(delta)
            prevTs = snap.timestampMs

            // Y position (2 bytes)
            var y = snap.yPosition
            data.append(Data(bytes: &y, count: 2))
        }

        // Pack tap bits (8 per byte)
        var tapByte: UInt8 = 0
        for (i, snap) in sampledSnapshots.enumerated() {
            if snap.didTap {
                tapByte |= (1 << (i % 8))
            }
            if i % 8 == 7 || i == sampledSnapshots.count - 1 {
                data.append(tapByte)
                tapByte = 0
            }
        }
    }

    /// Upper bound on an encoded match link (UTF-8 bytes, before decoding).
    static let maxEncodedLength = 200_000

    /// Decode match from URL string (handles binary, compressed JSON, and legacy formats)
    public static func decode(from urlString: String) -> PortableAttackMatch? {
        // Hostile-input cap: a match link is a few KB; refuse anything big before
        // base64/LZFSE decompression can balloon memory.
        guard urlString.utf8.count <= maxEncodedLength,
              let decoded = urlString.removingPercentEncoding,
              decoded.utf8.count <= maxEncodedLength else { return nil }

        // Binary format (prefixed with "b")
        if decoded.hasPrefix("b") {
            return decodeBinary(String(decoded.dropFirst()))
        }

        // Compressed JSON format (prefixed with "c")
        if decoded.hasPrefix("c") {
            let base64String = String(decoded.dropFirst())
            guard let compressedData = Data(base64Encoded: base64String),
                  let jsonData = try? (compressedData as NSData).decompressed(using: .lzfse) as Data,
                  let match = try? JSONDecoder().decode(PortableAttackMatch.self, from: jsonData),
                  match.validate() else {
                return nil
            }
            return match
        }

        // Legacy uncompressed JSON format
        guard let data = Data(base64Encoded: decoded),
              let match = try? JSONDecoder().decode(PortableAttackMatch.self, from: data),
              match.validate() else {
            return nil
        }
        return match
    }

    private static func decodeBinary(_ base64String: String) -> PortableAttackMatch? {
        guard let compressedData = Data(base64Encoded: base64String),
              let data = try? (compressedData as NSData).decompressed(using: .lzfse) as Data else {
            return nil
        }

        var offset = 0

        func readUInt8() -> UInt8? {
            guard offset < data.count else { return nil }
            let val = data[offset]
            offset += 1
            return val
        }

        func readUInt16() -> UInt16? {
            guard offset + 2 <= data.count else { return nil }
            let val = data.subdata(in: offset..<offset+2).withUnsafeBytes { $0.load(as: UInt16.self) }
            offset += 2
            return val
        }

        func readInt16() -> Int16? {
            guard offset + 2 <= data.count else { return nil }
            let val = data.subdata(in: offset..<offset+2).withUnsafeBytes { $0.load(as: Int16.self) }
            offset += 2
            return val
        }

        func readUInt64() -> UInt64? {
            guard offset + 8 <= data.count else { return nil }
            let val = data.subdata(in: offset..<offset+8).withUnsafeBytes { $0.load(as: UInt64.self) }
            offset += 8
            return val
        }

        func readDouble() -> Double? {
            guard offset + 8 <= data.count else { return nil }
            let val = data.subdata(in: offset..<offset+8).withUnsafeBytes { $0.load(as: Double.self) }
            offset += 8
            return val
        }

        func readFloat() -> Float? {
            guard offset + 4 <= data.count else { return nil }
            let val = data.subdata(in: offset..<offset+4).withUnsafeBytes { $0.load(as: Float.self) }
            offset += 4
            return val
        }

        func readString() -> String? {
            guard let len = readUInt8() else { return nil }
            guard offset + Int(len) <= data.count else { return nil }
            let str = String(data: data.subdata(in: offset..<offset+Int(len)), encoding: .utf8)
            offset += Int(len)
            return str
        }

        func readPlayer() -> PortablePlayer? {
            guard let playerID = readString(),
                  let displayName = readString(),
                  let letterCount = readUInt8() else { return nil }

            let letters = Array(AttackLetter.sequence.prefix(Int(letterCount)))
            return PortablePlayer(playerID: playerID, displayName: displayName, letters: letters)
        }

        func readGhost() -> GhostReplayData? {
            guard let score = readInt16(),
                  let deathTime = readFloat(),
                  let count = readUInt16() else { return nil }

            if count == 0 {
                return GhostReplayData(finalScore: Int(score), deathTimestamp: TimeInterval(deathTime), snapshots: [])
            }

            // Read delta timestamps and Y positions (deltas start from t=0)
            var timestamps: [UInt16] = []
            var yPositions: [Int16] = []
            var currentTs: UInt16 = 0

            for _ in 0..<count {
                guard let delta = readUInt8(),
                      let y = readInt16() else { return nil }
                currentTs = UInt16(min(65535, Int(currentTs) + Int(delta)))
                timestamps.append(currentTs)
                yPositions.append(y)
            }

            // Read packed tap bits
            let tapByteCount = (Int(count) + 7) / 8
            var tapBits: [Bool] = []
            for byteIndex in 0..<tapByteCount {
                guard let tapByte = readUInt8() else { return nil }
                for bitIndex in 0..<8 {
                    let snapIndex = byteIndex * 8 + bitIndex
                    if snapIndex < count {
                        tapBits.append((tapByte & (1 << bitIndex)) != 0)
                    }
                }
            }

            // Build snapshots
            var snapshots: [GhostSnapshot] = []
            for i in 0..<Int(count) {
                snapshots.append(GhostSnapshot(
                    timestampMs: timestamps[i],
                    yPosition: yPositions[i],
                    didTap: tapBits[i]
                ))
            }

            return GhostReplayData(finalScore: Int(score), deathTimestamp: TimeInterval(deathTime), snapshots: snapshots)
        }

        func readAttempt() -> PortableAttempt? {
            guard let playerID = readString(),
                  let score = readInt16(),
                  let timestamp = readDouble(),
                  let isComplete = readUInt8(),
                  let hasGhost = readUInt8() else { return nil }

            var ghost: GhostReplayData?
            if hasGhost == 1 {
                ghost = readGhost()
            }

            return PortableAttempt(
                playerID: playerID,
                score: Int(score),
                ghostData: ghost,
                timestamp: Date(timeIntervalSince1970: timestamp),
                isComplete: isComplete == 1
            )
        }

        func readRound() -> PortableRound? {
            guard let roundNum = readUInt16(),
                  let seed = readUInt64(),
                  let scoreToBeat = readInt16(),
                  let attemptCount = readUInt8() else { return nil }

            var attempts: [PortableAttempt] = []
            for _ in 0..<attemptCount {
                guard let attempt = readAttempt() else { return nil }
                attempts.append(attempt)
            }

            return PortableRound(
                roundNumber: Int(roundNum),
                seed: seed,
                attempts: attempts,
                scoreToBeat: scoreToBeat >= 0 ? Int(scoreToBeat) : nil
            )
        }

        // Read version
        guard let version = readUInt8(), version == 2 else { return nil }

        // Read match ID
        guard let matchID = readString() else { return nil }

        // Read created timestamp
        guard let timestamp = readDouble() else { return nil }
        let createdAt = Date(timeIntervalSince1970: timestamp)

        // Read round number
        guard let roundNum = readUInt16() else { return nil }

        // Read status
        guard let statusByte = readUInt8() else { return nil }
        let status: AttackMatchStatus = statusByte == 0 ? .active : .completed

        // Read turn player ID
        guard let turnPlayerID = readString() else { return nil }

        // Read player 1
        guard let player1 = readPlayer() else { return nil }

        // Read player 2
        guard let hasP2 = readUInt8() else { return nil }
        var player2: PortablePlayer?
        if hasP2 == 1 {
            player2 = readPlayer()
        }

        // Read rounds
        guard let roundCount = readUInt8() else { return nil }
        var rounds: [PortableRound] = []
        for _ in 0..<roundCount {
            guard let round = readRound() else { return nil }
            rounds.append(round)
        }

        let match = PortableAttackMatch(
            matchID: matchID,
            createdAt: createdAt,
            currentRoundNumber: Int(roundNum),
            player1: player1,
            player2: player2,
            rounds: rounds,
            status: status,
            currentTurnPlayerID: turnPlayerID
        )

        // Post-decode validation
        guard match.validate() else { return nil }

        return match
    }

    // MARK: - Validation

    /// Largest field the compact binary encoder (and Game Center-sized payloads)
    /// can represent. Decoded JSON is peer-authored, and `encodeToURLString` traps
    /// (crashes) on out-of-range integers or >255-byte strings, so validate()
    /// rejects anything the encoder could not round-trip.
    static let maxWireInt = Int(Int16.max)
    static let maxWireRound = Int(UInt16.max)
    static let maxWireRounds = Int(UInt8.max)
    static let maxWireStringBytes = Int(UInt8.max)
    static let maxGhostSnapshots = 150_000

    /// Validate match state invariants after decoding untrusted data.
    /// Returns false if any invariant is violated.
    public func validate() -> Bool {
        guard currentRoundNumber > 0, currentRoundNumber <= Self.maxWireRound,
              rounds.count <= Self.maxWireRounds,
              // A freshly created match has no rounds yet; otherwise the current round must exist.
              rounds.isEmpty || rounds.contains(where: { $0.roundNumber == currentRoundNumber }) else { return false }
        func fits(_ s: String) -> Bool { s.utf8.count <= Self.maxWireStringBytes }
        guard fits(matchID), fits(currentTurnPlayerID) else { return false }
        let maxLetters = AttackLetter.sequence.count
        for player in [player1] + (player2.map { [$0] } ?? []) {
            guard player.letters.count <= maxLetters,
                  fits(player.playerID), fits(player.displayName) else { return false }
        }
        for round in rounds {
            guard round.roundNumber > 0, round.roundNumber <= Self.maxWireRound,
                  round.attempts.count <= 2,
                  (round.scoreToBeat ?? 0) >= 0, (round.scoreToBeat ?? 0) <= Self.maxWireInt else { return false }
            for attempt in round.attempts {
                guard attempt.score >= 0, attempt.score <= Self.maxWireInt,
                      fits(attempt.playerID) else { return false }
                if let ghost = attempt.ghostData {
                    guard ghost.finalScore >= 0, ghost.finalScore <= Self.maxWireInt,
                          ghost.snapshots.count <= Self.maxGhostSnapshots else { return false }
                }
            }
        }
        return true
    }

    // MARK: - Initialization

    public init(
        matchID: String,
        createdAt: Date = Date(),
        currentRoundNumber: Int = 1,
        player1: PortablePlayer,
        player2: PortablePlayer? = nil,
        rounds: [PortableRound] = [],
        status: AttackMatchStatus = .active,
        currentTurnPlayerID: String
    ) {
        self.matchID = matchID
        self.createdAt = createdAt
        self.currentRoundNumber = currentRoundNumber
        self.player1 = player1
        self.player2 = player2
        self.rounds = rounds
        self.status = status
        self.currentTurnPlayerID = currentTurnPlayerID
    }
}
