import XCTest
@testable import KindlingCore

final class UpdatesTests: XCTestCase {
    func testVersionsCompare() {
        XCTAssertLessThan(AppVersion("1.0.1")!, AppVersion("1.1")!)
        XCTAssertLessThan(AppVersion("v1.9.9")!, AppVersion("2.0.0")!)
        XCTAssertEqual(AppVersion("1.1"), AppVersion("1.1.0"))
        XCTAssertLessThan(AppVersion("1.0.9")!, AppVersion("1.0.10")!)
        XCTAssertNil(AppVersion("one"))
        XCTAssertNil(AppVersion("1.-2"))
    }

    private func release(tag: String = "v1.1.0", host: String = "https://github.com/Anshuman-Singhal/Kindling/releases/download/v1.1.0/",
                         draft: Bool = false, withChecksum: Bool = true) -> Data {
        var assets = [#"{"name":"Kindling.zip","browser_download_url":"\#(host)Kindling.zip"}"#,
                      #"{"name":"Kindling.dmg","browser_download_url":"\#(host)Kindling.dmg"}"#]
        if withChecksum { assets.append(#"{"name":"Kindling.zip.sha256","browser_download_url":"\#(host)Kindling.zip.sha256"}"#) }
        return Data(#"{"tag_name":"\#(tag)","draft":\#(draft),"prerelease":false,"assets":[\#(assets.joined(separator: ","))]}"#.utf8)
    }

    func testReadsALatestRelease() {
        let info = ReleaseInfo.parse(release())
        XCTAssertEqual(info?.version, AppVersion("1.1.0"))
        XCTAssertEqual(info?.zipURL.lastPathComponent, "Kindling.zip")
        XCTAssertTrue(info!.isNewer(than: "1.0.1"))
        XCTAssertFalse(info!.isNewer(than: "1.1.0"))
        XCTAssertFalse(info!.isNewer(than: "2.0"))
    }

    func testRefusesDownloadsFromElsewhere() {
        XCTAssertNil(ReleaseInfo.parse(release(host: "https://evil.example.com/Kindling/releases/download/v1.1.0/")))
        XCTAssertNil(ReleaseInfo.parse(release(host: "https://github.com/someone-else/kindling/releases/download/v1.1.0/")))
        XCTAssertNil(ReleaseInfo.parse(release(host: "https://github.com/Anshuman-Singhal/kindling/releases/download/../../x/")))
    }

    func testRefusesDraftsAndReleasesWithoutAChecksum() {
        XCTAssertNil(ReleaseInfo.parse(release(draft: true)))
        XCTAssertNil(ReleaseInfo.parse(release(withChecksum: false)))
        XCTAssertNil(ReleaseInfo.parse(Data("not json".utf8)))
    }

    func testReadsChecksumFiles() {
        let hex = String(repeating: "ab", count: 32)
        XCTAssertEqual(ReleaseInfo.expectedChecksum(from: "\(hex)  Kindling.zip\n"), hex)
        XCTAssertEqual(ReleaseInfo.expectedChecksum(from: hex.uppercased()), hex)
        XCTAssertNil(ReleaseInfo.expectedChecksum(from: "nope"))
    }
}
