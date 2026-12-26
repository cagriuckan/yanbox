import CoreGraphics
import Foundation

/// A size the user chose for a card. Width is in quarters of the panel, height in rows.
public struct CardSize: Equatable, Sendable {
    public var width: Int
    public var height: Int
    public init(width: Int, height: Int) {
        self.width = min(max(width, 1), 4)
        self.height = min(max(height, 1), 2)
    }
}

public struct GridCell: Equatable, Sendable {
    public var x: Int, y: Int, w: Int, h: Int
    public init(x: Int, y: Int, w: Int, h: Int) { self.x = x; self.y = y; self.w = w; self.h = h }
}

public struct BentoLayout: Equatable, Sendable {
    public let columns: Int
    public let rows: Int
    public let cells: [GridCell]

    /// Places cards in order, each in the first free spot, then grows cards into the leftover space.
    /// - Parameter sizes: nil marks a card without a chosen size; those grow first.
    public init(sizes: [CardSize?], width: Double, height: Double, preferredColumns: Int? = nil) {
        let columns = preferredColumns.map { min(4, max(1, $0)) } ?? Self.columns(for: sizes, width: width, height: height)
        var sizes = sizes
        self.init(sizes: sizes, columns: columns)
        // Rarely, tall cards lock a gap that nothing can grow into. Widths matter more, so heights give way.
        while cells.reduce(0, { $0 + $1.w * $1.h }) < rows * columns, let i = sizes.lastIndex(where: { $0?.height == 2 }) {
            sizes[i]?.height = 1
            self.init(sizes: sizes, columns: columns)
        }
    }

    private init(sizes: [CardSize?], columns: Int) {
        var cells: [GridCell] = []
        var taken: Set<Int> = [] // y * columns + x
        func isFree(_ c: GridCell) -> Bool {
            guard c.x >= 0, c.y >= 0, c.x + c.w <= columns else { return false }
            return (c.y..<c.y + c.h).allSatisfy { y in (c.x..<c.x + c.w).allSatisfy { !taken.contains(y * columns + $0) } }
        }
        func take(_ c: GridCell) {
            for y in c.y..<c.y + c.h { for x in c.x..<c.x + c.w { taken.insert(y * columns + x) } }
        }

        for size in sizes {
            let w = size.map { columns == 4 ? $0.width : max(1, Int((Double($0.width * columns) / 4).rounded())) } ?? 1
            var cell = GridCell(x: 0, y: 0, w: w, h: size?.height ?? 1)
            while !isFree(cell) {
                cell.x += 1
                if cell.x + w > columns { cell.x = 0; cell.y += 1 }
            }
            take(cell)
            cells.append(cell)
        }
        let rows = cells.map { $0.y + $0.h }.max() ?? 0

        /// Each strip is the free line next to a card that the card would absorb: below, above, right, left.
        func grow(_ i: Int) -> Bool {
            let c = cells[i]
            let options: [(strip: GridCell, grown: GridCell)] = [
                (GridCell(x: c.x, y: c.y + c.h, w: c.w, h: 1), GridCell(x: c.x, y: c.y, w: c.w, h: c.h + 1)),
                (GridCell(x: c.x, y: c.y - 1, w: c.w, h: 1), GridCell(x: c.x, y: c.y - 1, w: c.w, h: c.h + 1)),
                (GridCell(x: c.x + c.w, y: c.y, w: 1, h: c.h), GridCell(x: c.x, y: c.y, w: c.w + 1, h: c.h)),
                (GridCell(x: c.x - 1, y: c.y, w: 1, h: c.h), GridCell(x: c.x - 1, y: c.y, w: c.w + 1, h: c.h)),
            ]
            for o in options where o.strip.y + o.strip.h <= rows && isFree(o.strip) {
                take(o.strip)
                cells[i] = o.grown
                return true
            }
            return false
        }
        // Chosen sizes give way only when no automatic card can fill the gap.
        let automatic = sizes.indices.filter { sizes[$0] == nil }, chosen = sizes.indices.filter { sizes[$0] != nil }
        while taken.count < rows * columns {
            if automatic.map(grow).contains(true) { continue }
            guard chosen.contains(where: grow) else { break }
        }

        self.columns = columns
        self.rows = rows
        self.cells = cells
    }

    private static func columns(for sizes: [CardSize?], width: Double, height: Double) -> Int {
        let portrait = width < height
        // A fixed grid keeps "half" meaning half while the other cards change.
        if sizes.contains(where: { $0 != nil }) { return portrait ? 2 : 4 }
        guard sizes.count > 1, width > 0, height > 0 else { return 1 }
        func score(_ columns: Int) -> Double {
            let rows = (sizes.count + columns - 1) / columns
            let aspect = (width / Double(columns)) / (height / Double(rows))
            let empty = Double(rows * columns - sizes.count) / Double(rows * columns)
            return abs(log(aspect)) + 2 * empty
        }
        return (1...(portrait ? 2 : 4)).min { score($0) < score($1) } ?? 1
    }

    /// The cell's rectangle in a panel of the given size.
    public func rect(_ i: Int, width: Double, height: Double, spacing: Double) -> CGRect {
        let c = cells[i]
        let cw = (width - spacing * Double(columns - 1)) / Double(columns)
        let ch = (height - spacing * Double(rows - 1)) / Double(rows)
        let x = Double(c.x) * (cw + spacing)
        let y = Double(c.y) * (ch + spacing)
        let w = Double(c.w) * (cw + spacing) - spacing
        let h = Double(c.h) * (ch + spacing) - spacing
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
