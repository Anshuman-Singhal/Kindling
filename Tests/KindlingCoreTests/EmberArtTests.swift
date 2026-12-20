import XCTest
@testable import KindlingCore

final class EmberArtTests: XCTestCase {
    func testEverySpriteIsTheRightSizeAndUsesKnownColors() {
        for style in PetSettings.Style.allCases {
            let set = EmberSpriteSet.of(style)
            for (name, grid) in set.frames.merging(set.accessories, uniquingKeysWith: { a, _ in a }) {
                XCTAssertEqual(grid.count, EmberSpriteSet.height, "\(style) \(name) rows")
                for row in grid {
                    XCTAssertEqual(row.count, EmberSpriteSet.width, "\(style) \(name) width")
                    for ch in row where ch != "." {
                        XCTAssertNotNil(EmberColors.color(for: ch, palette: .ember), "\(style) \(name) unknown \(ch)")
                    }
                }
            }
            for (name, grid) in set.trinkets {
                XCTAssertEqual(grid.count, EmberSpriteSet.trinketSize, "\(style) \(name)")
                XCTAssertTrue(grid.allSatisfy { $0.count == EmberSpriteSet.trinketSize }, "\(style) \(name)")
            }
        }
    }

    func testEveryStyleHasEveryFrameAccessoryAndTrinket() {
        for style in PetSettings.Style.allCases {
            let set = EmberSpriteSet.of(style)
            for f in EmberSpriteSet.requiredFrames { XCTAssertNotNil(set.frames[f], "\(style) missing \(f)") }
            for a in PetSettings.Accessory.allCases where a != .none {
                XCTAssertNotNil(set.accessories[a.rawValue], "\(style) missing \(a)")
            }
            for t in PetSettings.Trinket.allCases where t != .none {
                XCTAssertNotNil(set.trinkets[t.rawValue], "\(style) missing \(t)")
            }
        }
    }

    func testEveryMoodPicksAnExistingFrame() {
        let set = EmberSprites.cozy
        for mood in [PetMood.sleeping, .idle, .listening, .thinking, .happy] {
            for step in 0..<24 {
                let name = EmberAnimator.frame(for: mood, at: Double(step) / 8)
                XCTAssertNotNil(set.frames[name], "\(mood) → \(name)")
            }
        }
    }

    func testListeningActuallyMoves() {
        let names = Set((0..<8).map { EmberAnimator.frame(for: .listening, at: Double($0) / 8) })
        XCTAssertGreaterThan(names.count, 1)
    }

    func testAccessoryIsDrawnOnTop() {
        let set = EmberSprites.cozy
        let plain = set.composed(frame: "idle", accessory: .none)
        let hat = set.composed(frame: "idle", accessory: .topHat)
        XCTAssertEqual(plain, set.frames["idle"])
        XCTAssertNotEqual(plain, hat)
        XCTAssertEqual(hat.count, EmberSpriteSet.height)
    }
}
