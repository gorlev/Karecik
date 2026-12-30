import Accelerate

/// A frame reduced to a few dozen brightness averages per pixel row. Wide averages hide small
/// text rendering differences, while every row stays separate, so offsets are exact.
struct FrameSignature {
    let rows: Int
    /// Always a multiple of `coarseGroup`.
    let columns: Int
    /// Row-major, 0...255.
    let cells: [Float]

    static let coarseGroup = 4
    private static let targetColumns = 128

    init?(_ frame: PixelCanvas, ignoringRight ignored: Int) {
        let width = frame.width, height = frame.rows
        let usable = width - min(ignored, width / 8)
        let bin = max(1, usable / Self.targetColumns)
        let columns = usable / bin / Self.coarseGroup * Self.coarseGroup
        guard columns > 0, height > 1 else { return nil }

        let luminance = UnsafeMutablePointer<UInt8>.allocate(capacity: width * height)
        defer { luminance.deallocate() }
        var source = vImage_Buffer(data: frame.base, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: frame.bytesPerRow)
        var target = vImage_Buffer(data: luminance, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width)
        let weights: [Int16] = [29, 150, 77, 0] // B, G, R, A
        guard vImageMatrixMultiply_ARGB8888ToPlanar8(&source, &target, weights, 256, nil, 0, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return nil }

        let filter = [Float](repeating: 1 / Float(bin), count: bin)
        var line = [Float](repeating: 0, count: width)
        cells = [Float](unsafeUninitializedCapacity: columns * height) { out, count in
            for y in 0..<height {
                vDSP_vfltu8(luminance + y * width, 1, &line, 1, vDSP_Length(width))
                vDSP_desamp(line, bin, filter, out.baseAddress! + y * columns, vDSP_Length(columns), vDSP_Length(bin))
            }
            count = columns * height
        }
        rows = height
        self.columns = columns
    }
}

/// Vertical brightness changes of a frame, the signal offsets are matched on. Flat areas are zero.
struct EdgeSignal {
    let rows: Int
    let columns: Int
    let values: [Float]
    /// energy[y] is the sum of squares of all rows before y.
    let energy: [Double]

    init(_ signature: FrameSignature, silencing quietColumns: [Int]) {
        let columns = signature.columns, rows = signature.rows - 1
        var values = [Float](repeating: 0, count: rows * columns)
        signature.cells.withUnsafeBufferPointer { cells in
            vDSP_vsub(cells.baseAddress!, 1, cells.baseAddress! + columns, 1, &values, 1, vDSP_Length(rows * columns))
        }
        values.withUnsafeMutableBufferPointer { buffer in
            for column in quietColumns { vDSP_vclr(buffer.baseAddress! + column, columns, vDSP_Length(rows)) }
        }
        self.init(rows: rows, columns: columns, values: values)
    }

    /// Fewer, wider columns for the first pass over all offsets.
    func coarse(_ group: Int) -> EdgeSignal {
        var out = [Float](repeating: 0, count: values.count / group)
        vDSP_desamp(values, group, [Float](repeating: 1 / Float(group), count: group), &out, vDSP_Length(out.count), vDSP_Length(group))
        return EdgeSignal(rows: rows, columns: columns / group, values: out)
    }

    private init(rows: Int, columns: Int, values: [Float]) {
        self.rows = rows
        self.columns = columns
        self.values = values
        var energy = [Double](repeating: 0, count: rows + 1)
        values.withUnsafeBufferPointer { buffer in
            for y in 0..<rows {
                var sum: Float = 0
                vDSP_svesq(buffer.baseAddress! + y * columns, 1, &sum, vDSP_Length(columns))
                energy[y + 1] = energy[y] + Double(sum)
            }
        }
        self.energy = energy
    }

    /// Normalized correlation of `count` rows. nil when either side is too flat to say anything.
    static func correlation(_ a: EdgeSignal, from aRow: Int, _ b: EdgeSignal, from bRow: Int, count: Int, minimumEnergy: Double) -> Double? {
        let ea = a.energy[aRow + count] - a.energy[aRow], eb = b.energy[bRow + count] - b.energy[bRow]
        guard ea > minimumEnergy, eb > minimumEnergy else { return nil }
        var dot: Float = 0
        a.values.withUnsafeBufferPointer { pa in
            b.values.withUnsafeBufferPointer { pb in
                vDSP_dotpr(pa.baseAddress! + aRow * a.columns, 1, pb.baseAddress! + bRow * b.columns, 1, &dot, vDSP_Length(count * a.columns))
            }
        }
        return Double(dot) / (ea * eb).squareRoot()
    }
}
