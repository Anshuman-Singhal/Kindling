import CoreGraphics
import Foundation

/// Decides whether the app in front is full screen, from the list of windows
/// on screen (what macOS's window list reports: owner, layer and bounds).
public enum FullScreen {
    public struct Window: Equatable, Sendable {
        public let ownerPID: Int32
        public let layer: Int
        public let bounds: CGRect
        public init(ownerPID: Int32, layer: Int, bounds: CGRect) {
            self.ownerPID = ownerPID; self.layer = layer; self.bounds = bounds
        }
    }

    /// True when the front app has a normal window that covers the whole screen,
    /// menu bar included. A merely maximized window leaves the menu bar showing,
    /// so it doesn't count.
    /// `topInset` is the notch area on MacBooks with one: full-screen apps
    /// stop below it, so the window is that much shorter than the screen.
    public static func isFullScreen(windows: [Window], frontPID: Int32, screen: CGSize, topInset: CGFloat = 0) -> Bool {
        windows.contains { w in
            w.ownerPID == frontPID && w.layer == 0
                && w.bounds.width >= screen.width - 1 && w.bounds.height >= screen.height - topInset - 1
        }
    }
}
