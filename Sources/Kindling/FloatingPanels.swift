import AppKit
import SwiftUI
import KindlingCore

/// A see-through window that floats above other apps on every Space,
/// without taking focus from what you're typing in.
final class FloatingPanel: NSPanel {
    init(size: NSSize, clickThrough: Bool) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = clickThrough
        isMovableByWindowBackground = !clickThrough
        hidesOnDeactivate = false
        alphaValue = 0
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Fades a panel in with a small rise, or out with a small dip.
@MainActor
enum PanelMotion {
    static func show(_ panel: NSPanel, rise: CGFloat = 10) {
        guard panel.alphaValue < 1 || !panel.isVisible else { return }
        let target = panel.frame
        if !panel.isVisible {
            panel.setFrame(target.offsetBy(dx: 0, dy: -rise), display: false)
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(target, display: true)
        }
    }

    static func hide(_ panel: NSPanel, dip: CGFloat = 8) {
        guard panel.isVisible else { return }
        let start = panel.frame
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(start.offsetBy(dx: 0, dy: -dip), display: true)
        }, completionHandler: {
            MainActor.assumeIsolated {
                if panel.alphaValue == 0 {
                    panel.orderOut(nil)
                    panel.setFrame(start, display: false)
                }
            }
        })
    }
}

/// The floating Ember you can drag anywhere. Right-click for snooze and the room.
@MainActor
final class PetPanelController: NSObject, NSWindowDelegate {
    let panel: FloatingPanel
    private let model: PetModel

    init(model: PetModel) {
        self.model = model
        let size = PetPanelController.panelSize(for: model.settings.size)
        panel = FloatingPanel(size: size, clickThrough: false)
        super.init()
        panel.delegate = self
        let view = NSHostingView(rootView: PetPanelView(model: model))
        view.frame = NSRect(origin: .zero, size: size)
        panel.contentView = view
        placeAtSavedSpot()
    }

    static func panelSize(for size: PetSettings.Size) -> NSSize {
        let s = CGFloat(size.points)
        return NSSize(width: s * 1.35, height: s * 1.15)
    }

    func resize() {
        let size = Self.panelSize(for: model.settings.size)
        var f = panel.frame
        f.size = size
        panel.setFrame(f, display: true)
    }

    func placeAtSavedSpot() {
        if let x = model.settings.positionX, let y = model.settings.positionY,
           NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -20, dy: -20).contains(NSPoint(x: x + 10, y: y + 10)) }) {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let screen = NSScreen.main?.visibleFrame {
            // Default: just above the listening bar, a little to the right of center.
            panel.setFrameOrigin(NSPoint(x: screen.midX + 50, y: screen.minY + 14))
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard panel.alphaValue > 0.9 else { return } // ignore our own slide in/out
        model.settings.positionX = panel.frame.origin.x
        model.settings.positionY = panel.frame.origin.y
    }

    func show() { PanelMotion.show(panel) }
    func hide() { PanelMotion.hide(panel) }
}

struct PetPanelView: View {
    @ObservedObject var model: PetModel

    var body: some View {
        EmberView(model: model, size: CGFloat(model.settings.size.points))
            .contentShape(Rectangle())
            .help("Drag Ember anywhere. Right-click for more.")
            .contextMenu {
                Button("Snooze for 1 Hour") { model.snooze(hours: 1) }
                Button("Snooze Until Tomorrow") { model.snoozeUntilTomorrow() }
                Divider()
                Button("Open Ember's Room…") { model.openRoom() }
                Button("Hide Ember (keep the menu bar flame)") { model.settings.presence = .never }
            }
    }
}

/// The small bar at the bottom center of the screen while you dictate. Clicks pass through it.
@MainActor
final class BarPanelController {
    let panel: FloatingPanel

    init(model: PetModel) {
        // Wide enough for the live text above the bar; the empty part is
        // transparent and lets clicks through.
        let size = NSSize(width: ListeningBar.panelSize.width, height: ListeningBar.panelSize.height)
        panel = FloatingPanel(size: size, clickThrough: true)
        let view = NSHostingView(rootView: ListeningBar(model: model))
        view.frame = NSRect(origin: .zero, size: size)
        panel.contentView = view
    }

    func show() {
        if let screen = NSScreen.main?.visibleFrame, !panel.isVisible {
            panel.setFrameOrigin(NSPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + 12))
        }
        PanelMotion.show(panel, rise: 6)
    }

    func hide() { PanelMotion.hide(panel, dip: 6) }
}
