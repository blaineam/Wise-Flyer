//
//  MatchDataSigning.swift
//  WiseFlyer
//
//  HMAC-SHA256 signing and verification for match data integrity.
//  Prevents tampering with serialized match state in transit.
//

import Foundation
import CommonCrypto

/// Provides HMAC-SHA256 signing and verification for match data.
struct MatchDataSigning {

    /// Signing key derived from app-specific secret + device identity.
    /// Each device has a unique signing key stored in Keychain.
    private static var signingKey: Data {
        let keychainKey = "WiseFlyerHMACKey"
        if let existing = SecureStorage.getData(forKey: keychainKey) {
            return existing
        }
        // Generate a new 32-byte random key
        var key = Data(count: 32)
        key.withUnsafeMutableBytes { buffer in
            _ = SecRandomCopyBytes(kSecRandomDefault, 32, buffer.baseAddress!)
        }
        _ = SecureStorage.setData(key, forKey: keychainKey)
        return key
    }

    /// Sign data with HMAC-SHA256.
    /// Returns the original data prefixed with a 32-byte HMAC.
    static func sign(_ data: Data) -> Data {
        let key = signingKey
        var hmac = Data(count: Int(CC_SHA256_DIGEST_LENGTH))
        hmac.withUnsafeMutableBytes { hmacBuffer in
            data.withUnsafeBytes { dataBuffer in
                key.withUnsafeBytes { keyBuffer in
                    CCHmac(
                        CCHmacAlgorithm(kCCHmacAlgSHA256),
                        keyBuffer.baseAddress!, key.count,
                        dataBuffer.baseAddress!, data.count,
                        hmacBuffer.baseAddress!
                    )
                }
            }
        }
        return hmac + data
    }

    /// Verify and extract signed data.
    /// Returns the original data if the HMAC is valid, nil otherwise.
    static func verify(_ signedData: Data) -> Data? {
        let hmacLength = Int(CC_SHA256_DIGEST_LENGTH)
        guard signedData.count > hmacLength else { return nil }

        let providedHMAC = signedData.prefix(hmacLength)
        let payload = signedData.suffix(from: hmacLength)

        let key = signingKey
        var expectedHMAC = Data(count: hmacLength)
        expectedHMAC.withUnsafeMutableBytes { hmacBuffer in
            payload.withUnsafeBytes { dataBuffer in
                key.withUnsafeBytes { keyBuffer in
                    CCHmac(
                        CCHmacAlgorithm(kCCHmacAlgSHA256),
                        keyBuffer.baseAddress!, key.count,
                        dataBuffer.baseAddress!, payload.count,
                        hmacBuffer.baseAddress!
                    )
                }
            }
        }

        // Constant-time comparison to prevent timing attacks
        guard constantTimeEqual(providedHMAC, expectedHMAC) else {
            return nil
        }

        return Data(payload)
    }

    /// Constant-time comparison of two Data values.
    private static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var result: UInt8 = 0
        for i in 0..<a.count {
            result |= a[i] ^ b[i]
        }
        return result == 0
    }
}
