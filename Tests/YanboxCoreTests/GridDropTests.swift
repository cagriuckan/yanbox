import XCTest
import YanboxCore

final class GridDropTests: XCTestCase {
    let size = CGSize(width: 900, height: 600)

    func testEdgesTakeTheSlotAndMiddleGroups() throws {
        let sizes = [CardSize?](repeating: nil, count: 6)
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height)
        let rects = sizes.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        for target in sizes.indices {
            let r = rects[target]
            for (dx, dy) in [(-1,0),(1,0),(0,-1),(0,1),(0,0)] {
                let p = CGPoint(x: r.midX + CGFloat(dx) * r.width * 0.43, y: r.midY + CGFloat(dy) * r.height * 0.43)
                for source in sizes.indices where source != target {
                    let drop = try XCTUnwrap(GridDrop(at: p, source: source, rects: rects, spacing: 14))
                    if dx == 0 && dy == 0 {
                        XCTAssertEqual(drop.side, .onto)
                        XCTAssertNil(drop.plan(source: source, sizes: sizes, layout: layout, size: size))
                        continue
                    }
                    let plan = try XCTUnwrap(drop.plan(source: source, sizes: sizes, layout: layout, size: size))
                    XCTAssertEqual(plan.order.sorted(), Array(sizes.indices))
                    XCTAssertEqual(plan.order[plan.destination], source)
                    XCTAssertEqual(plan.destination, target)
                    XCTAssertEqual(plan.layout.cells[plan.destination], layout.cells[target])
                    // The others keep their relative order.
                    XCTAssertEqual(plan.order.filter { $0 != source }, sizes.indices.filter { $0 != source })
                }
            }
        }
    }

    func testLaterPlansKeepOriginalIndices() throws {
        let sizes = [CardSize?](repeating: nil, count: 6)
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height)
        func rects(_ l: BentoLayout) -> [CGRect] {
            sizes.indices.map { l.rect($0, width: size.width, height: size.height, spacing: 14) }
        }
        func edge(_ r: CGRect) -> CGPoint { CGPoint(x: r.maxX - 4, y: r.midY) }
        let first = try XCTUnwrap(GridDrop(at: edge(rects(layout)[2]), source: 0, rects: rects(layout), spacing: 14)?
            .plan(source: 0, sizes: sizes, layout: layout, size: size))
        let shown = rects(first.layout)
        let second = try XCTUnwrap(GridDrop(at: edge(shown[5]), source: first.destination, rects: shown, spacing: 14)?
            .plan(source: first.destination, sizes: sizes, layout: first.layout, size: size)).following(first)
        XCTAssertEqual(second.order.sorted(), Array(sizes.indices))
        XCTAssertEqual(second.order[second.destination], 0)
    }

    func testMixedSizesAndGutter() throws {
        let sizes: [CardSize?] = [CardSize(width: 12, height: 3), CardSize(width: 6, height: 6), nil, nil, nil]
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height)
        let rects = sizes.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        let p = CGPoint(x: rects[0].midX, y: rects[0].maxY + 4)
        let drop = try XCTUnwrap(GridDrop(at: p, source: 4, rects: rects, spacing: 14))
        XCTAssertEqual(drop.side, .below)
        let plan = try XCTUnwrap(drop.plan(source: 4, sizes: sizes, layout: layout, size: size))
        let actual = BentoLayout(sizes: plan.order.map { sizes[$0] }, width: size.width, height: size.height)
        XCTAssertEqual(plan.layout, actual)
        XCTAssertEqual(plan.order, [4, 0, 1, 2, 3])
    }

    func testSingleRowStacks() throws {
        let sizes: [CardSize?] = [nil, nil]
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height, preferredColumns: 2)
        let rects = sizes.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        for (fraction, order) in [(0.05, [0, 1]), (0.95, [1, 0])] {
            let point = CGPoint(x: rects[1].midX, y: rects[1].height * fraction)
            let plan = try XCTUnwrap(GridDrop(at: point, source: 0, rects: rects, spacing: 14)?
                .plan(source: 0, sizes: sizes, layout: layout, size: size))
            XCTAssertEqual(plan.order, order)
            XCTAssertEqual(plan.layout.rows, 6)
        }
    }
}
