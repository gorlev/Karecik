import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Writes an animated GIF frame by frame.
///
/// ImageIO keeps every frame of an animation in memory until the end. Here it encodes one
/// picture at a time and the blocks are joined on disk, so long recordings stay small in memory.
/// Only the part of a frame that changed is stored, and still pixels inside it are transparent.
public final class GIFWriter {
    private let file: FileHandle
    private let width: Int
    private let height: Int
    /// What a viewer shows after the last picture.
    private var shown: [UInt32]?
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
        guard let change = change(to: pixels) else { return }
        let block = try ImageBlock(pixels: change.pixels, stride: width, area: change.area)
        try flush(until: time)
        waiting = (block, time)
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

    /// The visible changes on a clear background, and the box around them. nil when nothing changed.
    private func change(to pixels: [UInt32]) -> (pixels: [UInt32], area: CGRect)? {
        guard shown != nil else {
            shown = pixels
            return (pixels.map { $0 | Self.opaque }, CGRect(x: 0, y: 0, width: width, height: height))
        }
        var left = width, right = -1, top = height, bottom = -1
        var changes = [UInt32](repeating: 0, count: pixels.count)
        shown!.withUnsafeMutableBufferPointer { old in
            pixels.withUnsafeBufferPointer { new in
                changes.withUnsafeMutableBufferPointer { out in
                    for y in 0..<height {
                        let start = y * width
                        if memcmp(old.baseAddress! + start, new.baseAddress! + start, width * 4) == 0 { continue }
                        for x in 0..<width where Self.differs(old[start + x], new[start + x]) {
                            // Only stored pixels count as shown, so slow fades cannot drift away.
                            old[start + x] = new[start + x]
                            out[start + x] = new[start + x] | Self.opaque
                            left = min(left, x)
                            right = max(right, x)
                            top = min(top, y)
                            bottom = y
                        }
                    }
                }
            }
        }
        return right < 0 ? nil : (changes, CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
    }

    private static let opaque: UInt32 = 0xFF00_0000

    /// Video compression makes still areas shimmer a little. That is not worth storing.
    @inline(__always) private static func differs(_ a: UInt32, _ b: UInt32) -> Bool {
        guard a != b else { return false }
        func far(_ shift: UInt32) -> Bool { abs(Int32(a >> shift & 0xFF) - Int32(b >> shift & 0xFF)) > 6 }
        return far(0) || far(8) || far(16)
    }
}

/// One picture taken out of a single-picture GIF.
private struct ImageBlock {
    var area: CGRect
    var colors: Data
    /// log2 of the number of colors, minus one.
    var colorBits: UInt8
    var isInterlaced: Bool
    /// Index of the clear color.
    var clear: UInt8?
    /// Minimum code size and LZW sub-blocks.
    var code: Data

    init(pixels: [UInt32], stride: Int, area: CGRect) throws {
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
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
        while at + 6 < gif.count, gif[at] == 0x21 {
            if gif[at + 1] == 0xF9, gif[at + 3] & 1 != 0 { clear = gif[at + 6] }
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
        var data = Data([0x21, 0xF9, 4, 1 << 2 | (clear == nil ? 0 : 1)] + GIFWriter.word(delay) + [clear ?? 0, 0, 0x2C])
        for value in [area.minX, area.minY, area.width, area.height] { data.append(contentsOf: GIFWriter.word(Int(value))) }
        data.append(0x80 | (isInterlaced ? 0x40 : 0) | colorBits)
        data.append(colors)
        data.append(code)
        return data
    }
}
