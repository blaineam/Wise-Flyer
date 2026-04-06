# Security Audit Report: Wise Flyer

**Date:** 2026-04-06
**Scope:** Full source code, configuration, and build settings review
**App:** Wise Flyer (iOS SpriteKit game with GameCenter multiplayer & iMessage extension)

---

## Critical Vulnerabilities

### 1. Match State Serialization Without Integrity Checks
- **Files:** `WiseFlyer/src/Attack/Models/AttackMatchCoder.swift:43-51`
- **Issue:** Match state is serialized via JSON + LZFSE compression with **no HMAC, signature, or checksum**. Any player can modify the compressed match data and resubmit it, allowing them to alter scores, round numbers, letter counts, or opponent data.
- **Recommendation:** Add HMAC-SHA256 signing to all serialized match data. Verify signature before deserialization.

### 2. Score Tampering — No Server-Side Validation
- **Files:** `WiseFlyer/src/Attack/Managers/AttackMatchManager.swift:470-528`, `WiseFlyer/GameCenter.swift:50-60`
- **Issue:** `submitRoundAttempt(score:)` accepts an arbitrary integer and stores it directly in match state. `reportScore()` submits client-provided scores to GameCenter leaderboards with zero validation. No cryptographic proof, replay verification, or server-side check exists.
- **Recommendation:** Validate scores server-side using ghost replay data. Sign scores cryptographically before submission.

### 3. iMessage URL-Based Match Injection
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift:272-279, 363-384`
- **Issue:** Match state is passed via `wiseflyer://imessage-attack?...` URLs with only base64 encoding. The URL query parameter is decoded directly into a `PortableAttackMatch` with no signature verification. An attacker can craft a malicious URL containing a fabricated match state.
- **Recommendation:** Sign match state payloads. Reject unsigned or tampered URLs.

### 4. Custom URL Scheme Hijackable
- **Files:** `WiseFlyer/Info.plist:51-61`, `WiseFlyerMessages/iMessageMatchProvider.swift:272-276`
- **Issue:** The `wiseflyer://` custom URL scheme is registered but has no mechanism to prevent other apps from registering the same scheme and intercepting deep links (iOS does not guarantee uniqueness of custom URL schemes). Only basic scheme/host checks are performed.
- **Recommendation:** Migrate to Universal Links (apple-app-site-association) for secure, app-verified deep linking.

---

## High Vulnerabilities

### 5. Insecure Data Storage — UserDefaults for Sensitive Data
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift:290-297, 328-348, 461, 469-479`, `WiseFlyer/src/Models/Score.swift:34-39`, `WiseFlyer/GameCenter.swift:28-29, 38-39`
- **Issue:** Player IDs, match state, pending attempts with scores, and GameCenter status flags are stored in `UserDefaults`, which is unencrypted, included in backups, and accessible on jailbroken devices.
- **Recommendation:** Move player IDs and match-sensitive data to Keychain. Encrypt match state if persistence is needed.

### 6. Player ID Spoofing
- **Files:** `WiseFlyerMessages/iMessageMatchProvider.swift:282-300`
- **Issue:** Player IDs are generated from `UIDevice.current.identifierForVendor` + UUID and stored in UserDefaults. No validation ties these IDs to the actual device or player. Copying UserDefaults to another device allows impersonation.
- **Recommendation:** Tie player identity to GameCenter authentication or use device attestation (DeviceCheck API).

### 7. Unsafe Deserialization Without Post-Decode Validation
- **Files:** `WiseFlyerCore/Models/PortableAttackMatch.swift:386-557`
- **Issue:** Binary deserialization reads fields with bounds checks but performs no validation of invariants after decoding (e.g., valid player count, round number ranges, letter count bounds). Malformed data could produce invalid game states.
- **Recommendation:** Validate all decoded fields against expected ranges and invariants before using the deserialized object.

### 8. Extensive Debug Logging in Production Code
- **Files:** Throughout codebase (200+ `print()` statements)
- **Issue:** `print()` calls log player IDs (even if truncated), match IDs, game state transitions, device identifiers, and UserDefaults keys. These logs are accessible via Console, crash reports, and forensic tools.
- **Recommendation:** Replace `print()` with `os.Logger` using appropriate privacy levels (`.private` for PII). Conditionally compile debug logging out of release builds.

### 9. ENABLE_TESTABILITY in Debug Build
- **Files:** `WiseFlyer.xcodeproj/project.pbxproj:542`
- **Issue:** `ENABLE_TESTABILITY = YES` in debug configuration exposes internal APIs for testing. While only in debug, if a debug build is distributed it bypasses access controls.
- **Recommendation:** Ensure testability is disabled in any distributed build configuration.

---

## Summary

| Severity | Count | Key Categories |
|----------|-------|----------------|
| **Critical** | 4 | Match state tampering, score manipulation, URL injection, scheme hijacking |
| **High** | 5 | Insecure storage, player ID spoofing, deserialization, debug logging, testability |

### Positive Findings
- No hardcoded API keys or secrets
- No `NSAllowsArbitraryLoads` — default ATS (HTTPS-only) is active
- Minimal entitlements (GameCenter only)
- Seed generation uses `SecRandomCopyBytes` (cryptographically secure)

### Top 3 Recommended Fixes
1. **Add HMAC-SHA256 signatures** to all match state serialization/deserialization paths
2. **Move sensitive data from UserDefaults to Keychain** (player IDs, match state)
3. **Strip debug logging from release builds** using compile-time flags (`#if DEBUG`)
