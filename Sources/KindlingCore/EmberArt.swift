import Foundation

/// Ember's pixel art: animation frames, wearable overlays and trinkets.
/// '.' is see-through; letters pick a color (see EmberColors).
public struct EmberSpriteSet: Sendable {
    public let frames: [String: [String]]
    public let accessories: [String: [String]]
    public let trinkets: [String: [String]]
    /// Extra colors this art uses, by letter.
    public let colors: [Character: UInt32]
    /// Which part of Ember each accessory follows: "head", "face" or "neck".
    public let anchors: [String: String]
    /// How far each part moves in each frame, so accessories stay put on Ember.
    public let anchorOffsets: [String: [String: (Int, Int)]]

    public static let width = 24
    public static let height = 28
    /// Empty rows added above the art so hats and the halo have room when Ember hops.
    public static let headroom = 5
    public static let trinketSize = 10
    public static let requiredFrames = ["idle", "blink", "listen1", "listen2", "listen3",
                                        "think1", "think2", "happy1", "happy2", "sleep"]

    /// How far an accessory moves in a frame.
    public func offset(for accessory: PetSettings.Accessory, frame: String) -> (Int, Int) {
        let anchor = anchors[accessory.rawValue] ?? "head"
        return anchorOffsets[anchor]?[frame] ?? (0, 0)
    }

    /// The frame with the accessory drawn on top, moved to follow Ember.
    /// The result is `headroom` rows taller than the art.
    public func composed(frame: String, accessory: PetSettings.Accessory) -> [String] {
        let w = Self.width, top = Self.headroom
        let base = frames[frame] ?? frames["idle"] ?? []
        var canvas = Array(repeating: Array(repeating: Character("."), count: w), count: top)
            + base.map { Array($0) }
        guard accessory != .none, let overlay = accessories[accessory.rawValue] else {
            return canvas.map { String($0) }
        }
        let (dx, dy) = offset(for: accessory, frame: frame)
        for (y, row) in overlay.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                let ty = y + top + dy, tx = x + dx
                if ty >= 0, ty < canvas.count, tx >= 0, tx < w { canvas[ty][tx] = ch }
            }
        }
        return canvas.map { String($0) }
    }
}

/// RGB colors for every letter used in the sprites.
public enum EmberColors {
    /// Body ramp A (darkest) to D (brightest), plus a glow, for each color choice.
    public static func ramp(_ palette: PetSettings.Palette) -> (a: UInt32, b: UInt32, c: UInt32, d: UInt32, glow: UInt32) {
        switch palette {
        case .ember:    return (0xB8321F, 0xE8532E, 0xFF9A3D, 0xFFD66B, 0xFF6A2A)
        case .ocean:    return (0x1F4FB8, 0x2E7FE8, 0x3DC2FF, 0xC2F2FF, 0x2A9DFF)
        case .forest:   return (0x1F7A42, 0x2EA85B, 0x7AD66B, 0xDDF7A8, 0x46C46A)
        case .rose:     return (0xB02A5A, 0xE0508A, 0xFF8FBA, 0xFFD6E6, 0xFF6FA8)
        case .mint:     return (0x1E8A7A, 0x36B8A0, 0x7FE3C8, 0xD8FFF2, 0x52D6B4)
        case .violet:   return (0x5A2DB0, 0x7A3FE0, 0xB173FF, 0xEAD2FF, 0x9B5BFF)
        case .sunset:   return (0xB0284A, 0xE8573A, 0xFFA040, 0xFFE07A, 0xFF7A45)
        case .gold:     return (0xA8700E, 0xD99A1C, 0xF5C93B, 0xFFF1B0, 0xFFC93C)
        case .frost:    return (0x5A7896, 0x8FB0CF, 0xC9E0F2, 0xFFFFFF, 0xA9D6FF)
        case .midnight: return (0x1C1F5A, 0x34388F, 0x6A62D6, 0xB9B4FF, 0x5B54E0)
        }
    }

    public static let fixed: [Character: UInt32] = [
        "O": 0x2A1A1F, "E": 0x1E1418, "W": 0xFFFFFF, "M": 0x5A1E1E, "K": 0xFF7A8A,
        "h": 0x3A5FB8, "g": 0x2A4590, "w": 0xF4F1EA, "y": 0xF2C230, "n": 0x2B2B33, "r": 0xC83A44,
        "t": 0x3FA08F, "l": 0x5BA84A, "b": 0x8A5A33, "p": 0xF7EFE6, "s": 0xFFF3B0,
    ]

    /// Color for a sprite letter, or nil for see-through.
    public static func color(for ch: Character, palette: PetSettings.Palette) -> UInt32? {
        let r = ramp(palette)
        switch ch {
        case ".": return nil
        case "A": return r.a
        case "B": return r.b
        case "C": return r.c
        case "D": return r.d
        default: return fixed[ch] ?? EmberSprites.cozy.colors[ch]
        }
    }
}

/// Picks which frame to show for a mood at a moment in time.
public enum EmberAnimator {
    /// Frames per second while animating. Low on purpose: pixel art reads well
    /// at a calm rate, and it keeps redraws (and battery use) small.
    public static let fps: Double = 8

    public static func frame(for mood: PetMood, at t: Double) -> String {
        let tick = Int((t * fps).rounded(.down))
        switch mood {
        case .sleeping: return "sleep"
        case .idle: return "idle"
        case .listening: return ["listen1", "listen2", "listen3", "listen2"][tick % 4]
        case .thinking: return (tick / 3) % 2 == 0 ? "think1" : "think2"
        case .happy: return (tick / 2) % 2 == 0 ? "happy1" : "happy2"
        }
    }

    /// Little particles around Ember for the chosen effect, as (x, y, size) in
    /// sprite pixels relative to the art's top-left corner. Pure, so it's testable.
    public static func particles(_ effect: PetSettings.Effect, at t: Double, count: Int = 5) -> [(x: Double, y: Double, size: Double)] {
        guard effect != .none else { return [] }
        var out: [(Double, Double, Double)] = []
        for i in 0..<count {
            let seed = Double(i) * 1.618
            let phase = (t * 0.25 + seed).truncatingRemainder(dividingBy: 1)
            switch effect {
            case .none:
                break
            case .sparkles:
                // Twinkle in place around the flame.
                let x = 2 + (seed * 37).truncatingRemainder(dividingBy: 20)
                let y = 6 + (seed * 53).truncatingRemainder(dividingBy: 18)
                out.append((x, y, phase < 0.5 ? 1 : 2))
            case .hearts:
                // Float up and drift.
                let x = 3 + (seed * 41).truncatingRemainder(dividingBy: 18) + sin(t * 2 + seed) * 1.5
                out.append((x, 26 - phase * 24, 3))
            case .snow:
                // Drift down.
                let x = (seed * 29).truncatingRemainder(dividingBy: 24) + sin(t + seed) * 1.2
                out.append((x, phase * 30, 1))
            case .fireflies:
                // Wander in slow loops.
                let x = 12 + cos(t * 0.7 + seed * 2) * 10
                let y = 16 + sin(t * 0.9 + seed * 3) * 9
                out.append((x, y, 1))
            }
        }
        return out
    }
}
