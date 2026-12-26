import Foundation

public struct GridDrop: Equatable {
    public enum Side { case swap, left, right, above, below }
    public let target: Int
    public let side: Side

    public init?(at point: CGPoint, source: Int, rects: [CGRect], spacing: CGFloat) {
        guard rects.indices.contains(source), !rects[source].contains(point) else { return nil }
        // Split gutters between their neighbours, including the gap beside the source.
        func distance(_ r: CGRect) -> CGFloat {
            let x = max(0, r.minX - point.x, point.x - r.maxX)
            let y = max(0, r.minY - point.y, point.y - r.maxY)
            return x * x + y * y
        }
        guard let i = rects.indices.filter({ $0 != source }).min(by: {
            distance(rects[$0]) < distance(rects[$1])
        }), distance(rects[i]) <= spacing * spacing else { return nil }
        let r = rects[i]
        let x = (point.x - r.midX) / r.width, y = (point.y - r.midY) / r.height
        target = i
        if max(abs(x), abs(y)) < 0.25 { side = .swap }
        else if abs(x) > abs(y) { side = x < 0 ? .left : .right }
        else { side = y < 0 ? .above : .below }
    }

    public struct Plan {
        public let order: [Int]
        public let destination: Int
        public let layout: BentoLayout
    }

    private func adjacent(_ a: GridCell, _ b: GridCell) -> Bool {
        let across = a.x < b.x + b.w && b.x < a.x + a.w
        let down = a.y < b.y + b.h && b.y < a.y + a.h
        switch side {
        case .left: return down && a.x + a.w == b.x
        case .right: return down && b.x + b.w == a.x
        case .above: return across && a.y + a.h == b.y
        case .below: return across && b.y + b.h == a.y
        case .swap: return false
        }
    }

    /// Try the target in place first. At an outside edge it may have to move inward.
    /// Repack mixed sizes before accepting a placement, since list neighbours can wrap.
    public func plan(source: Int, sizes: [CardSize?], layout: BentoLayout, size: CGSize) -> Plan? {
        guard sizes.count == layout.cells.count, sizes.indices.contains(source),
              sizes.indices.contains(target), source != target else { return nil }
        let indices = Array(sizes.indices)
        let horizontal = side == .left || side == .right
        var columns = layout.columns
        if side != .swap && sizes.allSatisfy({ ($0?.width ?? 1) == 1 }) {
            if horizontal && columns == 1 { columns = 2 }
            if !horizontal && layout.rows == 1 { columns = max(1, sizes.count / 2) }
        }
        func pack(_ order: [Int]) -> BentoLayout {
            let ordered = order.map { sizes[$0] }
            if columns == layout.columns && ordered == sizes { return layout }
            return BentoLayout(sizes: ordered, width: size.width, height: size.height, preferredColumns: columns)
        }
        if side == .swap {
            var order = indices
            order.swapAt(source, target)
            let result = pack(order)
            return Plan(order: order, destination: target, layout: result)
        }

        let origin = layout.cells[target]
        func distance(_ a: GridCell, _ b: GridCell) -> Int { abs(a.x - b.x) + abs(a.y - b.y) }
        // Bound the search even when a dashboard contains many copies.
        let slots = indices.sorted { distance(layout.cells[$0], origin) < distance(layout.cells[$1], origin) }.prefix(14)
        var best: Plan?
        var score = Int.max
        for t in slots {
            for s in slots where s != t {
                var order = indices
                order.swapAt(target, t)
                order.swapAt(source == t ? target : source, s)
                let result = pack(order)
                let a = result.cells[s], b = result.cells[t]
                guard adjacent(a, b) else { continue }
                let alignment = horizontal ? abs(a.y - b.y) : abs(a.x - b.x)
                var cost = distance(b, origin) * 100 + alignment * 10
                for i in indices where order[i] != source && order[i] != target {
                    cost += distance(layout.cells[order[i]], result.cells[i])
                }
                if cost < score {
                    score = cost
                    best = Plan(order: order, destination: s, layout: result)
                    if cost == 0 { return best }
                }
            }
        }
        return best
    }
}
