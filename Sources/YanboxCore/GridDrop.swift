import Foundation

public struct GridDrop: Equatable {
    public enum Side { case onto, left, right, above, below }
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
        if max(abs(x), abs(y)) < 0.3 { side = .onto }
        else if abs(x) > abs(y) { side = x < 0 ? .left : .right }
        else { side = y < 0 ? .above : .below }
    }

    public struct Plan {
        public let order: [Int]
        public let destination: Int
        public let layout: BentoLayout

        /// Expresses a plan made on top of another arrangement in terms of the original cards.
        public func following(_ earlier: Plan?) -> Plan {
            guard let earlier else { return self }
            return Plan(order: order.map { earlier.order[$0] }, destination: destination, layout: layout)
        }
    }

    /// Dropping onto a card groups it, so only the four sides have a placement.
    /// The card takes the target's slot and the cards in between move along by one.
    public func plan(source: Int, sizes: [CardSize?], layout: BentoLayout, size: CGSize) -> Plan? {
        guard sizes.count == layout.cells.count, sizes.indices.contains(source),
              sizes.indices.contains(target), source != target, side != .onto else { return nil }
        let horizontal = side == .left || side == .right
        var columns = layout.shape
        // A single row or column has no slot above, below or beside a card, so the grid makes one.
        if sizes.allSatisfy({ $0 == nil }) {
            if horizontal && columns == 1 { columns = 2 }
            if !horizontal && layout.rows == CardSize.row { columns = max(1, sizes.count / 2) }
        }
        var order = Array(sizes.indices)
        order.remove(at: source)
        var slot = target
        if columns != layout.shape {
            let after = side == .right || side == .below
            slot = (order.firstIndex(of: target) ?? 0) + (after ? 1 : 0)
        }
        order.insert(source, at: slot)
        let result = BentoLayout(sizes: order.map { sizes[$0] }, width: size.width, height: size.height, preferredColumns: columns)
        return Plan(order: order, destination: slot, layout: result)
    }
}
