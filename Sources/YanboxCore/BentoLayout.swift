import CoreGraphics
import Foundation

/// A size the user chose for a card. Width is in twelfths of the panel, height in thirds of a normal row.
public struct CardSize: Equatable, Sendable {
    public var width: Int
    public var height: Int
    public init(width: Int, height: Int) {
        self.width = min(max(width, Self.minimum), BentoLayout.columns)
        self.height = max(height, Self.minimum)
    }

    /// Smaller cards have no room for their content.
    public static let minimum = 2
    /// The height of a card without a chosen size.
    public static let row = 3
}

public struct GridCell: Equatable, Sendable {
    public var x: Int, y: Int, w: Int, h: Int
    public init(x: Int, y: Int, w: Int, h: Int) { self.x = x; self.y = y; self.w = w; self.h = h }
}

public struct BentoLayout: Equatable, Sendable {
    public static let columns = 12
    /// How many automatic cards fit side by side.
    public let shape: Int
    public let rows: Int
    public let cells: [GridCell]

    /// Places cards in order, each in the first free spot, then grows cards into the leftover space.
    /// - Parameter sizes: nil marks a card without a chosen size; those grow first.
    public init(sizes: [CardSize?], width: Double, height: Double, preferredColumns: Int? = nil) {
        let shape = preferredColumns.map { min(4, max(1, $0)) } ?? Self.shape(count: sizes.count, width: width, height: height)
        // A portrait panel is too narrow for the smallest width.
        let least = Self.leastWidth(portrait: width < height)
        let wishes = sizes.map { $0.map { CardSize(width: max($0.width, least), height: $0.height) } }
        var sizes = sizes.map { $0.map { CardSize(width: max($0.width, least), height: $0.height) } }
        self.init(sizes: sizes, shape: shape, least: least)
        // Rarely, uneven heights lock a gap that nothing can grow into. Widths matter more, so heights give way.
        while cells.reduce(0, { $0 + $1.w * $1.h }) < rows * Self.columns,
              let i = sizes.lastIndex(where: { $0 != nil && $0?.height != CardSize.row }) {
            sizes[i]?.height = CardSize.row
            self.init(sizes: sizes, shape: shape, least: least)
        }
        self = honouring(wishes, portrait: width < height).evened(wishes)
    }

    private init(shape: Int, rows: Int, cells: [GridCell]) {
        self.shape = shape
        self.rows = rows
        self.cells = cells
    }

