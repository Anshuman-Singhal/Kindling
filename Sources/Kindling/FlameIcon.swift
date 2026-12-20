import AppKit
import KindlingCore

/// Draws Ember, the pet flame, for the menu bar. A placeholder until the pet artwork step.
/// It is a template image, so macOS tints it for light and dark menu bars.
enum FlameIcon {
    static func image(for state: EmberState) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let w = rect.width, h = rect.height
            // Outer flame: a teardrop with a soft lean.
            let outer = NSBezierPath()
            outer.move(to: NSPoint(x: w * 0.50, y: h * 0.06))
            outer.curve(to: NSPoint(x: w * 0.84, y: h * 0.42),
                        controlPoint1: NSPoint(x: w * 0.74, y: h * 0.06),
                        controlPoint2: NSPoint(x: w * 0.86, y: h * 0.22))
            outer.curve(to: NSPoint(x: w * 0.56, y: h * 0.96),
                        controlPoint1: NSPoint(x: w * 0.82, y: h * 0.64),
                        controlPoint2: NSPoint(x: w * 0.60, y: h * 0.74))
            outer.curve(to: NSPoint(x: w * 0.16, y: h * 0.42),
                        controlPoint1: NSPoint(x: w * 0.44, y: h * 0.70),
                        controlPoint2: NSPoint(x: w * 0.14, y: h * 0.62))
            outer.curve(to: NSPoint(x: w * 0.50, y: h * 0.06),
                        controlPoint1: NSPoint(x: w * 0.18, y: h * 0.22),
                        controlPoint2: NSPoint(x: w * 0.30, y: h * 0.06))
            outer.close()
            NSColor.black.setFill()
            outer.fill()

            // Two little eyes, cut out of the flame. Closed (a line) when resting.
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let eyeY = h * 0.34
            for x in [w * 0.38, w * 0.62] {
                if state == .idle || state == .preparing {
                    let lid = NSBezierPath(rect: NSRect(x: x - 1.3, y: eyeY, width: 2.6, height: 0.9))
                    lid.fill()
                } else {
                    let eye = NSBezierPath(ovalIn: NSRect(x: x - 1.1, y: eyeY - 0.6, width: 2.2, height: 2.6))
                    eye.fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
