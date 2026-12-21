import AppKit
import KindlingCore

/// Notices when the app in front goes full screen (a movie, a game, slides),
/// so Ember can step aside. It only looks when you switch apps or Spaces,
/// so it costs nothing while nothing changes.
@MainActor
final class FullScreenWatcher {
    private(set) var isFullScreen = false
    var onChange: (() -> Void)?
    private var observers: [NSObjectProtocol] = []

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Full screen animates in; look once it has settled.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.recheck() }
            })
        }
        recheck()
    }

    func recheck() {
        let now = Self.frontAppIsFullScreen()
        guard now != isFullScreen else { return }
        isFullScreen = now
        onChange?()
    }

    private static func frontAppIsFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier,
              let screen = NSScreen.main,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let windows: [FullScreen.Window] = info.compactMap { w in
            guard let pid = w[kCGWindowOwnerPID as String] as? Int32,
                  let layer = w[kCGWindowLayer as String] as? Int,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict) else { return nil }
            return FullScreen.Window(ownerPID: pid, layer: layer, bounds: bounds)
        }
        return FullScreen.isFullScreen(windows: windows, frontPID: front.processIdentifier, screen: screen.frame.size)
    }
}
