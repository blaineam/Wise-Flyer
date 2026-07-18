// Knox 🦊 audit config for Wise Flyer — a SpriteKit side-scroller (grown out of
// an upstream Flappy Bird port) with an asynchronous "Attack" mode played over
// Game Center turn-based matches AND inside an iMessage extension, with ghost
// replays. Resolved by `knox audit "Wise Flyer"`. This file lives WITH the repo
// so the audit surface travels with the code.
//
// ── WHY `root` IS SET EXPLICITLY ──────────────────────────────────────────────
// The git root is "<Apps>/Wise Flyer/Wise Flyer", one level below the folder
// Knox discovers by name, so a re-export shim sits at
// "<Apps>/Wise Flyer/knox.config.mjs". Knox resolves a relative `root` against
// the config file's own directory — which would be the OUTER folder when loaded
// through the shim. Pinning `root` to this file's directory makes every scope
// path correct from either load path.
//
// ── THE ONE THING THAT MAKES THIS APP INTERESTING ────────────────────────────
// Wise Flyer has no backend of its own: no server, no API keys, no payment, no
// telemetry (PrivacyInfo.xcprivacy declares no tracking and no collected data),
// and its only entitlement is Game Center. What it DOES have is a genuinely
// untrusted input channel — an iMessage extension that decodes a match authored
// by ANOTHER PERSON out of a URL, plus Game Center turn data from an opponent.
//
// ── THERE IS A PRIOR AUDIT — READ IT, THEN VERIFY IT ─────────────────────────
// SECURITY_AUDIT.md (2026-04-06) documents ~10 findings and their fixes:
// HMAC-SHA256 match signing (MatchDataSigning), post-decode validation on
// PortableAttackMatch and AttackMatchCoder, score range clamping, a Keychain
// wrapper (SecureStorage) replacing UserDefaults for the player id, print()
// stripped behind #if DEBUG, ENABLE_TESTABILITY=NO + symbol stripping. That
// document is a CONTEXT DOC, not a certificate. Knox's job is to check the
// fixes actually hold on every path, and to look at the seams the prior pass
// did not — see the threat model for two specific ones.

import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

