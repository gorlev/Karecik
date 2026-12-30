import CoreGraphics
import Foundation

/// BGRA rows in anonymous memory. Pages the picture never touches cost nothing, so a canvas can
/// reserve its largest possible height up front and grow without copying.
final class PixelCanvas {
    let width: Int
    let rows: Int
    let bytesPerRow: Int
    let colorSpace: CGColorSpace
    let base: UnsafeMutableRawPointer
    private let length: Int

    static let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    init?(width: Int, rows: Int, colorSpace: CGColorSpace) {
        guard width > 0, rows > 0 else { return nil }
        self.width = width
        self.rows = rows
        self.colorSpace = colorSpace
        bytesPerRow = width * 4
        length = bytesPerRow * rows
        guard let memory = mmap(nil, length, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0), memory != MAP_FAILED else { return nil }
        base = memory
    }

    deinit { munmap(base, length) }

    func row(_ y: Int) -> UnsafeMutableRawPointer { base + y * bytesPerRow }

    func draw(_ image: CGImage) -> Bool {
        guard let context = CGContext(data: base, width: width, height: rows, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                      space: colorSpace, bitmapInfo: Self.bitmapInfo) else { return false }
        context.interpolationQuality = .none
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: rows))
        return true
    }

    func copyRows(from source: PixelCanvas, _ range: Range<Int>, to y: Int) {
        guard !range.isEmpty else { return }
        memcpy(row(y), source.row(range.lowerBound), range.count * bytesPerRow)
    }

    /// Every pixel of every row in the range has its row's first color.
    func isPlain(_ range: Range<Int>) -> Bool {
        range.allSatisfy { memcmp(row($0), row($0) + 4, bytesPerRow - 4) == 0 }
    }

    /// A picture of some rows that shares this memory and keeps it alive.
    func image(rows range: Range<Int>) -> CGImage? {
        guard !range.isEmpty else { return nil }
        let owner = Unmanaged.passRetained(self)
        guard let provider = CGDataProvider(dataInfo: owner.toOpaque(), data: row(range.lowerBound), size: range.count * bytesPerRow,
                                            releaseData: { info, _, _ in Unmanaged<PixelCanvas>.fromOpaque(info!).release() }) else {
            owner.release()
            return nil
        }
        return CGImage(width: width, height: range.count, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
                       space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: Self.bitmapInfo), provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
