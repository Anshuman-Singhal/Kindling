import SwiftUI
import KindlingCore

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Ember, drawn from its pixel sprites. It only animates in active moods,
/// at 8 frames a second; otherwise it's a still picture and costs nothing.
struct EmberView: View {
    @ObservedObject var model: PetModel
    var size: CGFloat
    var moodOverride: PetMood?
    var settingsOverride: PetSettings?

    var body: some View {
        let mood = moodOverride ?? model.mood
        let settings = settingsOverride ?? model.settings
        TimelineView(.animation(minimumInterval: 1 / EmberAnimator.fps, paused: !mood.animates)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { g, canvas in
                EmberPixels.draw(in: &g, canvas: canvas, frame: EmberAnimator.frame(for: mood, at: t),
                                 mood: mood, level: CGFloat(model.level), growth: model.growthLevel, settings: settings, t: t)
            }
        }
        .frame(width: size * 1.35, height: size * 1.15)
    }
}

/// Draws a sprite frame pixel by pixel.
enum EmberPixels {
    static func draw(in g: inout GraphicsContext, canvas: CGSize, frame: String, mood: PetMood,
                     level: CGFloat, growth: Int, settings: PetSettings, t: Double = 0) {
        let set = EmberSprites.cozy
        let grid = set.composed(frame: frame, accessory: settings.accessory)
        let rows = CGFloat(grid.count), cols = CGFloat(EmberSpriteSet.width)
        let px = floor(min(canvas.height / (rows + 2), canvas.width / (cols + 12)) * 2) / 2
        let spriteW = cols * px
        let origin = CGPoint(x: (canvas.width - spriteW) / 2 - px * 3, y: canvas.height - rows * px - px)

        // Soft glow behind Ember; brighter as it grows and when you speak up.
        let ramp = EmberColors.ramp(settings.palette)
        var glowOpacity = 0.18 + 0.04 * Double(growth)
        if mood == .listening { glowOpacity += Double(level) * 0.35 }
        if mood == .sleeping { glowOpacity = 0.08 }
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: px * 4))
            layer.opacity = min(0.75, glowOpacity)
            let top = origin.y + CGFloat(EmberSpriteSet.headroom) * px
            let r = CGRect(x: origin.x + px * 5, y: top + px * 10, width: spriteW - px * 10, height: CGFloat(EmberSpriteSet.height) * px - px * 10)
            layer.fill(Path(ellipseIn: r), with: .color(Color(hex: ramp.glow)))
        }

        fill(grid, in: &g, origin: origin, px: px, palette: settings.palette)
        drawEffect(settings.effect, in: &g, origin: CGPoint(x: origin.x, y: origin.y + CGFloat(EmberSpriteSet.headroom) * px),
                   px: px, t: t, still: !mood.animates)

        if settings.trinket != .none, let trinket = set.trinkets[settings.trinket.rawValue] {
            let t0 = CGPoint(x: origin.x + spriteW + px, y: canvas.height - px * 11)
            fill(trinket, in: &g, origin: t0, px: px, palette: settings.palette)
        }
    }

    /// Pixel particles for the chosen effect. While Ember is still, a single
    /// frozen moment is drawn, so effects cost nothing when nothing's happening.
    static func drawEffect(_ effect: PetSettings.Effect, in g: inout GraphicsContext, origin: CGPoint,
                           px: CGFloat, t: Double, still: Bool) {
        guard effect != .none else { return }
        let color: Color
        switch effect {
        case .sparkles: color = Color(hex: 0xFFF3B0)
        case .hearts: color = Color(hex: 0xF28AB2)
        case .snow: color = Color(hex: 0xF4F8FF)
        case .fireflies: color = Color(hex: 0xD8F27A)
        case .none: return
        }
        for p in EmberAnimator.particles(effect, at: still ? 1.3 : t) {
            let x = origin.x + CGFloat(p.x) * px, y = origin.y + CGFloat(p.y) * px
            var path = Path()
            switch effect {
            case .hearts:
                // A tiny 3x3 pixel heart.
                for (dx, dy) in [(0, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2)] {
                    path.addRect(CGRect(x: x + CGFloat(dx) * px * 0.7, y: y + CGFloat(dy) * px * 0.7, width: px * 0.7, height: px * 0.7))
                }
            case .sparkles where p.size > 1:
                // A small plus-shaped twinkle.
                path.addRect(CGRect(x: x, y: y - px, width: px, height: px * 3))
                path.addRect(CGRect(x: x - px, y: y, width: px * 3, height: px))
            default:
                path.addRect(CGRect(x: x, y: y, width: px, height: px))
            }
            if effect == .fireflies {
                g.drawLayer { layer in
                    layer.addFilter(.blur(radius: px))
                    layer.fill(Path(ellipseIn: CGRect(x: x - px, y: y - px, width: px * 3, height: px * 3)), with: .color(color.opacity(0.6)))
                }
            }
            g.fill(path, with: .color(color.opacity(effect == .snow ? 0.9 : 1)))
        }
    }

    /// Fills each run of same-colored pixels in a row as one rectangle.
    static func fill(_ grid: [String], in g: inout GraphicsContext, origin: CGPoint, px: CGFloat, palette: PetSettings.Palette) {
        var paths: [UInt32: Path] = [:]
        for (y, row) in grid.enumerated() {
            let chars = Array(row)
            var x = 0
            while x < chars.count {
                let ch = chars[x]
                var end = x + 1
                while end < chars.count && chars[end] == ch { end += 1 }
                if let rgb = EmberColors.color(for: ch, palette: palette) {
                    let rect = CGRect(x: origin.x + CGFloat(x) * px, y: origin.y + CGFloat(y) * px,
                                      width: CGFloat(end - x) * px, height: px)
                    paths[rgb, default: Path()].addRect(rect)
                }
                x = end
            }
        }
        for (rgb, path) in paths { g.fill(path, with: .color(Color(hex: rgb))) }
    }
}
