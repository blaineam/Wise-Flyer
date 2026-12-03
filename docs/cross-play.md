# Race friends by link (cross-play)

Entry point: the **RACE** button (`hud.raceButton`) on the title / game-over HUD → `RaceView`
(`WiseFlyer/src/CrossPlay/`). The classic SpriteKit game, Game Center and the iMessage Attack flow are
not touched.

## Pieces

| File | Role |
|---|---|
| `WFSim.swift` | Swift port of the shared fixed-step integrator (`Tether/tools/wiseflyer-ref-swift/Sources/wfref/Sim.swift`). Pure `+ - * /` on `Double`; keep expressions exactly as written (no `a*b + c` "tidying", no libm). |
| `RaceWire.swift` | `RaceMsg` — `wf-start {seed}`, `wf-tap {f}`, `wf-end {f, score, hash}`; identical to `Tether/web/public/wiseflyer/wf-net.js`. |
| `RaceSession.swift` | Port of the web `Race`: local sim + one re-simulated sim per opponent (late taps → rewind/replay, `wf-end` hash check). |
| `RaceModel.swift` | Owns the TetherKit `Lobby`, phases (lobby → racing → results), offline monitor, reconnect re-announce. |
| `RaceScene.swift` | SpriteKit *view* of the sim (no physics bodies): 60 Hz fixed step, render interpolation, canonical 390×844 world fitted to the screen. |
| `RaceView.swift` | Lobby (TetherKit `LobbyView`), field HUD, results. |

## Wire / determinism rules

- Only taps cross the network; every peer re-simulates every other peer. Seeds and hashes are decimal u64 strings.
- The world is always the canonical 390×844 (floor 108) so web and iOS pipes/pitch match; the scene letterboxes it.
- The host is the lowest relay peer id and migrates on leave; only the current host's `wf-start` is honoured.
- Relay: `Info.plist` key `TetherRelayURL` (default `https://tether-relay.wemiller.workers.dev`). Invite link = `<relay>/?c=CODE`.

## Tests

- `WFSimGoldenTests` replays `WiseFlyerTests/CrossPlay/golden.json` (a copy of
  `Tether/crates/wiseflyer-core/tests/golden.json`) bit-for-bit. Refresh the copy when Tether regenerates goldens.
- `RaceWireTests` / `RaceSessionTests`: wire format, late-tap rewind, hash verification, tamper detection, leave handling.
