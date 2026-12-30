import Accelerate

/// Finds how far the content moved between two frames of the same size.
enum OffsetFinder {
    struct Movement {
        /// Rows the content moved up. Negative when it moved down (scrolling up).
        var offset: Int
        /// 0...1
        var confidence: Double
        /// Rows at the top and bottom that did not move. Blank content rows may be counted too.
        var header: Int
        var footer: Int
        /// Mean brightness difference of each row of the new frame against the old one, for rows
        /// both frames show. Infinite elsewhere.
        var rowCost: [Float]
    }

    enum Result {
        case still
        case moved(Movement)
        /// The frames differ, but no offset explains it well enough.
        case lost
    }

    /// Sticky band sizes already known from earlier movements.
    struct Bands { var header = 0, footer = 0 }

    static func compare(_ old: FrameSignature, _ new: FrameSignature, expected: Int?, bands: Bands) -> Result {
        let rows = new.rows, columns = new.columns
        let change = Change(old, new)
        guard change.rowCounts.contains(where: { $0 >= 1 }) else { return .still }

        // One changed cell per row is allowed, so that a blinking dot does not end a sticky band.
        let header = change.rowCounts.firstIndex { $0 > 1 } ?? rows
        let footer = rows - 1 - (change.rowCounts.lastIndex { $0 > 1 } ?? -1)
        let span = rows - header - footer
        let shortest = max(16, rows / 14)

        let minimumCount = max(2, Float(rows) * 0.003)
        let quiet = change.columnCounts.indices.filter { change.columnCounts[$0] < minimumCount }
        guard quiet.count < columns else { return .still }
        let a = EdgeSignal(new, silencing: quiet), b = EdgeSignal(old, silencing: quiet)
        let minimumEnergy = max(400, 0.01 * max(a.energy[a.rows], b.energy[b.rows]))
        let unmoved = EdgeSignal.correlation(a, from: 0, b, from: 0, count: a.rows, minimumEnergy: minimumEnergy) ?? 0

        if span > shortest, let match = best(a, b, header: header, span: span - 1, shortest: shortest,
                                             expected: expected, minimumEnergy: minimumEnergy, noise: change.noise) {
            if match.offset == 0 { return .still }
            let cost = rowCosts(old, new, offset: match.offset, rows: header..<(rows - footer), activeColumns: columns - quiet.count)
            // A small overlap can match by chance, so it has to match better.
            let steady = expected.map { abs($0 - match.offset) <= 2 } ?? false
            if match.agreement.share >= 0.88 - 0.26 * min(1, 2 * match.share),
               steady || (match.agreement.texturedRows >= 8 && !match.agreement.hasForeignColumn) {
                return .moved(Movement(offset: match.offset, confidence: match.agreement.share, header: header, footer: footer, rowCost: cost))
            }
        }
        if let blank = blankMovement(old, new, expected: expected, bands: bands, columns: columns) { return .moved(blank) }
        return unmoved > 0.55 || span <= shortest ? .still : .lost
    }

    // MARK: Search

    private struct Candidate {
        var offset: Int
        var agreement: Agreement
        /// Share of the frame's texture that lies in the overlap.
        var share: Double
    }

    private static func best(_ a: EdgeSignal, _ b: EdgeSignal, header: Int, span: Int, shortest: Int,
                             expected: Int?, minimumEnergy: Double, noise: Float) -> Candidate? {
        let limit = span - shortest
        guard limit > 0 else { return nil }
        func score(_ d: Int, _ a: EdgeSignal, _ b: EdgeSignal, _ minimum: Double) -> Double? {
            EdgeSignal.correlation(a, from: header + max(0, -d), b, from: header + max(0, d), count: span - abs(d), minimumEnergy: minimum)
        }
        let group = FrameSignature.coarseGroup
        let coarseA = a.coarse(group), coarseB = b.coarse(group)
        let coarseMinimum = minimumEnergy / Double(group) / 4
        var scores = [Double](repeating: -1, count: 2 * limit + 1)
        for d in -limit...limit { scores[d + limit] = score(d, coarseA, coarseB, coarseMinimum) ?? -1 }

        // Only peaks: the neighbors of a peak are never better answers, just blurrier ones.
        var peaks = scores.indices.filter { i in
            scores[i] > 0.3 && (i == 0 || scores[i] >= scores[i - 1]) && (i == scores.count - 1 || scores[i] > scores[i + 1])
        }
        peaks.sort { scores[$0] > scores[$1] }
        var shortlist = Array(peaks.prefix(16))
        if let expected, let near = peaks.dropFirst(16).filter({ abs($0 - limit - expected) <= 12 }).first { shortlist.append(near) }

        let total = a.energy[header + span] - a.energy[header]
        let candidates = shortlist.compactMap { i -> Candidate? in
            let d = i - limit
            guard score(d, a, b, minimumEnergy) != nil else { return nil }
            let start = header + max(0, -d)
            let agreement = Agreement(a, from: start, b, from: start + d, count: span - abs(d), noise: noise)
            let share = total > 0 ? (a.energy[start + span - abs(d)] - a.energy[start]) / total : 0
            return Candidate(offset: d, agreement: agreement, share: share)
        }
        guard let top = candidates.max(by: { $0.agreement.share < $1.agreement.share }) else { return nil }
        // Repeated patterns match at many offsets. Among equals, stay with the scrolling rhythm.
        let equals = candidates.filter { 1 - $0.agreement.share <= (1 - top.agreement.share) * 1.3 + 0.002 }
        return equals.min { abs($0.offset - (expected ?? 0)) < abs($1.offset - (expected ?? 0)) }
    }

