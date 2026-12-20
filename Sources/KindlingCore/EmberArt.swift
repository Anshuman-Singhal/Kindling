import Foundation

/// One look for Ember: animation frames, accessory overlays and trinkets,
/// all as pixel grids. '.' is see-through; letters pick a color (see EmberColors).
public struct EmberSpriteSet: Sendable {
    public let frames: [String: [String]]
    public let accessories: [String: [String]]
    public let trinkets: [String: [String]]

    public static let width = 24
    public static let height = 28
    public static let trinketSize = 10
    public static let requiredFrames = ["idle", "blink", "listen1", "listen2", "listen3",
                                        "think1", "think2", "happy1", "happy2", "sleep"]

    public static func of(_ style: PetSettings.Style) -> EmberSpriteSet {
        switch style {
        case .cozy: return EmberSprites.cozy
        case .sleek: return EmberSprites.sleek
        case .wisp: return EmberSprites.wisp
        }
    }

    /// The frame with the accessory drawn on top.
    public func composed(frame: String, accessory: PetSettings.Accessory) -> [String] {
        let base = frames[frame] ?? frames["idle"] ?? []
        guard accessory != .none, let overlay = accessories[accessory.rawValue] else { return base }
        return zip(base, overlay).map { b, o in
            String(zip(b, o).map { bc, oc in oc == "." ? bc : oc })
        }
    }
}

/// RGB colors for every letter used in the sprites.
public enum EmberColors {
    /// Body ramp A (darkest) to D (brightest), plus a glow, for each palette.
    public static func ramp(_ palette: PetSettings.Palette) -> (a: UInt32, b: UInt32, c: UInt32, d: UInt32, glow: UInt32) {
        switch palette {
        case .ember:  return (0xB8321F, 0xE8532E, 0xFF9A3D, 0xFFD66B, 0xFF6A2A)
        case .ocean:  return (0x1F4FB8, 0x2E7FE8, 0x3DC2FF, 0xC2F2FF, 0x2A9DFF)
        case .forest: return (0x1F7A42, 0x2EA85B, 0x7AD66B, 0xDDF7A8, 0x46C46A)
        case .violet: return (0x5A2DB0, 0x7A3FE0, 0xB173FF, 0xEAD2FF, 0x9B5BFF)
        case .gold:   return (0xA8700E, 0xD99A1C, 0xF5C93B, 0xFFF1B0, 0xFFC93C)
        case .frost:  return (0x5A7896, 0x8FB0CF, 0xC9E0F2, 0xFFFFFF, 0xA9D6FF)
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
        default: return fixed[ch]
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
}
