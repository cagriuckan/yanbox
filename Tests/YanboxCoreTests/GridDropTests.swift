import XCTest
import YanboxCore

final class GridDropTests: XCTestCase {
    let size = CGSize(width: 900, height: 600)

    func testFourDirectionsIncludingOutsideEdges() throws {
        let sizes = [CardSize?](repeating: nil, count: 6)
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height)
        let rects = sizes.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        for target in sizes.indices {
            let r = rects[target]
            for (dx, dy) in [(-1,0),(1,0),(0,-1),(0,1),(0,0)] {
                let p = CGPoint(x: r.midX + CGFloat(dx) * r.width * 0.43, y: r.midY + CGFloat(dy) * r.height * 0.43)
                for source in sizes.indices where source != target {
                    let drop = try XCTUnwrap(GridDrop(at: p, source: source, rects: rects, spacing: 14))
                    let plan = try XCTUnwrap(drop.plan(source: source, sizes: sizes, layout: layout, size: size))
                    XCTAssertEqual(plan.order.sorted(), Array(sizes.indices))
                    XCTAssertEqual(plan.order[plan.destination], source)
                    if dx == 0 && dy == 0 {
                        XCTAssertEqual(plan.destination, target)
                        XCTAssertEqual(plan.order[source], target)
                    } else {
                        let a = plan.layout.cells[plan.destination]
                        let b = plan.layout.cells[try XCTUnwrap(plan.order.firstIndex(of: target))]
                        XCTAssertEqual(a.x - b.x, dx)
                        XCTAssertEqual(a.y - b.y, dy)
                    }
                }
            }
        }
    }

    func testMixedSizesAndGutter() throws {
        let sizes: [CardSize?] = [CardSize(width: 4, height: 1), CardSize(width: 2, height: 2), nil, nil, nil]
        let layout = BentoLayout(sizes: sizes, width: size.width, height: size.height)
        let rects = sizes.indices.map { layout.rect($0, width: size.width, height: size.height, spacing: 14) }
        let p = CGPoint(x: rects[0].midX, y: rects[0].maxY + 4)
        let drop = try XCTUnwrap(GridDrop(at: p, source: 4, rects: rects, spacing: 14))
        XCTAssertEqual(drop.side, .below)
        let plan = try XCTUnwrap(drop.plan(source: 4, sizes: sizes, layout: layout, size: size))
        let actual = BentoLayout(sizes: plan.order.map { sizes[$0] }, width: size.width, height: size.height)
        XCTAssertEqual(plan.layout, actual)
        XCTAssertEqual(actual.cells[plan.destination].y, actual.cells[try XCTUnwrap(plan.order.firstIndex(of: 0))].y + 1)
        let left = try XCTUnwrap(GridDrop(at: CGPoint(x: 5, y: rects[0].midY), source: 4, rects: rects, spacing: 14))
        XCTAssertNil(left.plan(source: 4, sizes: sizes, layout: layout, size: size))
    }
}
