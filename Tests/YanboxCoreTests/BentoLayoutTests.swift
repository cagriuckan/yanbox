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
                XCTAssertTrue(x < l.columns && y < l.rows, "outside: \(label)")
            } }
        }
        XCTAssertEqual(seen.count, l.columns * l.rows, "gap: \(label)")
    }

    func testAutomaticGrids() {
        XCTAssertEqual([1, 2, 3, 4, 6, 8].map { layout(Array(repeating: nil, count: $0)).columns }, [1, 2, 3, 2, 3, 4])
        XCTAssertEqual(layout([]).cells, [])
    }

    func testChosenWidthIsKeptAndOthersFill() {
        for w in 1...4 {
            for count in 3...8 {
                var sizes: [CardSize?] = Array(repeating: nil, count: count)
                sizes[1] = CardSize(width: w, height: 1)
                let l = layout(sizes)
                XCTAssertEqual(l.cells[1].w, w, "width \(w), \(count) cards")
                XCTAssertEqual(l.cells[1].h, 1, "width \(w), \(count) cards")
            }
        }
    }

    /// Every mix of sizes for up to four cards, and many mixes for eight, tiles without gaps or overlaps.
    func testAlwaysTiles() {
        let options: [CardSize?] = [nil] + (1...4).flatMap { w in (1...2).map { CardSize(width: w, height: $0) } }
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

    func testRects() {
        let l = layout([CardSize(width: 2, height: 1), nil, nil])
        XCTAssertEqual(l.rect(0, width: 430, height: 100, spacing: 10), CGRect(x: 0, y: 0, width: 210, height: 100))
        XCTAssertEqual(l.rect(2, width: 430, height: 100, spacing: 10), CGRect(x: 330, y: 0, width: 100, height: 100))
    }
}
