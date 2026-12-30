import Accelerate

/// How well two shifted signals agree, cell by cell. Counting cells instead of summing them keeps
/// a small animation from outvoting the page.
struct Agreement {
    private let columns: Int
    private let rows: Int
    /// 1 where either signal has texture.
    private let textured: [Float]
    /// 1 where that texture is about the same in both.
    private let same: [Float]
    /// Share of textured cells that agree.
    let share: Double

    init(_ a: EdgeSignal, from aRow: Int, _ b: EdgeSignal, from bRow: Int, count: Int, noise: Float) {
        columns = a.columns
        rows = count
        let n = vDSP_Length(count * a.columns)
        var texture = [Float](repeating: 0, count: Int(n)), difference = texture, slack = texture
        a.values.withUnsafeBufferPointer { pa in
            b.values.withUnsafeBufferPointer { pb in
                let x = pa.baseAddress! + aRow * a.columns, y = pb.baseAddress! + bRow * b.columns
                vDSP_vmaxmg(x, 1, y, 1, &texture, 1, n)
                vDSP_vsub(y, 1, x, 1, &difference, 1, n)
            }
        }
        vDSP.absolute(difference, result: &difference)
        // Slack is positive where the difference is small next to the texture.
        var part: Float = 0.35, allowance = 3 + 3 * noise
        vDSP_vsmsa(texture, 1, &part, &allowance, &slack, 1, n)
        vDSP_vsub(difference, 1, slack, 1, &slack, 1, n)
        Self.threshold(&texture, at: 8 + 4 * noise)
        Self.threshold(&slack, at: 0)
        vDSP.multiply(texture, slack, result: &slack)
        let total = vDSP.sum(texture)
        share = total > 0 ? Double(vDSP.sum(slack) / total) : 0
        textured = texture
        same = slack
    }

    /// Rows with any texture. A match on a couple of straight lines proves nothing.
    var texturedRows: Int {
        (0..<rows).count { textured[($0 * columns)..<(($0 + 1) * columns)].contains(1) }
    }

    /// Some part of the width disagrees from top to bottom, like the numbers of a table that was
    /// matched whole rows too far. An animation only disagrees where it is.
    var hasForeignColumn: Bool {
        let group = max(1, columns / 32), half = rows / 2
        guard half > 0 else { return false }
        let total = vDSP.sum(textured)
        // When everything agrees less, as with text redrawn at a subpixel offset, expect less here too.
        let limit = Float(0.78 * share * share)
        return stride(from: 0, to: columns, by: group).contains { first in
            let width = min(group, columns - first)
            func sum(_ cells: [Float], _ part: Range<Int>) -> Float {
                (first..<(first + width)).reduce(0) { result, column in
                    var value: Float = 0
                    cells.withUnsafeBufferPointer {
                        vDSP_sve($0.baseAddress! + part.lowerBound * columns + column, columns, &value, vDSP_Length(part.count))
                    }
                    return result + value
                }
            }
            return [0..<half, half..<rows].allSatisfy { part in
                let texture = sum(textured, part)
                return texture > 20 && texture > total * 0.004 && sum(same, part) < texture * limit
            }
        }
    }

    /// 1 above the limit, else 0.
    private static func threshold(_ cells: inout [Float], at limit: Float) {
        var limit = limit, half: Float = 0.5
        let n = vDSP_Length(cells.count)
        cells.withUnsafeMutableBufferPointer { buffer in
            let p = buffer.baseAddress!
            vDSP_vlim(p, 1, &limit, &half, p, 1, n)
            vDSP_vsadd(p, 1, &half, p, 1, n)
        }
    }
}
