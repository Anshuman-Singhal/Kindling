import AppKit

// `Kindling --cleanup-check ["your own text"]` runs Thorough cleanup on known
// samples (or your text) with Apple's model, prints the result and quits.
if CommandLine.arguments.contains("--cleanup-check") {
    Task {
        await CleanupCheck.run(CommandLine.arguments)
        exit(0)
    }
    dispatchMain()
}

// Ember runs only in the menu bar: no Dock icon, no main window.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
