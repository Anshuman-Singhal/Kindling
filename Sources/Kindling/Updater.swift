import AppKit
import CryptoKit
import KindlingCore

/// Keeps Kindling up to date from its GitHub releases, with no reinstalling.
///
/// Once a day it asks GitHub for the latest release. If it's newer, the menu
/// shows "Update to …". Installing downloads Kindling.zip, checks it against the
/// release's published checksum and that it really is Kindling, swaps it in place
/// of this copy, and restarts. Nothing is sent to GitHub but the request itself.
@MainActor
final class Updater {
    enum Status: Equatable {
        case idle, checking, upToDate, available(String), installing, failed(String)
    }

    private(set) var status: Status = .idle { didSet { onChange?() } }
    private(set) var latest: ReleaseInfo?
    var onChange: (() -> Void)?
    private var timer: Timer?

    var autoInstall: Bool {
        get { UserDefaults.standard.bool(forKey: "autoInstallUpdates") }
        set { UserDefaults.standard.set(newValue, forKey: "autoInstallUpdates") }
    }

    /// Checks soon after launch, then once a day.
    func start(canInstallNow: @escaping () -> Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            self?.check(quietly: true, canInstallNow: canInstallNow)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check(quietly: true, canInstallNow: canInstallNow) }
        }
        timer?.tolerance = 3600
    }

    func check(quietly: Bool, canInstallNow: @escaping () -> Bool = { false }) {
        guard status != .checking, status != .installing else { return }
        status = .checking
        Task {
            do {
                var request = URLRequest(url: ReleaseInfo.latestAPI)
                request.setValue("Kindling/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: request)
                guard let info = ReleaseInfo.parse(data) else { status = quietly ? .idle : .failed("Couldn't read the latest release"); return }
                if info.isNewer(than: AppInfo.version) {
                    latest = info
                    status = .available(info.version.description)
                    if autoInstall && canInstallNow() { install() }
                } else {
                    status = quietly ? .idle : .upToDate
                }
            } catch {
                status = quietly ? .idle : .failed("Couldn't reach GitHub")
            }
        }
    }

    func install() {
        guard let info = latest, status != .installing else { return }
        status = .installing
        Task {
            do {
                try await Self.download(info)
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }

    private static func download(_ info: ReleaseInfo) async throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("kindling-update-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)

        // 1. Download the zip and its checksum.
        let (zipTemp, _) = try await URLSession.shared.download(from: info.zipURL)
        let zip = work.appendingPathComponent("Kindling.zip")
        try fm.moveItem(at: zipTemp, to: zip)
        let (sumData, _) = try await URLSession.shared.data(from: info.checksumURL)
        guard let expected = ReleaseInfo.expectedChecksum(from: String(decoding: sumData, as: UTF8.self)) else {
            throw fail("The release has no valid checksum")
        }

        // 2. Check the download matches the published checksum.
        let actual = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        guard actual == expected else { throw fail("The download didn't match its checksum") }

        // 3. Unpack and make sure it's a valid, signed Kindling.
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, work.appendingPathComponent("new").path])
        let newApp = work.appendingPathComponent("new/Kindling.app")
        guard let bundle = Bundle(url: newApp), bundle.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw fail("The download isn't Kindling")
        }
        try run("/usr/bin/codesign", ["--verify", "--deep", newApp.path])

        // 4. Swap it in and restart.
        let current = Bundle.main.bundleURL
        let old = work.appendingPathComponent("old-Kindling.app")
        try fm.moveItem(at: current, to: old)
        do {
            try run("/usr/bin/ditto", [newApp.path, current.path])
        } catch {
            try? fm.moveItem(at: old, to: current) // put the old copy back
            throw error
        }
        UserDefaults.standard.set(true, forKey: "justUpdated")
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", current.path]
        try relaunch.run()
        await MainActor.run { NSApp.terminate(nil) }
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw fail("\(URL(fileURLWithPath: tool).lastPathComponent) failed") }
    }

    private static func fail(_ message: String) -> NSError {
        NSError(domain: "Kindling.Update", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