    /// Content left the frame and what remains is blank: nothing to match, but the usual step
    /// fits when it contradicts nothing.
    private static func blankMovement(_ old: FrameSignature, _ new: FrameSignature, expected: Int?, bands: Bands, columns: Int) -> Movement? {
        guard let expected, expected != 0 else { return nil }
        let rows = new.rows, inner = bands.header..<max(bands.header, rows - bands.footer)
        let sign = expected.signum()
        var size = abs(expected)
        while size < inner.count - 8 {
            let cost = rowCosts(old, new, offset: sign * size, rows: inner, activeColumns: columns)
            if !cost.contains(where: { $0.isFinite && $0 > 0.5 }) {
                return Movement(offset: sign * size, confidence: 0.5, header: bands.header, footer: bands.footer, rowCost: cost)
            }
            size += max(1, rows / 40)
        }
        return nil
    }

    private static func rowCosts(_ old: FrameSignature, _ new: FrameSignature, offset: Int, rows: Range<Int>, activeColumns: Int) -> [Float] {
        let columns = new.columns
        var cost = [Float](repeating: .infinity, count: new.rows)
        let first = rows.lowerBound + max(0, -offset), count = rows.count - abs(offset)
        guard count > 0 else { return cost }
        var difference = [Float](repeating: 0, count: count * columns)
        new.cells.withUnsafeBufferPointer { n in
            old.cells.withUnsafeBufferPointer { o in
                vDSP_vsub(o.baseAddress! + (first + offset) * columns, 1, n.baseAddress! + first * columns, 1, &difference, 1, vDSP_Length(count * columns))
            }
        }
        difference.withUnsafeBufferPointer { buffer in
            for i in 0..<count {
                var sum: Float = 0
                vDSP_svemg(buffer.baseAddress! + i * columns, 1, &sum, vDSP_Length(columns))
                cost[first + i] = sum / Float(max(1, activeColumns))
            }
        }
        return cost
    }
}

/// Which cells differ between two frames when nothing is shifted.
private struct Change {
    var rowCounts: [Float]
    var columnCounts: [Float]
    /// Typical difference of cells that did not really change.
    var noise: Float

    init(_ old: FrameSignature, _ new: FrameSignature) {
        let rows = new.rows, columns = new.columns, count = vDSP_Length(rows * columns)
        var cells = [Float](repeating: 0, count: rows * columns)
        vDSP_vsub(old.cells, 1, new.cells, 1, &cells, 1, count)
        vDSP.absolute(cells, result: &cells)
        // Most cells of most screens are flat, so the median difference is the noise.
        let samples = stride(from: 0, to: cells.count, by: max(1, cells.count / 1009)).map { cells[$0] }.sorted()
        noise = min(3, samples[samples.count / 2])
        var limit = 3 + 4 * noise, half: Float = 0.5
        cells.withUnsafeMutableBufferPointer { buffer in
            let p = buffer.baseAddress!
            vDSP_vlim(p, 1, &limit, &half, p, 1, count)
            vDSP_vsadd(p, 1, &half, p, 1, count)
        }
        var rowCounts = [Float](repeating: 0, count: rows), columnCounts = [Float](repeating: 0, count: columns)
        cells.withUnsafeBufferPointer { buffer in
            for y in 0..<rows { vDSP_sve(buffer.baseAddress! + y * columns, 1, &rowCounts[y], vDSP_Length(columns)) }
            for x in 0..<columns { vDSP_sve(buffer.baseAddress! + x, columns, &columnCounts[x], vDSP_Length(rows)) }
        }
        self.rowCounts = rowCounts
        self.columnCounts = columnCounts
    }
}
