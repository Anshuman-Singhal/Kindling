import XCTest
@testable import KindlingCore

final class EmberArtTests: XCTestCase {
    let art = EmberSprites.cozy

    func testEverySpriteIsTheRightSizeAndUsesKnownColors() {
        for (name, grid) in art.frames.merging(art.accessories, uniquingKeysWith: { a, _ in a }) {
            XCTAssertEqual(grid.count, EmberSpriteSet.height, "\(name) rows")
            for row in grid {
                XCTAssertEqual(row.count, EmberSpriteSet.width, "\(name) width")
                for ch in row where ch != "." {
                    XCTAssertNotNil(EmberColors.color(for: ch, palette: .ember), "\(name) unknown \(ch)")
                }
            }
        }
        for (name, grid) in art.trinkets {
            XCTAssertEqual(grid.count, EmberSpriteSet.trinketSize, name)
            XCTAssertTrue(grid.allSatisfy { $0.count == EmberSpriteSet.trinketSize }, name)
            for ch in grid.joined() where ch != "." {
                XCTAssertNotNil(EmberColors.color(for: ch, palette: .ember), "\(name) unknown \(ch)")
            }
        }
    }

    func testEveryFrameAccessoryAndTrinketExists() {
        for f in EmberSpriteSet.requiredFrames { XCTAssertNotNil(art.frames[f], "missing frame \(f)") }
        for a in PetSettings.Accessory.allCases where a != .none {
            XCTAssertNotNil(art.accessories[a.rawValue], "missing \(a)")
            XCTAssertNotNil(art.anchors[a.rawValue], "\(a) has no anchor")
        }
        for t in PetSettings.Trinket.allCases where t != .none {
            XCTAssertNotNil(art.trinkets[t.rawValue], "missing \(t)")
        }
    }

    func testEveryAnchorHasAnOffsetForEveryFrame() {
        for anchor in Set(art.anchors.values) {
            for f in EmberSpriteSet.requiredFrames {
                XCTAssertNotNil(art.anchorOffsets[anchor]?[f], "\(anchor) missing \(f)")
            }
        }
    }

    func testEveryMoodPicksAnExistingFrame() {
        for mood in [PetMood.sleeping, .idle, .listening, .thinking, .happy] {
            for step in 0..<24 {
                let name = EmberAnimator.frame(for: mood, at: Double(step) / 8)
                XCTAssertNotNil(art.frames[name], "\(mood) → \(name)")
            }
        }
    }

    func testListeningActuallyMoves() {
        let names = Set((0..<8).map { EmberAnimator.frame(for: .listening, at: Double($0) / 8) })
        XCTAssertGreaterThan(names.count, 1)
    }

    func testAccessoryIsDrawnOnTopWithHeadroom() {
        let plain = art.composed(frame: "idle", accessory: .none)
        let hat = art.composed(frame: "idle", accessory: .topHat)
        XCTAssertEqual(plain.count, EmberSpriteSet.height + EmberSpriteSet.headroom)
        XCTAssertEqual(Array(plain.suffix(EmberSpriteSet.height)), art.frames["idle"])
        XCTAssertNotEqual(plain, hat)
    }

    func testHatsFollowEmberWhenItHops() {
        // happy2 lifts the head; the hat must move up with it, not stay behind.
        let (_, dy) = art.offset(for: .partyHat, frame: "happy2")
        XCTAssertLessThan(dy, 0)
        let (_, sleepDy) = art.offset(for: .partyHat, frame: "sleep")
        XCTAssertGreaterThan(sleepDy, 0)
        // Nothing tall gets cut off at the top while hopping.
        XCTAssertLessThanOrEqual(-dy, EmberSpriteSet.headroom)
    }

    func testEffectsStayNearEmber() {
        for effect in PetSettings.Effect.allCases {
            for step in 0..<40 {
                for p in EmberAnimator.particles(effect, at: Double(step) / 8) {
                    XCTAssertTrue((-2...26).contains(p.x) && (-2...32).contains(p.y), "\(effect) strayed to \(p)")
                }
            }
        }
        XCTAssertTrue(EmberAnimator.particles(.none, at: 1).isEmpty)
    }
}
