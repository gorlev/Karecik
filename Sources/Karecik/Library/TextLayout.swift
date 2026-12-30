import CoreGraphics

/// Very tall pictures, such as scrolling captures, are read in overlapping slices, because
/// text becomes too small for Vision when the whole page is scaled down.
nonisolated enum Tiles {
    struct Tile: Equatable {
        var rect: CGRect
        /// Vertical span this tile alone reports.
        var core: Range<CGFloat>
    }

    static func split(width: Int, height: Int, tall: Int = 3200, overlap: Int = 240) -> [Tile] {
        let size = max(tall, width)
        guard height > size + size / 3 else {
            return [Tile(rect: CGRect(x: 0, y: 0, width: width, height: height), core: -.infinity ..< .infinity)]
        }
        var tiles: [Tile] = []
        var top = 0
        while true {
            let bottom = min(top + size, height)
            let start: CGFloat = top == 0 ? -.infinity : CGFloat(top + overlap / 2)
            let end: CGFloat = bottom == height ? .infinity : CGFloat(bottom - overlap / 2)
            tiles.append(Tile(rect: CGRect(x: 0, y: top, width: width, height: bottom - top), core: start..<end))
            if bottom == height { return tiles }
            top = bottom - overlap
        }
    }
}

/// Top to bottom, left to right, except that columns of prose are read one after the other.
nonisolated enum ReadingOrder {
    static func sameRow(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.midY - b.midY) < min(a.height, b.height) * 0.5
    }

    static func sorted<T>(_ items: [T], rect: (T) -> CGRect) -> [T] {
        guard items.count > 1 else { return items }
        let height = median(items.map { rect($0).height })
        if let (left, right) = columns(items, rect: rect, height: height) {
            return sorted(left, rect: rect) + sorted(right, rect: rect)
        }
        // A heading across both columns hides the gutter: cut at vertical gaps and look again.
        let bands = bands(items, rect: rect, gap: height * 0.9)
        if bands.count > 1 { return merged(bands, rect: rect, height: height) }
        return rows(items, rect: rect)
    }

    /// Bands that split the same way are one pair of columns, so paragraph breaks that line up
    /// across columns do not make the reader jump between them.
    private static func merged<T>(_ bands: [[T]], rect: (T) -> CGRect, height: CGFloat) -> [T] {
        var result: [T] = []
        var run: [T] = []
        for band in bands {
            if !run.isEmpty, columns(run + band, rect: rect, height: height) != nil {
                run += band
            } else {
                if !run.isEmpty { result += sorted(run, rect: rect) }
                run = band
            }
        }
        // `run` is never everything: that would have been found as columns before cutting.
        return result + sorted(run, rect: rect)
    }

    private static func rows<T>(_ items: [T], rect: (T) -> CGRect) -> [T] {
        var rows: [[T]] = []
        for item in items.sorted(by: { rect($0).midY < rect($1).midY }) {
            if let last = rows.last?.first, sameRow(rect(last), rect(item)) {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.flatMap { $0.sorted { rect($0).minX < rect($1).minX } }
    }

    /// The widest clear vertical gutter with prose on both sides.
    private static func columns<T>(_ items: [T], rect: (T) -> CGRect, height: CGFloat) -> ([T], [T])? {
        let ordered = items.sorted { rect($0).minX < rect($1).minX }
        var right = rect(ordered[0]).maxX
        var best: (gap: CGFloat, index: Int)?
        for index in 1..<ordered.count {
            let gap = rect(ordered[index]).minX - right
            if gap > height * 1.5, gap > (best?.gap ?? 0) { best = (gap, index) }
            right = max(right, rect(ordered[index]).maxX)
        }
        guard let best else { return nil }
        let left = Array(ordered[..<best.index]), other = Array(ordered[best.index...])
        // Short cells are a table or a form, which reads across.
        guard [left, other].allSatisfy({ side in
            side.count >= 3 && median(side.map { rect($0).width }) > height * 7
        }) else { return nil }
        return (left, other)
    }

    private static func bands<T>(_ items: [T], rect: (T) -> CGRect, gap: CGFloat) -> [[T]] {
        var bands: [[T]] = []
        var bottom = -CGFloat.infinity
        for item in items.sorted(by: { rect($0).minY < rect($1).minY }) {
            if rect(item).minY - bottom > gap || bands.isEmpty { bands.append([item]) } else { bands[bands.count - 1].append(item) }
            bottom = max(bottom, rect(item).maxY)
        }
        return bands
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        values.sorted()[values.count / 2]
    }
}
