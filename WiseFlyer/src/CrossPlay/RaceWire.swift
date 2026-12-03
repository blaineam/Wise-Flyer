import Foundation
import TetherKit

/// Wire format of a Wise Flyer cross-play race. Matches `Tether/web/public/wiseflyer/wf-net.js`:
///   host → all   `{k:"wf-start", seed:"<u64 decimal>"}`   (web hosts may add w/h; ignored, the world is canonical 390×844)
///   everyone     `{k:"wf-tap", f}`                        flap applied on sim frame `f` (1-based)
///   everyone     `{k:"wf-end", f, score, hash}`           died on frame `f`; `hash` = decimal u64 state hash
/// Seeds and hashes cross the wire as decimal strings (JSON numbers lose u64 precision in JS).
enum RaceMsg: GameMessage, Equatable {
    case start(seed: String)
    case tap(frame: Int)
    case end(frame: Int, score: Int, hash: String)
    /// A kind this build does not know (forward compatibility / other games).
    case unknown(String)

    private enum K: String, CodingKey { case k, seed, f, score, hash }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        switch try c.decode(String.self, forKey: .k) {
        case "wf-start": self = .start(seed: try c.decode(String.self, forKey: .seed))
        case "wf-tap": self = .tap(frame: try c.decode(Int.self, forKey: .f))
        case "wf-end":
            self = .end(frame: try c.decode(Int.self, forKey: .f),
                        score: try c.decodeIfPresent(Int.self, forKey: .score) ?? 0,
                        hash: try c.decode(String.self, forKey: .hash))
        case let other: self = .unknown(other)
        }
    }

    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: K.self)
        switch self {
        case .start(let seed): try c.encode("wf-start", forKey: .k); try c.encode(seed, forKey: .seed)
        case .tap(let f): try c.encode("wf-tap", forKey: .k); try c.encode(f, forKey: .f)
        case .end(let f, let score, let hash):
            try c.encode("wf-end", forKey: .k); try c.encode(f, forKey: .f)
            try c.encode(score, forKey: .score); try c.encode(hash, forKey: .hash)
        case .unknown(let k): try c.encode(k, forKey: .k)
        }
    }

    /// A host-chosen seed that is a valid u64 decimal string, else nil.
    static func parseSeed(_ s: String) -> UInt64? { UInt64(s) }
}
