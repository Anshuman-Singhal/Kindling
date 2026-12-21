// Draws the background picture for Kindling's installer window.
// Usage: swift scripts/dmg-background.swift Design/AppIcon.png out.png
import AppKit

let args = CommandLine.arguments
let size = NSSize(width: 660, height: 420)
let scale: CGFloat = 2
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Warm paper background.
NSGradient(starting: NSColor(red: 1.0, green: 0.97, blue: 0.93, alpha: 1),
           ending: NSColor(red: 0.98, green: 0.92, blue: 0.86, alpha: 1))!.draw(in: NSRect(origin: .zero, size: size), angle: -90)

func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, y: CGFloat) {
    let style = NSMutableParagraphStyle(); style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                .foregroundColor: color, .paragraphStyle: style]
    (s as NSString).draw(in: NSRect(x: 0, y: y, width: 660, height: size * 1.5), withAttributes: attrs)
}
text("Drag Kindling into Applications", 20, .semibold, NSColor(red: 0.24, green: 0.13, blue: 0.16, alpha: 1), y: 340)

// Arrow from the app to the Applications folder (icons sit at y = 210 from the top).
let arrow = NSBezierPath()
let y: CGFloat = 420 - 210
arrow.move(to: NSPoint(x: 268, y: y)); arrow.line(to: NSPoint(x: 382, y: y))
arrow.move(to: NSPoint(x: 366, y: y + 12)); arrow.line(to: NSPoint(x: 384, y: y)); arrow.line(to: NSPoint(x: 366, y: y - 12))
arrow.lineWidth = 5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
NSColor(red: 0.91, green: 0.33, blue: 0.18, alpha: 1).setStroke()
arrow.stroke()

text("First time you open it: System Settings → Privacy & Security → Open Anyway", 11, .regular,
     NSColor(red: 0.45, green: 0.35, blue: 0.35, alpha: 1), y: 40)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("wrote \(args[2])")
