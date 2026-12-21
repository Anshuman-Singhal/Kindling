import AppKit
import CryptoKit
import KindlingCore

/// Keeps Kindling up to date from its GitHub releases, with no reinstalling.
///
/// Once a day it asks GitHub for the latest release. If it's newer, the menu
/// offers it. Installing downloads Kindling.zip (showing progress), checks it
/// against the release's published checksum and that it really is Kindling,
/// swaps it in place of this copy, and restarts. Only the app itself is
/// replaced: your words, settings, history and stats live outside it and stay.
@MainActor
final class Updater: ObservableObject {
    enum Phase: Equatable {
        case idle, checking, upToDate, available(String)
        case downloading(Double), verifying, installing, restarting
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .checking, .downloading, .verifying, .installing, .restarting: return true
            default: return false
            }
        }
    }

    @Published private(set) var phase: Phase = .idle { didSet { onChange?() } }
    @Published private(set) var received: Int64 = 0
    @Published private(set) var total: Int64 = 0
    private(set) var latest: ReleaseInfo?
    var onChange: (() -> Void)?
    private var timer: Timer?

    var autoInstall: Bool {
        get { UserDefaults.standard.bool(forKey: "autoInstallUpdates") }
        set { UserDefaults.standard.set(newValue, forKey: "autoInstallUpdates"); objectWillChange.send() }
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
        guard !phase.isBusy else { return }
        phase = .checking
        Task {
            do {
                var request = URLRequest(url: ReleaseInfo.latestAPI, timeoutInterval: 20)
                request.setValue("Kindling/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: request)
                guard let info = ReleaseInfo.parse(data) else {
                    phase = quietly ? .idle : .failed("Couldn't read the latest release")
                    return
                }
                if info.isNewer(than: AppInfo.version) {
                    latest = info
                    phase = .available(info.version.description)
                    if autoInstall && canInstallNow() { install() }
                } else {
                    phase = quietly ? .idle : .upToDate
                }
            } catch {
                phase = quietly ? .idle : .failed("Couldn't reach GitHub")
            }
        }
    }

    func install() {
        guard let info = latest, !phase.isBusy else { return }
        phase = .downloading(0)
        received = 0
        total = 0
        Task {
            do {
                let work = FileManager.default.temporaryDirectory
                    .appendingPathComponent("kindling-update-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

                // 1. Download, with progress.
                let zip = work.appendingPathComponent("Kindling.zip")
                let downloader = Downloader(destination: zip) { [weak self] got, size in
                    Task { @MainActor in self?.downloaded(got, of: size) }
                }
                try await downloader.fetch(info.zipURL)
                var sumRequest = URLRequest(url: info.checksumURL, timeoutInterval: 30)
                sumRequest.setValue("Kindling/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
                let (sumData, _) = try await URLSession.shared.data(for: sumRequest)
                guard let expected = ReleaseInfo.expectedChecksum(from: String(decoding: sumData, as: UTF8.self)) else {
                    throw Self.fail("The release has no valid checksum")
                }

                // 2. Check it, off the main thread so the menu stays smooth.
                phase = .verifying
                let newApp = try await Task.detached { try Self.verifyAndUnpack(zip: zip, expected: expected, work: work) }.value

                // 3. Swap it in.
                phase = .installing
                let current = Bundle.main.bundleURL
                try await Task.detached { try Self.swap(in: newApp, for: current, work: work) }.value

                // 4. Restart into the new version.
                phase = .restarting
                UserDefaults.standard.set(true, forKey: "justUpdated")
                UserDefaults.standard.set(AppInfo.version, forKey: "updatedFrom")
                try? await Task.sleep(nanoseconds: 700_000_000)
                let relaunch = Process()
                relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
                relaunch.arguments = ["-c", "sleep 0.5; /usr/bin/open \"$0\"", current.path]
                try relaunch.run()
                NSApp.terminate(nil)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func downloaded(_ got: Int64, of size: Int64) {
        guard case .downloading = phase else { return }
        received = got
        total = size
        phase = .downloading(size > 0 ? min(1, Double(got) / Double(size)) : 0)
    }

    nonisolated private static func verifyAndUnpack(zip: URL, expected: String, work: URL) throws -> URL {
        let actual = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        guard actual == expected else { throw fail("The download didn't match its checksum") }
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, work.appendingPathComponent("new").path])
        let newApp = work.appendingPathComponent("new/Kindling.app")
        guard let bundle = Bundle(url: newApp), bundle.bundleIdentifier == "app.kindling.dictation" else {
            throw fail("The download isn't Kindling")
        }
        // If this copy is signed with the Kindling certificate, the update must be
        // too. That stops a tampered release, not just a damaged download.
        let pinned = "identifier \"app.kindling.dictation\" and certificate leaf = H\"\(kindlingCertificate)\""
        let thisCopyIsPinned = (try? run("/usr/bin/codesign", ["--verify", "-R=\(pinned)", Bundle.main.bundleURL.path])) != nil
        let requirement = thisCopyIsPinned ? pinned : "identifier \"app.kindling.dictation\""
        try run("/usr/bin/codesign", ["--verify", "--deep", "-R=\(requirement)", newApp.path])
        return newApp
    }

    nonisolated private static func swap(in newApp: URL, for current: URL, work: URL) throws {
        let fm = FileManager.default
        let old = work.appendingPathComponent("old-Kindling.app")
        try fm.moveItem(at: current, to: old)
        do {
            try run("/usr/bin/ditto", [newApp.path, current.path])
        } catch {
            try? fm.moveItem(at: old, to: current) // put the old copy back
            throw error
        }
        // Tell Launch Services and Spotlight about the new copy, so Cmd-Space finds it.
        try? run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-f", current.path])
        try? run("/usr/bin/mdimport", [current.path])
    }

    nonisolated private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw fail("\(URL(fileURLWithPath: tool).lastPathComponent) failed") }
    }

    nonisolated private static func fail(_ message: String) -> NSError {
        NSError(domain: "Kindling.Update", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}

/// SHA-1 of the Kindling Code Signing certificate that releases are signed with.
let kindlingCertificate = "DB9EB12808FE8B31CE222D612F46FF77B90A4C3A"

/// Downloads one file and reports progress as it goes.
private final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let progress: @Sendable (Int64, Int64) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private let lock = NSLock()
    private var lastReported: Int64 = 0

    init(destination: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.destination = destination
        self.progress = progress
    }

    func fetch(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            lock.withLock { continuation = c }
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 600
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            var request = URLRequest(url: url)
            request.setValue("Kindling/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
            session.downloadTask(with: request).resume()
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        let c: CheckedContinuation<Void, Error>? = lock.withLock {
            let c = continuation
            continuation = nil
            return c
        }
        c?.resume(with: result)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        // Report about every 1%, not every packet.
        let step = max(totalBytesExpectedToWrite / 100, 64 * 1024)
        if totalBytesWritten - lastReported >= step || totalBytesWritten == totalBytesExpectedToWrite {
            lastReported = totalBytesWritten
            progress(totalBytesWritten, totalBytesExpectedToWrite)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            finish(.failure(NSError(domain: "Kindling.Update", code: http.statusCode,
                                    userInfo: [NSLocalizedDescriptionKey: "GitHub answered \(http.statusCode)"])))
            return
        }
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(()))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
        session.finishTasksAndInvalidate()
    }
}
