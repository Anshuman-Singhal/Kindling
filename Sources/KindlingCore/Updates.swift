import Foundation

/// A version like 1.2.3, comparable. Accepts a leading "v".
public struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let parts: [Int]

    public init?(_ text: String) {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let pieces = t.split(separator: ".")
        guard !pieces.isEmpty, pieces.count <= 4 else { return nil }
        var nums: [Int] = []
        for p in pieces {
            guard let n = Int(p), n >= 0 else { return nil }
            nums.append(n)
        }
        parts = nums
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// What Kindling needs from a GitHub release to update itself.
public struct ReleaseInfo: Equatable, Sendable {
    public let version: AppVersion
    public let zipURL: URL
    public let checksumURL: URL

    /// Releases must come from this repository's own download area.
    public static let allowedPrefix = "https://github.com/anshuman-singhal/kindling/releases/download/"
    public static let latestAPI = URL(string: "https://api.github.com/repos/Anshuman-Singhal/kindling/releases/latest")!

    /// Reads GitHub's "latest release" answer. Returns nil if anything is missing
    /// or points somewhere other than this repository's releases.
    public static func parse(_ data: Data) -> ReleaseInfo? {
        struct Asset: Decodable { let name: String; let browser_download_url: String }
        struct Release: Decodable { let tag_name: String; let draft: Bool?; let prerelease: Bool?; let assets: [Asset] }
        guard let r = try? JSONDecoder().decode(Release.self, from: data),
              r.draft != true, r.prerelease != true,
              let version = AppVersion(r.tag_name) else { return nil }
        func url(_ name: String) -> URL? {
            guard let a = r.assets.first(where: { $0.name == name }),
                  a.browser_download_url.lowercased().hasPrefix(allowedPrefix),
                  !a.browser_download_url.contains("..") else { return nil }
            return URL(string: a.browser_download_url)
        }
        guard let zip = url("Kindling.zip"), let sum = url("Kindling.zip.sha256") else { return nil }
        return ReleaseInfo(version: version, zipURL: zip, checksumURL: sum)
    }

    /// Offer an update only when the release is newer than what's running.
    public func isNewer(than current: String) -> Bool {
        guard let mine = AppVersion(current) else { return false }
        return mine < version
    }

    /// The checksum file holds "<64 hex characters>  Kindling.zip" (or just the hex).
    public static func expectedChecksum(from text: String) -> String? {
        let hex = text.split(whereSeparator: { $0.isWhitespace }).first.map(String.init)?.lowercased() ?? ""
        return hex.count == 64 && hex.allSatisfy({ $0.isHexDigit }) ? hex : nil
    }
}
