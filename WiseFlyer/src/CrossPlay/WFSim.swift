// Swift port of the shared Wise Flyer fixed-step integrator used for cross-play
// "Race friends by link". Mirrors Tether/crates/wiseflyer-core/src/{sim,pipes}.rs
// operation-for-operation (Tether/tools/wiseflyer-ref-swift/Sources/wfref/Sim.swift): only
// + - * / on Double (IEEE-exact), no libm, no FMA (explicit temporaries), no CGFloat.
// Do NOT "tidy" the arithmetic: `a*b + c` must stay as written or hashes diverge from web.
// Classic mode keeps SpriteKit physics; only the race mode runs this.
import Foundation

let WFSim_DT: Double = 1.0 / 60.0
let WFSim_GRAVITY: Double = 1470.0
let WFSim_LINEAR_DAMPING: Double = 0.1
let WFSim_FLAP_VELOCITY: Double = 400.0
let WFSim_BIRD_W: Double = 26.0
let WFSim_BIRD_H: Double = 18.0
let WFSim_BIRD_X: Double = 100.0
let WFSim_GAP_MULT: Double = 9.0
let WFSim_MIN_PIPE_MULT: Double = 1.5
let WFSim_SCROLL_PER_FRAME: Double = 3.0
let WFSim_PIPE_W: Double = 52.0
let WFSim_FIRST_PIPE_PADDING: Double = 100.0
let WFSim_SPACING_RATIO: Double = 0.25
let WFSim_MIN_SPACING: Double = 100.0
let WFSim_FLOOR_H: Double = 108.0
let WFSim_UP_VAR: Double = 0.25
let WFSim_DOWN_VAR: Double = 0.35

struct WFSplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func nextU64() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextUnit() -> Double { Double(nextU64() >> 11) * (1.0 / 9_007_199_254_740_992.0) }
}

func wfFnv1a64(_ bytes: [UInt8]) -> UInt64 {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for b in bytes { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01b3 }
    return h
}

struct WFSimConfig { var width = 390.0; var height = 844.0; var floorH = WFSim_FLOOR_H }

struct WFPipeGen {
    var rng: WFSplitMix
    var lastRatio: Double? = nil
    init(seed: UInt64) { rng = WFSplitMix(seed: seed) }
    mutating func nextGap(sceneH: Double, floorH: Double, gap: Double, minPipe: Double) -> Double {
        let minY = floorH + minPipe
        let maxY = sceneH - gap - minPipe
        let range = maxY - minY
        if !(range > 0.0) {
            let center = floorH + (sceneH - floorH) / 2.0
            return center - gap / 2.0
        }
        if let prev = lastRatio {
            let lo = max(0.0, prev - WFSim_DOWN_VAR)
            let hi = min(1.0, prev + WFSim_UP_VAR)
            let r = hi - lo
            if r > 0.0 {
                let ratio = lo + rng.nextUnit() * r
                lastRatio = ratio
                return minY + ratio * range
            }
            return minY + prev * range
        }
        let ratio = rng.nextUnit()
        lastRatio = ratio
        return minY + ratio * range
    }
}

struct WFSimGame {
    var cfg: WFSimConfig
    var frame: UInt32 = 0
    var started = false
    var dead = false
    var score: UInt32 = 0
    var y: Double
    var vy: Double = 0
    var scroll: Double = 0
    var gen: WFPipeGen
    var gaps: [Double] = []
    var seed: UInt64

    init(seed: UInt64, cfg: WFSimConfig = WFSimConfig()) {
        self.cfg = cfg; self.seed = seed; y = cfg.height / 2.0; gen = WFPipeGen(seed: seed)
        ensureVisible()
    }
    /// Canonical generation window (see sim.rs `ensure_visible`).
    mutating func ensureVisible() {
        let p = pitch
        let t = (p + scroll - WFSim_FIRST_PIPE_PADDING) / p
        _ = gapAt(t > 0.0 ? Int(t) : 0)
    }
    var gapSize: Double { WFSim_BIRD_H * WFSim_GAP_MULT }
    var minPipe: Double { WFSim_BIRD_H * WFSim_MIN_PIPE_MULT }
    var pitch: Double {
        let minGap = cfg.floorH + minPipe
        let maxGap = cfg.height - gapSize - minPipe
        let off = maxGap - minGap
        let spacing = off > 0.0 ? max(off * WFSim_SPACING_RATIO, WFSim_MIN_SPACING) : WFSim_MIN_SPACING
        return WFSim_PIPE_W + spacing
    }
    func pipeX(_ i: Int) -> Double {
        let x0 = cfg.width + WFSim_FIRST_PIPE_PADDING + Double(i) * pitch
        return x0 - scroll
    }
    mutating func gapAt(_ i: Int) -> Double {
        while gaps.count <= i { gaps.append(gen.nextGap(sceneH: cfg.height, floorH: cfg.floorH, gap: gapSize, minPipe: minPipe)) }
        return gaps[i]
    }
    mutating func collides() -> Bool {
        let hw = WFSim_BIRD_W / 2.0, hh = WFSim_BIRD_H / 2.0
        if y - hh <= cfg.floorH || y + hh >= cfg.height { return true }
        let bl = WFSim_BIRD_X - hw, br = WFSim_BIRD_X + hw
        let p = pitch
        let t = (scroll + WFSim_BIRD_X - hw - cfg.width - WFSim_FIRST_PIPE_PADDING - WFSim_PIPE_W) / p
        var i = t > 0.0 ? Int(t) : 0
        while true {
            let x = pipeX(i)
            if x > br { break }
            if x + WFSim_PIPE_W >= bl {
                let g = gapAt(i)
                let top = g + gapSize
                if y - hh <= g || y + hh >= top { return true }
            }
            i += 1
        }
        return false
    }
    /// Returns bit0 flap, bit1 score, bit2 died.
    @discardableResult
    mutating func step(flap: Bool) -> Int {
        var ev = 0
        if dead { return ev }
        frame += 1
        if flap { started = true; vy = WFSim_FLAP_VELOCITY; ev |= 1 }
        if !started { return ev }
        let v = vy - WFSim_GRAVITY * WFSim_DT
        vy = v / (1.0 + WFSim_DT * WFSim_LINEAR_DAMPING)
        y = y + vy * WFSim_DT
        scroll = scroll + WFSim_SCROLL_PER_FRAME
        let cx = pipeX(Int(score)) + WFSim_PIPE_W / 2.0
        if cx < WFSim_BIRD_X { score += 1; ev |= 2 }
        if collides() { dead = true; ev |= 4 }
        ensureVisible()
        return ev
    }
    func snapshot() -> [UInt8] {
        var b: [UInt8] = []
        func le<T: FixedWidthInteger>(_ v: T) { var x = v.littleEndian; withUnsafeBytes(of: &x) { b.append(contentsOf: $0) } }
        le(frame); b.append(started ? 1 : 0); b.append(dead ? 1 : 0); le(score)
        le(y.bitPattern); le(vy.bitPattern); le(scroll.bitPattern); le(seed); le(gen.rng.state)
        if let r = gen.lastRatio { b.append(1); le(r.bitPattern) } else { b.append(0); le(UInt64(0)) }
        le(UInt32(gaps.count))
        for g in gaps { le(g.bitPattern) }
        return b
    }
    func stateHash() -> UInt64 { wfFnv1a64(snapshot()) }
}
