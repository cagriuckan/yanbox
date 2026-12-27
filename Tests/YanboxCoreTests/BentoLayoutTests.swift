import XCTest
@testable import YanboxCore

final class BentoLayoutTests: XCTestCase {
    private func layout(_ sizes: [CardSize?], portrait: Bool = false) -> BentoLayout {
        BentoLayout(sizes: sizes, width: portrait ? 900 : 1470, height: portrait ? 1470 : 900)
    }

    private func check(_ l: BentoLayout, _ label: String) {
        var seen: Set<[Int]> = []
        for c in l.cells {
            for y in c.y..<c.y + c.h { for x in c.x..<c.x + c.w {
                XCTAssertTrue(seen.insert([x, y]).inserted, "overlap: \(label)")
                XCTAssertTrue(x < BentoLayout.columns && y < l.rows, "outside: \(label)")
            } }
        }
        XCTAssertEqual(seen.count, BentoLayout.columns * l.rows, "gap: \(label)")
    }

    func testAutomaticGrids() {
        XCTAssertEqual([1, 2, 3, 4, 6, 8].map { layout(Array(repeating: nil, count: $0)).shape }, [1, 2, 3, 2, 3, 4])
        XCTAssertEqual(layout([]).cells, [])
    }

    func testChosenWidthIsKeptAndOthersFill() {
        for w in Array(2...10) + [12] { // 11 leaves no room for another card
            for count in 3...8 {
                var sizes: [CardSize?] = Array(repeating: nil, count: count)
                sizes[1] = CardSize(width: w, height: 3)
                let l = layout(sizes)
                XCTAssertEqual(l.cells[1].w, w, "width \(w), \(count) cards")
                XCTAssertEqual(l.cells[1].h, 3, "width \(w), \(count) cards")
            }
        }
    }

    /// Every mix of sizes for up to four cards, and many mixes for eight, tiles without gaps or overlaps.
    func testAlwaysTiles() {
        let options: [CardSize?] = [nil] + [2, 5, 7, 12].flatMap { w in [2, 4].map { CardSize(width: w, height: $0) } }
        for count in 1...4 {
            for n in 0..<Int(pow(Double(options.count), Double(count))) {
                var k = n
                let sizes = (0..<count).map { _ -> CardSize? in defer { k /= options.count }; return options[k % options.count] }
                for p in [false, true] { check(layout(sizes, portrait: p), "\(sizes) portrait \(p)") }
            }
        }
        var seed: UInt64 = 7
        for _ in 0..<3000 {
            let sizes = (0..<8).map { _ -> CardSize? in
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return options[Int(seed >> 33) % options.count]
            }
            check(layout(sizes), "\(sizes)")
        }
    }

    /// Moving a line keeps every other card in place, and the saved sizes rebuild exactly what was shown.
    func testMovingLines() throws {
        var seed: UInt64 = 11
        func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) % n }
        for _ in 0..<1500 {
            var sizes: [CardSize?] = (0..<2 + random(8)).map { _ in random(2) == 0 ? nil : CardSize(width: 2 + random(11), height: 2 + random(6)) }
            var shown = layout(sizes)
            for _ in 0..<3 {
                let i = random(sizes.count), edge: BentoLayout.Edge = random(2) == 0 ? .right : .bottom, steps = random(9) - 4
                guard let moved = shown.moving(edge, of: i, by: steps) else { continue }
                check(moved, "\(sizes) \(edge) \(i) \(steps)")
                XCTAssertTrue(moved.cells.allSatisfy { $0.w >= CardSize.minimum && $0.h >= CardSize.minimum })
                let result = moved.arrangement(from: shown, sizes: sizes, width: 1470, height: 900)
                let order = result.order
                sizes = order.map { result.sizes[$0] }
                shown = BentoLayout(sizes: sizes, width: 1470, height: 900, preferredColumns: shown.shape)
                XCTAssertEqual(shown.cells, order.map { moved.cells[$0] })
            }
        }
        let two = layout([nil, nil])
        XCTAssertEqual(two.moving(.right, of: 0, by: 2)?.cells.map(\.w), [8, 4])
        XCTAssertEqual(two.moving(.right, of: 0, by: 50)?.cells.map(\.w), [10, 2])
        XCTAssertNil(two.moving(.right, of: 1, by: 1))
        XCTAssertNil(two.moving(.bottom, of: 0, by: 1))
    }

    func testRects() {
        let l = layout([CardSize(width: 6, height: 3), nil, nil])
        for (i, x, width) in [(0, 0.0, 210.0), (1, 220, 100), (2, 330, 100)] {
            let r = l.rect(i, width: 430, height: 100, spacing: 10)
            XCTAssertEqual(r.minX, x, accuracy: 0.001)
            XCTAssertEqual(r.width, width, accuracy: 0.001)
            XCTAssertEqual(r.height, 100, accuracy: 0.001)
        }
    }
}
