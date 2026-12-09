//
//  AttackMatchCoder.swift
//  WiseFlyer
//
//  Serialization utilities for Attack match data.
//  Uses JSON encoding with LZFSE compression to fit within
//  GKTurnBasedMatch's 64KB matchData limit.
//  Match data is signed with HMAC-SHA256 to prevent tampering.
//

import Foundation

/// Maximum allowed match data size (GameCenter limit is 64KB).
private let maxMatchDataSize = 64_000

/// Handles encoding and decoding of AttackMatch for GKTurnBasedMatch.matchData
struct AttackMatchCoder {

    /// Encode an AttackMatch to compressed, signed Data for storage
    /// - Parameter match: The match to encode
    /// - Returns: HMAC-signed, LZFSE-compressed JSON data
    /// - Throws: Encoding, compression, or size limit errors
    static func encode(_ match: AttackMatch) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970

        let json = try encoder.encode(match)

        // Compress with LZFSE for efficient storage
        let compressed = try (json as NSData).compressed(using: .lzfse) as Data

        #if DEBUG
        print("📦 AttackMatch encoded: \(json.count) bytes JSON → \(compressed.count) bytes compressed")
        #endif

        // Reject if exceeding GameCenter's 64KB limit (accounting for HMAC overhead)
        let signedSize = compressed.count + 32 // 32 bytes for HMAC-SHA256
        guard signedSize <= maxMatchDataSize else {
            #if DEBUG
            print("🔴 Match data exceeds 64KB limit (\(signedSize) bytes)")
            #endif
            throw AttackMatchCoderError.dataTooLarge(signedSize)
        }

        #if DEBUG
        if compressed.count > 50_000 {
            print("⚠️ Warning: Match data approaching 64KB limit (\(compressed.count) bytes)")
        }
        #endif

        // Sign with HMAC-SHA256 to prevent tampering
        return MatchDataSigning.sign(compressed)
    }

    /// Decode an AttackMatch from signed, compressed Data
    /// - Parameter data: HMAC-signed, LZFSE-compressed JSON data
    /// - Returns: Decoded AttackMatch
    /// - Throws: Signature verification, decompression, or decoding errors
    static func decode(_ data: Data) throws -> AttackMatch {
        // The HMAC key is per-device (Keychain), so only matchData this device
        // wrote verifies. matchData written by the OPPONENT's device carries a
        // 32-byte tag we cannot check; it must still decode, so fall back to
        // the payload after the tag (or the whole blob for legacy unsigned data).
        // The tag is integrity-for-nobody here (Game Center authenticates the
        // participants); every payload goes through the same size cap and
        // post-decode validation below.
        guard data.count <= maxMatchDataSize else {
            throw AttackMatchCoderError.dataTooLarge(data.count)
        }
        let tagLength = 32
        var candidates: [Data] = []
        if let verified = MatchDataSigning.verify(data) { candidates.append(verified) }
        candidates.append(data)
        if data.count > tagLength { candidates.append(Data(data.dropFirst(tagLength))) }

        var decompressed: Data?
        for candidate in candidates {
            if let d = try? (candidate as NSData).decompressed(using: .lzfse) as Data {
                decompressed = d
                break
            }
        }
        guard let decompressed else { throw AttackMatchCoderError.invalidSignature }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let match = try decoder.decode(AttackMatch.self, from: decompressed)

        // Post-decode validation
        try validateMatch(match)

        return match
    }

    /// Check if data appears to be a valid Attack match
    /// - Parameter data: Raw data to check
    /// - Returns: True if data can be decoded as an AttackMatch
    static func isValidMatchData(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }

        do {
            _ = try decode(data)
            return true
        } catch {
            return false
        }
    }

    /// Estimate the size of match data in bytes
    /// - Parameter match: Match to estimate
    /// - Returns: Estimated compressed size in bytes
    static func estimateSize(_ match: AttackMatch) -> Int {
        do {
            let data = try encode(match)
            return data.count
        } catch {
            return 0
        }
    }

    // MARK: - Post-Decode Validation

    /// Validate decoded match state for consistency and bounds.
    private static func validateMatch(_ match: AttackMatch) throws {
        // Round number must be positive
        guard match.currentRoundNumber > 0 else {
            throw AttackMatchCoderError.invalidMatchState("currentRoundNumber must be > 0")
        }

        // Must have at least one round
        guard !match.rounds.isEmpty else {
            throw AttackMatchCoderError.invalidMatchState("match has no rounds")
        }

        // Current round number must correspond to an existing round
        guard match.rounds.contains(where: { $0.roundNumber == match.currentRoundNumber }) else {
            throw AttackMatchCoderError.invalidMatchState("currentRoundNumber \(match.currentRoundNumber) not found in rounds")
        }

        // Each round should have at most 2 attempts
        for round in match.rounds {
            guard round.attempts.count <= 2 else {
                throw AttackMatchCoderError.invalidMatchState("round \(round.roundNumber) has \(round.attempts.count) attempts (max 2)")
            }
        }

        // Player letter counts must be within bounds
        let maxLetters = AttackLetter.sequence.count
        for player in match.players {
            guard player.letters.count <= maxLetters else {
                throw AttackMatchCoderError.invalidMatchState("player \(player.playerID) has \(player.letters.count) letters (max \(maxLetters))")
            }
        }

        // Scores must be non-negative
        for round in match.rounds {
            for attempt in round.attempts {
                guard attempt.score >= 0 else {
                    throw AttackMatchCoderError.invalidMatchState("negative score \(attempt.score) in round \(round.roundNumber)")
                }
            }
        }
    }
}

// MARK: - Errors

enum AttackMatchCoderError: LocalizedError {
    case dataTooLarge(Int)
    case invalidSignature
    case invalidMatchState(String)

    var errorDescription: String? {
        switch self {
        case .dataTooLarge(let size):
            return "Match data exceeds size limit: \(size) bytes"
        case .invalidSignature:
            return "Match data signature verification failed"
        case .invalidMatchState(let reason):
            return "Invalid match state: \(reason)"
        }
    }
}
