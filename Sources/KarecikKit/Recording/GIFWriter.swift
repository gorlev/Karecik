import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Writes an animated GIF frame by frame.
///
/// ImageIO keeps every frame of an animation in memory until the end. Here it encodes one
/// picture at a time and the blocks are joined on disk, so long recordings stay small in memory.
/// Only the part of a frame that changed is stored.
public final class GIFWriter {
    private let file: FileHandle
    private let width: Int
    private let height: Int
    private var previous: [UInt32]?
    /// The last picture waits until its duration is known.
    private var waiting: (body: ImageBlock, start: Double)?
    /// End of the written animation in hundredths of a second, so rounding never adds up.
    private var written = 0

    public init(url: URL, width: Int, height: Int) throws {
        guard (1...65_535).contains(width), (1...65_535).contains(height) else { throw CocoaError(.fileWriteUnknown) }
        self.width = width
        self.height = height
        try Data().write(to: url)
        file = try FileHandle(forWritingTo: url)
        var header = Data("GIF89a".utf8)
        header.append(contentsOf: Self.word(width) + Self.word(height) + [0x70, 0, 0])
        // Loop forever.
        header.append(contentsOf: [0x21, 0xFF, 11] + Array("NETSCAPE2.0".utf8) + [3, 1, 0, 0, 0])
        try file.write(contentsOf: header)
    }

    /// `pixels` is BGRA without padding, `time` in seconds, both in playing order.
    public func add(_ pixels: [UInt32], at time: Double) throws {
        precondition(pixels.count == width * height)
        guard let area = changedArea(pixels) else { return }
        let block = try ImageBlock(pixels: pixels, stride: width, area: area)
        try flush(until: time)
        waiting = (block, time)
        previous = pixels
    }

    public func finish(at end: Double) throws {
        try flush(until: end)
        try file.write(contentsOf: [0x3B])
        try file.close()
    }

    private func flush(until time: Double) throws {
        guard let waiting else { return }
        // Browsers slow down anything faster than 2/100 s.
        let delay = max(2, Int((time * 100).rounded()) - written)
        written += delay
        try file.write(contentsOf: waiting.body.data(delay: min(delay, 65_535)))
        self.waiting = nil
    }

    fileprivate static func word(_ value: Int) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF)] }

    /// Bounding box of visible changes. nil when nothing changed.
    private func changedArea(_ pixels: [UInt32]) -> CGRect? {
        guard let previous else { return CGRect(x: 0, y: 0, width: width, height: height) }
        var left = width, right = -1, top = height, bottom = -1
        previous.withUnsafeBufferPointer { old in
            pixels.withUnsafeBufferPointer { new in
                for y in 0..<height {
                    let start = y * width
                    if memcmp(old.baseAddress! + start, new.baseAddress! + start, width * 4) == 0 { continue }
                    guard let first = (0..<width).first(where: { differs(old[start + $0], new[start + $0]) }) else { continue }
                    let last = (first..<width).last { differs(old[start + $0], new[start + $0]) } ?? first
                    left = min(left, first)
                    right = max(right, last)
                    top = min(top, y)
                    bottom = y
                }
            }
        }
        return right < 0 ? nil : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    }

    /// Video compression makes still areas shimmer a little. That is not worth storing.
    private func differs(_ a: UInt32, _ b: UInt32) -> Bool {
        a != b && [0, 8, 16].contains { abs(Int(a >> $0 & 0xFF) - Int(b >> $0 & 0xFF)) > 6 }
    }
}

/// One picture taken out of a single-picture GIF.
private struct ImageBlock {
    var area: CGRect
    var colors: Data
    /// log2 of the number of colors, minus one.
    var colorBits: UInt8
    var isInterlaced: Bool
    /// Minimum code size and LZW sub-blocks.
    var code: Data

    init(pixels: [UInt32], stride: Int, area: CGRect) throws {
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let encoded = NSMutableData()
        guard let provider = CGDataProvider(data: pixels.withUnsafeBytes { Data($0) } as CFData),
              let whole = CGImage(width: stride, height: pixels.count / stride, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let part = whole.cropping(to: area),
              let destination = CGImageDestinationCreateWithData(encoded, UTType.gif.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, part, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try self.init(area: area, gif: [UInt8](encoded as Data))
    }

    private init(area: CGRect, gif: [UInt8]) throws {
        self.area = area
        var at = 13
        guard gif.count > at else { throw CocoaError(.fileReadCorruptFile) }
        func table(_ flags: UInt8) throws -> Data {
            let size = 3 << (Int(flags & 7) + 1)
            guard gif.count >= at + size else { throw CocoaError(.fileReadCorruptFile) }
            defer { at += size }
            return Data(gif[at..<(at + size)])
        }
        func skipSubBlocks() {
            while at < gif.count, gif[at] != 0 { at += Int(gif[at]) + 1 }
            at += 1
        }
        colors = Data()
        colorBits = gif[10] & 7
        if gif[10] & 0x80 != 0 { colors = try table(gif[10]) }
        while at < gif.count, gif[at] == 0x21 {
            at += 2
            skipSubBlocks()
        }
        guard at + 10 < gif.count, gif[at] == 0x2C else { throw CocoaError(.fileReadCorruptFile) }
        let flags = gif[at + 9]
        at += 10
        isInterlaced = flags & 0x40 != 0
        if flags & 0x80 != 0 {
            colorBits = flags & 7
            colors = try table(flags)
        }
        let start = at
        at += 1
        skipSubBlocks()
        guard at <= gif.count, !colors.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        code = Data(gif[start..<at])
    }

    func data(delay: Int) -> Data {
        // Keep this picture on screen, the next one paints over it.
        var data = Data([0x21, 0xF9, 4, 1 << 2] + GIFWriter.word(delay) + [0, 0, 0x2C])
        for value in [area.minX, area.minY, area.width, area.height] { data.append(contentsOf: GIFWriter.word(Int(value))) }
        data.append(0x80 | (isInterlaced ? 0x40 : 0) | colorBits)
        data.append(colors)
        data.append(code)
        return data
    }
}