    private init(sizes: [CardSize?], shape: Int, least: Int) {
        let columns = Self.columns
        var cells: [GridCell] = []
        var taken: Set<Int> = [] // y * columns + x
        func isFree(_ c: GridCell) -> Bool {
            guard c.x >= 0, c.y >= 0, c.x + c.w <= columns else { return false }
            return (c.y..<c.y + c.h).allSatisfy { y in (c.x..<c.x + c.w).allSatisfy { !taken.contains(y * columns + $0) } }
        }
        func take(_ c: GridCell) {
            for y in c.y..<c.y + c.h { for x in c.x..<c.x + c.w { taken.insert(y * columns + x) } }
        }

        /// Narrows the automatic cards that began a row, so a wide chosen card fits beside them instead of below.
        func makeRoom(for width: Int) {
            guard let last = cells.last, last.x + last.w < columns, last.x + last.w + width > columns else { return }
            var first = cells.count
            while first > 0, sizes[first - 1] == nil, cells[first - 1].y == last.y, cells[first - 1].h == last.h,
                  first == cells.count || cells[first - 1].x + cells[first - 1].w == cells[first].x { first -= 1 }
            let count = cells.count - first
            guard count > 0 else { return }
            let space = columns - width - cells[first].x
            guard space >= count * least else { return }
            for c in cells[first...] { for y in c.y..<c.y + c.h { for x in c.x..<c.x + c.w { taken.remove(y * columns + x) } } }
            var x = cells[first].x
            for n in 0..<count {
                cells[first + n].x = x
                cells[first + n].w = space / count + (n < space % count ? 1 : 0)
                x += cells[first + n].w
                take(cells[first + n])
            }
        }

        for size in sizes {
            let w = size?.width ?? columns / shape
            if size != nil { makeRoom(for: w) }
            var cell = GridCell(x: 0, y: 0, w: w, h: size?.height ?? CardSize.row)
            while !isFree(cell) {
                // An automatic card narrows to fit beside a chosen one instead of leaving the space empty.
                if size == nil, let narrow = (least..<w).reversed().map({ GridCell(x: cell.x, y: cell.y, w: $0, h: cell.h) }).first(where: isFree) {
                    cell = narrow
                    break
                }
                cell.x += 1
                if cell.x + (size == nil ? least : w) > columns { cell.x = 0; cell.y += 1 }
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

        self.shape = shape
        self.rows = rows
        self.cells = cells
    }

    /// Filling gaps can stretch a chosen card. Moving the lines around it hands the extra space to its neighbours.
    private func honouring(_ wishes: [CardSize?], portrait: Bool) -> BentoLayout {
        func miss(_ cells: [GridCell]) -> Int {
            zip(cells, wishes).reduce(0) { sum, pair in
                pair.1.map { sum + abs(pair.0.w - $0.width) + abs(pair.0.h - $0.height) } ?? sum
            }
        }
        var best = self, left = miss(cells)
        while left > 0 {
            var better: BentoLayout?
            for (i, wish) in wishes.enumerated() {
                guard let wish else { continue }
                let c = best.cells[i]
                for (edge, change) in [(Edge.right, wish.width - c.w), (.bottom, wish.height - c.h)] where change != 0 {
                    // The line before the card belongs to a neighbour that ends where the card starts.
                    let neighbour = best.cells.firstIndex {
                        edge == .right ? $0.x + $0.w == c.x && $0.y < c.y + c.h && c.y < $0.y + $0.h
                            : $0.y + $0.h == c.y && $0.x < c.x + c.w && c.x < $0.x + $0.w
                    }
                    let moves = [best.moving(edge, of: i, by: change, portrait: portrait),
                                 neighbour.flatMap { best.moving(edge, of: $0, by: -change, portrait: portrait) }]
                    for case let moved? in moves where miss(moved.cells) < left {
                        left = miss(moved.cells)
                        better = moved
                    }
                }
            }
            guard let better else { break }
            best = better
        }
        return best
    }

    /// Automatic cards side by side share their space equally.
    private func evened(_ wishes: [CardSize?]) -> BentoLayout {
        var cells = cells
        let automatic = cells.indices.filter { wishes[$0] == nil }.sorted { (cells[$0].y, cells[$0].x) < (cells[$1].y, cells[$1].x) }
        var run: [Int] = []
        func share() {
            guard let first = run.first else { return }
            let total = run.reduce(0) { $0 + cells[$1].w }
            var x = cells[first].x
            for (n, i) in run.enumerated() {
                cells[i].x = x
                cells[i].w = total / run.count + (n < total % run.count ? 1 : 0)
                x += cells[i].w
            }
        }
        for i in automatic {
            if let last = run.last {
                let a = cells[last], b = cells[i]
                if a.y != b.y || a.h != b.h || a.x + a.w != b.x { share(); run = [] }
            }
            run.append(i)
        }
        share()
        return BentoLayout(shape: shape, rows: rows, cells: cells)
    }

    private static func leastWidth(portrait: Bool) -> Int { portrait ? 4 : CardSize.minimum }

    private static func shape(count: Int, width: Double, height: Double) -> Int {
        let portrait = width < height
        guard count > 1, width > 0, height > 0 else { return 1 }
        func score(_ columns: Int) -> Double {
            let rows = (count + columns - 1) / columns
            let aspect = (width / Double(columns)) / (height / Double(rows))
            let empty = Double(rows * columns - count) / Double(rows * columns)
            return abs(log(aspect)) + 2 * empty
        }
        return (1...(portrait ? 2 : 4)).min { score($0) < score($1) } ?? 1
    }

    /// The cell's rectangle in a panel of the given size.
    public func rect(_ i: Int, width: Double, height: Double, spacing: Double) -> CGRect {
        let c = cells[i], columns = Self.columns
        let cw = (width - spacing * Double(columns - 1)) / Double(columns)
        let ch = (height - spacing * Double(rows - 1)) / Double(rows)
        let x = Double(c.x) * (cw + spacing)
        let y = Double(c.y) * (ch + spacing)
        let w = Double(c.w) * (cw + spacing) - spacing
        let h = Double(c.h) * (ch + spacing) - spacing
        return CGRect(x: x, y: y, width: w, height: h)
    }

    public enum Edge: Sendable { case right, bottom }

    /// Moves the line after a card. Only the cards touching that line change size, so nothing else moves.
    /// nil when the edge lies on the panel's border.
    public func moving(_ edge: Edge, of i: Int, by steps: Int, portrait: Bool = false) -> BentoLayout? {
        let across = edge == .right
        func start(_ c: GridCell) -> Int { across ? c.x : c.y }
        func length(_ c: GridCell) -> Int { across ? c.w : c.h }
        func touch(_ a: GridCell, _ b: GridCell) -> Bool {
            across ? a.y < b.y + b.h && b.y < a.y + a.h : a.x < b.x + b.w && b.x < a.x + a.w
        }
        let line = start(cells[i]) + length(cells[i])
        guard line < (across ? Self.columns : rows) else { return nil }
        // The line continues past a card while cards on either side of it overlap.
        var before: Set<Int> = [i], after: Set<Int> = [], count = 0
        while before.count + after.count != count {
            count = before.count + after.count
            after.formUnion(cells.indices.filter { j in start(cells[j]) == line && before.contains { touch(cells[$0], cells[j]) } })
            before.formUnion(cells.indices.filter { j in
                start(cells[j]) + length(cells[j]) == line && after.contains { touch(cells[$0], cells[j]) }
            })
        }
        let least = across ? Self.leastWidth(portrait: portrait) : CardSize.minimum
        let back = max(0, (before.map { length(cells[$0]) }.min() ?? 0) - least)
        let forward = max(0, (after.map { length(cells[$0]) }.min() ?? 0) - least)
        let d = min(max(steps, -back), forward)
        var moved = cells
        for j in before { if across { moved[j].w += d } else { moved[j].h += d } }
        for j in after {
            if across { moved[j].x += d; moved[j].w -= d } else { moved[j].y += d; moved[j].h -= d }
        }
        return BentoLayout(shape: shape, rows: rows, cells: moved)
    }

    /// The order and chosen sizes that rebuild this layout. Cards stay automatic when that is enough.
    public func arrangement(from old: BentoLayout, sizes: [CardSize?], width: Double, height: Double) -> (order: [Int], sizes: [CardSize?]) {
        var kept = sizes
        for i in cells.indices where cells[i].w != old.cells[i].w || cells[i].h != old.cells[i].h {
            kept[i] = CardSize(width: cells[i].w, height: cells[i].h)
        }
        if BentoLayout(sizes: kept, width: width, height: height, preferredColumns: shape).cells == cells {
            return (Array(cells.indices), kept)
        }
        // Placing every card in reading order always gives the same tiling.
        return (cells.indices.sorted { (cells[$0].y, cells[$0].x) < (cells[$1].y, cells[$1].x) },
                cells.map { CardSize(width: $0.w, height: $0.h) })
    }
}
