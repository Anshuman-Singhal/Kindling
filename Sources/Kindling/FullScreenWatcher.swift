import AppKit
import ApplicationServices
import KindlingCore

/// Notices when the app in front is full screen (a movie, a game, slides, a
/// full-screen browser), so Ember can step aside. It asks the app's own window
/// whether it's full screen, and checks the window's size as a backup. It looks
/// when you switch apps or Spaces (a few times, since going full screen animates),
/// whenever Ember is about to appear, and every few seconds only while Ember is
/// on screen. Otherwise it does nothing.
@MainActor
final class FullScreenWatcher {
    private(set) var isFullScreen = false
    var onChange: (() -> Void)?
    /// Set while Ember is on screen, so a full-screen switch is caught even
    /// without an app or Space change.
    var watchWhileVisible = false { didSet { updateTimer() } }
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                for delay in [0.3, 1.0, 2.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self?.recheck() }
                }
            })
        }
        recheck()
    }

    /// Looks again. With `quietly`, updates the answer without calling onChange
    /// (for when the caller is about to decide anyway).
    func recheck(quietly: Bool = false) {
        let now = Self.frontAppIsFullScreen()
        guard now != isFullScreen else { return }
        isFullScreen = now
        if !quietly { onChange?() }
    }

    private func updateTimer() {
        if watchWhileVisible, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.recheck() }
            }
            timer?.tolerance = 1
        } else if !watchWhileVisible {
            timer?.invalidate()
            timer = nil
        }
    }

    private static func frontAppIsFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier else { return false }
        if askWindow(of: front.processIdentifier) { return true }
        return windowCoversScreen(front.processIdentifier)
    }

    /// The window's own answer (needs the Accessibility access Kindling already has).
    private static func askWindow(of pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, "AXFullScreen" as CFString, &value) == .success else { return false }
        return (value as? Bool) == true
    }

    /// Backup: a normal window as big as the whole screen, menu bar included.
    private static func windowCoversScreen(_ pid: pid_t) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let windows: [FullScreen.Window] = info.compactMap { w in
            guard let owner = w[kCGWindowOwnerPID as String] as? Int32,
                  let layer = w[kCGWindowLayer as String] as? Int,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict) else { return nil }
            return FullScreen.Window(ownerPID: owner, layer: layer, bounds: bounds)
        }
        return NSScreen.screens.contains { screen in
            FullScreen.isFullScreen(windows: windows, frontPID: pid, screen: screen.frame.size,
                                    topInset: screen.safeAreaInsets.top)
        }
    }
}