export default {
  project: 'Wise Flyer',
  root: dirname(fileURLToPath(import.meta.url)),

  scope: [
    // ── THE crown jewel: the iMessage extension. It receives a URL authored by
    //    another user and turns it into playable match state.
    'WiseFlyerMessages',                        // MessagesViewController, iMessageGameplayController, iMessageMatchProvider

    // ── The peer-authored data model and its validation, plus the integrity
    //    layer the prior audit added. MatchDataSigning is the highest-value
    //    read in the repo (see the threat model's note on where its key lives).
    'Shared/Models/PortableAttackMatch.swift',
    'Shared/Models/GhostReplayData.swift',
    'Shared/Models/AttackLetter.swift',
    'Shared/Models/AttackMatchStatus.swift',
    'Shared/Helpers/MatchDataSigning.swift',
    'Shared/Helpers/SecureStorage.swift',

    // ── Game Center: the other untrusted transport, plus score submission.
    'WiseFlyer/GameCenter.swift',
    'WiseFlyer/src/Attack/Models',              // AttackMatch, AttackMatchCoder
    'WiseFlyer/src/Attack/Managers',            // AttackMatchManager (turn orchestration, score submit)

    // ── Determinism: an Attack match is fair only because both sides derive the
    //    same pipes from a shared seed. Seed handling is score-integrity code.
    'Shared/Engine/SeededRandom.swift',
    'Shared/Engine/PipeGenerator.swift',
    'Shared/Engine/GamePhysics.swift',
    'WiseFlyer/src/Models/Score.swift',

    // ── The custom URL scheme entry point, the declared privacy posture, and
    //    the entitlement set. SECURITY_AUDIT.md finding #4 (hijackable
    //    wiseflyer:// scheme) is still open by its own admission.
    'WiseFlyer/AppDelegate.swift',
    'WiseFlyer/WiseFlyerApp.swift',
    'WiseFlyer/Info.plist',
    'WiseFlyer/WiseFlyer.entitlements',
    'WiseFlyer/PrivacyInfo.xcprivacy',
  ],

  focusAreas: [
    'input-validation',   // peer-authored URL/match data → decoder → game model
    'deserialization',
    'business-logic',     // seed/turn/score integrity vs. a cheating opponent
    'crypto',             // the HMAC layer: is it doing what it claims?
    'key-management',     // where the HMAC key and player id actually live
    'platform',           // extension sandbox, keychain access groups, URL scheme
    'privacy',
  ],

  threatModel: `
    Wise Flyer is a local SpriteKit game with asynchronous peer play and NO
    server of its own. No accounts of the developer's, no API keys, no payment,
    no telemetry. The only entitlement is Game Center. Findings that presuppose
    a backend, TLS configuration, or session management do not apply.

    Attacker capabilities:

      - A MALICIOUS iMESSAGE CORRESPONDENT — the crown jewel. An iMessage
        extension parses a payload authored entirely by another person BEFORE
        the recipient does anything but tap the bubble, in a process with a much
        tighter memory budget than an app. The attacker controls the whole URL.
        SECURITY_AUDIT.md #3/#7 added post-decode validation to
        PortableAttackMatch.validate() and a URL path-component check; verify
        that on EVERY decode path (binary, compressed JSON, legacy JSON) and ask
        the questions validation alone does not answer:
          * Is the DECOMPRESSED size bounded before allocation, or can a small
            bubble expand into an extension OOM/jetsam? (Bounds checks on
            decoded FIELDS do not stop a decompression bomb — the allocation
            happens first.)
          * Do NaN/Inf or absurd floats survive into GhostReplayData replay,
            GamePhysics, or SpriteKit node geometry?
          * Does a failed or partial decode fail CLOSED, or into a half-built
            match the bubble then renders?
          * GhostReplayData is a REPLAY STREAM — an unbounded, attacker-sized
            array of samples. Is its length capped before it is decoded and
            played back?

      - A MALICIOUS GAME CENTER OPPONENT sending crafted GKTurnBasedMatch data:
        the same deserialisation problem through AttackMatchCoder (JSON+LZFSE),
        plus turn integrity — replaying or skipping turns, resurrecting a
        finished match, or driving the local client into submitting a score it
        did not earn to the Rankings leaderboard.

      - SPECIFIC SEAM #1 THE PRIOR AUDIT UNDER-STATES — the HMAC's actual
        security property. MatchDataSigning generates a 32-byte RANDOM key on
        first use and stores it in the LOCAL keychain via SecureStorage. A key
        only this device has cannot authenticate data that arrived FROM SOMEONE
        ELSE. So the HMAC is a LOCAL-STORAGE integrity/self-tamper control, not
        an in-transit one — despite MatchDataSigning's own header comment
        ("Prevents tampering with serialized match state in transit") and
        SECURITY_AUDIT.md #1 framing it that way. Determine what actually
        happens when peer-authored data arrives carrying no valid HMAC under the
        local key: the fix is documented as "backwards-compatible with unsigned
        legacy data", which is exactly the shape of a signature check an
        attacker can skip by simply not signing. If verification is optional,
        say so plainly — the risk is not the HMAC itself but the false
        confidence the audit document places in it.

      - SPECIFIC SEAM #2 — keychain access groups across the process boundary.
        The app carries WiseFlyer.entitlements (Game Center only); the
        WiseFlyerMessages appex has NO entitlements file at all, so no
        keychain-sharing group and no App Group. Both the app and the extension
        use SecureStorage. Work out whether they are reading the SAME keychain
        items or two disjoint per-process ones, and what that means for the
        player id, the HMAC key, and any state the two are assumed to share.
        Silent divergence here would make signatures written by one side
        unverifiable by the other.

      - A HOSTILE APP ON THE DEVICE registering the wiseflyer:// URL scheme.
        SECURITY_AUDIT.md #4 acknowledges this is unfixed pending Universal
        Links. Assess what a URL from an arbitrary local app can reach through
        AppDelegate/WiseFlyerApp — the mitigation claimed is the match-state
        validation from #3, so the question is whether the URL entry point
        shares that validation path or bypasses it.

      - A LOCAL TAMPERER with an unlocked device editing UserDefaults. Pending
        attempts and unsent results were deliberately LEFT in UserDefaults as
        "ephemeral" (#5). Relevant where a tampered ephemeral value is later
        submitted to Game Center as a score.

      - NOT in scope: a Wise Flyer server (there is none), a network MITM (the
        app makes no requests of its own), and Apple's Game Center / iMessage
        infrastructure itself.

    Trust boundaries:
      - The WiseFlyerMessages extension process ↔ the sender's URL. Hostile
        until validated.
      - App ↔ extension. NOTE there is no App Group and no keychain-sharing
        entitlement — so this boundary may be harder than the code assumes.
      - App ↔ Game Center (opponent-authored turn data; the Rankings leaderboard).
      - App ↔ any local app that can open wiseflyer://.

    Crown jewels (deliberately modest — this is a game):
      - Availability + memory safety of the iMessage extension when parsing and
        replaying a hostile bubble. A crash or OOM there is remotely triggerable
        by anyone who can message the user.
      - The truth of the integrity story: whether match data that a peer
        supplied is actually validated, and whether the HMAC layer provides the
        property the code comments claim.
      - Integrity of anything submitted to the Game Center Rankings leaderboard.
      - The declared privacy posture (no tracking, no collected data) actually
        holding — including that the #8 print()-stripping really covers release
        builds, since those logs previously leaked player ids and match state.
  `,

  acceptedRisks: [
    { id: 'accepted.no-backend-no-network', note: 'Wise Flyer ships no server, no accounts, and no telemetry; PrivacyInfo.xcprivacy declares no tracking and no collected data types. Findings presupposing a backend, auth, session management, or TLS do not apply. If you find code that sends data off-device outside Game Center / iMessage, flag it loudly — it would contradict the declared privacy manifest.' },
    { id: 'accepted.opponent-can-cheat-own-score', note: 'With no authoritative server, an opponent can misreport their own progress in a peer match; adding a server is out of scope. Report integrity findings only where a peer influences the LOCAL player\'s state, persisted values, or a Game Center leaderboard submission.' },
    { id: 'accepted.local-defaults-not-tamper-proof', note: 'Pending attempts and unsent results remain in UserDefaults (SECURITY_AUDIT.md #5 deliberately left them there as ephemeral, non-sensitive). Local self-cheating is accepted; laundering a tampered local value into a Game Center leaderboard is NOT.' },
    { id: 'accepted.url-scheme-hijackable-known', note: 'SECURITY_AUDIT.md #4: the wiseflyer:// custom URL scheme is registrable by any app on the device, unfixed pending a Universal Links migration that needs an apple-app-site-association file. Do not re-report the bare fact that a custom scheme is hijackable. DO report what an attacker-supplied URL can actually reach — specifically whether the URL entry point runs the same match-state validation that finding #3 added, since that validation is the claimed mitigation.' },
    { id: 'accepted.player-id-spoofing-partial', note: 'SECURITY_AUDIT.md #6: player-id spoofing is only PARTIALLY fixed (moved to Keychain; a full fix would need DeviceCheck plus a server component that does not exist). Do not re-report the residual as a new finding. DO report any NEW way to spoof or confuse identity, and any place the partial fix is assumed to be complete.' },
    { id: 'accepted.upstream-sprity-bird-heritage', note: 'The repo carries visible heritage from the upstream SprityBird / Flappy Bird Swift port: a stale README, an unused SprityBirdInSwift scheme, and older-style UIKit/SpriteKit controller code. Cosmetic/legacy-style findings there are not security issues. The orphaned WiseFlyerCore/ and WiseFlyerUITests/ directories are tracked in git but referenced nowhere in the Xcode project — they are DEAD CODE that ships in no target, so do not spend audit budget on them (and do not treat their contents as the live implementation; the live models are under Shared/).' },
    { id: 'accepted.novel-hmac-construction-scope', note: 'MatchDataSigning uses CommonCrypto HMAC-SHA256 with a locally-generated random key — a standard primitive, correctly chosen. Do not flag "custom crypto" as such. The in-scope question is the PROPERTY it delivers (local-storage integrity, not peer authentication) and whether verification can be skipped via the documented unsigned-legacy-data compatibility path.' },
  ],

  contextDocs: ['SECURITY_AUDIT.md'],
};
