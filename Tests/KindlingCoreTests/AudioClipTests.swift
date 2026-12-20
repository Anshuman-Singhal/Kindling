import XCTest
@testable import KindlingCore

final class AudioClipTests: XCTestCase {
    func testAppendsAndMeasuresDuration() {
        var clip = AudioClip()
        clip.append([Float](repeating: 0, count: 8_000))
        clip.append([Float](repeating: 0, count: 8_000))
        XCTAssertEqual(clip.duration, 1.0, accuracy: 0.0001)
        XCTAssertFalse(clip.isTooShort)
    }

    func testStopsAtTheCap() {
        var clip = AudioClip(maxSamples: 10)
        clip.append([Float](repeating: 0.1, count: 7))
        clip.append([Float](repeating: 0.1, count: 7))
        XCTAssertEqual(clip.samples.count, 10)
        XCTAssertTrue(clip.isFull)
        clip.append([0.1])
        XCTAssertEqual(clip.samples.count, 10)
    }

    func testStrayTapIsTooShort() {
        var clip = AudioClip()
        clip.append([Float](repeating: 0, count: 1_600)) // 0.1 s
        XCTAssertTrue(clip.isTooShort)
    }

    func testSilenceIsLevelZeroAndLoudIsNearOne() {
        XCTAssertEqual(AudioLevel.level(of: [Float](repeating: 0, count: 100)), 0)
        XCTAssertEqual(AudioLevel.level(of: []), 0)
        XCTAssertGreaterThan(AudioLevel.level(of: [Float](repeating: 0.9, count: 100)), 0.95)
    }

    func testLouderIsHigher() {
        let quiet = AudioLevel.level(of: [Float](repeating: 0.01, count: 100))
        let loud = AudioLevel.level(of: [Float](repeating: 0.3, count: 100))
        XCTAssertLessThan(quiet, loud)
    }
}
