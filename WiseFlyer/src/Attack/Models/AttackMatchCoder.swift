//
//  AttackMatchCoder.swift
//  WiseFlyer
//
//  Serialization utilities for Attack match data.
//  Uses JSON encoding with LZFSE compression to fit within
//  GKTurnBasedMatch's 64KB matchData limit.
//

import Foundation

/// Handles encoding and decoding of AttackMatch for GKTurnBasedMatch.matchData
struct AttackMatchCoder {

    /// Encode an AttackMatch to compressed Data for storage
    /// - Parameter match: The match to encode
    /// - Returns: LZFSE-compressed JSON data
    /// - Throws: Encoding or compression errors
    static func encode(_ match: AttackMatch) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970

        let json = try encoder.encode(match)

        // Compress with LZFSE for efficient storage
        let compressed = try (json as NSData).compressed(using: .lzfse) as Data

        // Log size for debugging
        print("📦 AttackMatch encoded: \(json.count) bytes JSON → \(compressed.count) bytes compressed")

        // Warn if approaching limit (64KB)
        if compressed.count > 50_000 {
            print("⚠️ Warning: Match data approaching 64KB limit (\(compressed.count) bytes)")
        }

        return compressed
    }

    /// Decode an AttackMatch from compressed Data
    /// - Parameter data: LZFSE-compressed JSON data
    /// - Returns: Decoded AttackMatch
    /// - Throws: Decompression or decoding errors
    static func decode(_ data: Data) throws -> AttackMatch {
        // Decompress from LZFSE
        let decompressed = try (data as NSData).decompressed(using: .lzfse) as Data

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        return try decoder.decode(AttackMatch.self, from: decompressed)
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
}
