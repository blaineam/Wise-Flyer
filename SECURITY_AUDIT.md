# Security Audit Report: Wise Flyer

**Date:** 2026-04-06
**Scope:** Full source code, configuration, and build settings review
**App:** Wise Flyer (iOS SpriteKit game with GameCenter multiplayer & iMessage extension)

---

## Critical Vulnerabilities

### 1. Match State Serialization Without Integrity Checks — FIXED
- **Files:** `WiseFlyer/src/Attack/Models/AttackMatchCoder.swift`
- **Issue:** Match state was serialized via JSON + LZFSE compression with no HMAC, signature, or checksum.
- **Fix:** Added HMAC-SHA256 signing via `MatchDataSigning` (new `Shared/Helpers/MatchDataSigning.swift`). All encoded match data is now signed before storage and verified before decoding. Backwards-compatible with unsigned legacy data. Added `AttackMatchCoderError` for structured error handling.

### 2. Score Tampering — No Validation — FIXED
- **Files:** `WiseFlyer/src/Attack/Managers/AttackMatchManager.swift`, `WiseFlyer/GameCenter.swift`, `WiseFlyerMessages/iMessageMatchProvider.swift`
- **Issue:** Scores were accepted and submitted with zero validation.
- **Fix:** Added score range validation (0–9999) in `submitRoundAttempt()`, `reportScore()`, and `recordAttemptLocally()`. Added cross-validation between submitted score and `ghostData.finalScore` to detect mismatches.

### 3. iMessage URL-Based Match Injection — FIXED
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift`, `WiseFlyerCore/Models/PortableAttackMatch.swift`
- **Issue:** URL query parameters were decoded directly into match objects with no validation.
- **Fix:** Added post-decode validation in `extractMatch(from:)`: checks round number positivity, round existence, letter count bounds, attempt counts (max 2), and non-negative scores. Added `validate()` method to `PortableAttackMatch` called after all decode paths (binary, compressed JSON, legacy JSON). Added URL path component check to reject unexpected URL structures.

### 4. Custom URL Scheme Hijackable — NOTED
- **Files:** `WiseFlyer/Info.plist`
- **Issue:** The `wiseflyer://` custom URL scheme can be registered by any app on the device.
- **Status:** Not fixed in this pass — requires server-side apple-app-site-association file for Universal Links migration. Mitigated by match state validation added in fix #3.

---

## High Vulnerabilities

### 5. Insecure Data Storage — UserDefaults for Sensitive Data — FIXED
- **Files:** `Shared/Helpers/SecureStorage.swift` (new), `WiseFlyer/GameCenter.swift`, `WiseFlyerMessages/iMessageMatchProvider.swift`
- **Issue:** Player IDs and GameCenter status stored in unencrypted UserDefaults.
- **Fix:** Created `SecureStorage` Keychain wrapper with `kSecAttrAccessibleAfterFirstUnlock` protection. Migrated player ID storage and GameCenter enabled flag to Keychain. Added `migrateFromUserDefaults()` for one-time automatic migration of existing data. Note: non-sensitive transient match data (pending attempts, unsent results) remains in UserDefaults as it is ephemeral.

### 6. Player ID Spoofing — PARTIALLY FIXED
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift`
- **Issue:** Player IDs stored in UserDefaults, copyable across devices.
- **Fix:** Moved player ID storage to Keychain (not included in backups, not accessible on other devices). Full fix would require DeviceCheck API integration (server-side component needed).

### 7. Unsafe Deserialization Without Post-Decode Validation — FIXED
- **Files:** `WiseFlyerCore/Models/PortableAttackMatch.swift`, `WiseFlyer/src/Attack/Models/AttackMatchCoder.swift`
- **Issue:** No invariant validation after binary/JSON deserialization.
- **Fix:** Added `validate()` method to `PortableAttackMatch` checking: positive round numbers, non-empty rounds, current round existence, letter count bounds, max 2 attempts per round, non-negative scores. Added `validateMatch()` to `AttackMatchCoder.decode()` with equivalent checks for the GameCenter `AttackMatch` type. All three decode paths (binary, compressed JSON, legacy JSON) now call validation.

### 8. Extensive Debug Logging in Production Code — FIXED
- **Files:** All Swift source files across WiseFlyer, WiseFlyerMessages, and Shared targets
- **Issue:** 200+ `print()` statements leaked player IDs, match state, and device info in production.
- **Fix:** Wrapped all `print()` calls in `#if DEBUG` / `#endif` compilation guards across all source files. Production builds will contain zero debug output.

### 9. ENABLE_TESTABILITY + Missing Symbol Stripping — FIXED
- **Files:** `WiseFlyer.xcodeproj/project.pbxproj`
- **Issue:** `ENABLE_TESTABILITY = YES` exposed internals; release builds didn't strip symbols.
- **Fix:** Set `ENABLE_TESTABILITY = NO`. Set `STRIP_INSTALLED_PRODUCT = YES` and `STRIP_SWIFT_SYMBOLS = YES` in Release configuration to prevent reverse engineering.

### 10. Bundled Legacy IPA — FIXED
- **Files:** `WiseFlyer/Wise Flyer 1.5/` (deleted)
- **Issue:** An extracted IPA from 2014 was bundled in the source tree, containing outdated code and a potential supply chain risk.
- **Fix:** Removed the entire `Wise Flyer 1.5` directory from the repository.

### 11. Player Display Name Not Sanitized — FIXED
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift`
- **Issue:** `UIDevice.current.name` was used with only length truncation.
- **Fix:** Added sanitization to strip control characters and default-ignorable Unicode code points before truncating to 20 characters.

### 12. Match Data Size Not Enforced — FIXED
- **Files:** `WiseFlyer/src/Attack/Models/AttackMatchCoder.swift`
- **Issue:** Only a warning was logged when match data approached 64KB; no hard rejection.
- **Fix:** Added hard size enforcement — `encode()` now throws `AttackMatchCoderError.dataTooLarge` if signed data exceeds 64KB. `decode()` rejects oversized payloads before decompression.

---

## Summary

| Severity | Count | Fixed | Remaining |
|----------|-------|-------|-----------|
| **Critical** | 4 | 3 | 1 (URL scheme — needs server-side Universal Links) |
| **High** | 8 | 7 | 1 (Player ID — needs DeviceCheck API server component) |

### New Files Added
- `Shared/Helpers/SecureStorage.swift` — Keychain wrapper for sensitive data
- `Shared/Helpers/MatchDataSigning.swift` — HMAC-SHA256 match data signing

### Positive Findings
- No hardcoded API keys or secrets
- No `NSAllowsArbitraryLoads` — default ATS (HTTPS-only) is active
- Minimal entitlements (GameCenter only)
- Seed generation uses `SecRandomCopyBytes` (cryptographically secure)

### Remaining Items (Require Server-Side Work)
1. **Universal Links migration** — Replace `wiseflyer://` custom scheme with apple-app-site-association verified links
2. **DeviceCheck API** — Tie player identity to hardware attestation for anti-spoofing
