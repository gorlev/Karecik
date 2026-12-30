import CoreGraphics
import Foundation

/// Fast read access to the pixels of an image, converted to 8-bit sRGB.
public final class PixelBuffer: @unchecked Sendable {
    // Written once in init and only read afterwards, which makes sharing it safe.
    public let width: Int
    public let height: Int
    private let storage: UnsafeMutablePointer<UInt32>

    public init?(_ image: CGImage) {
        width = image.width; height = image.height
        let count = width * height
        guard count > 0 else { return nil }
        storage = .allocate(capacity: count)
        storage.initialize(repeating: 0, count: count)
        guard let ctx = CGContext(data: storage, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: Drawing.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setBlendMode(.copy)
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    deinit { storage.deallocate() }

    public var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    public func contains(x: Int, y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height }

    /// Color at a pixel, origin top left. Clear outside the image.
    public func color(x: Int, y: Int) -> RGBA {
        guard contains(x: x, y: y) else { return RGBA(0, 0, 0, 0) }
        return Self.color(raw(x, y))
    }

    /// Premultiplied bytes: red in the lowest eight bits, alpha in the highest.
    @inline(__always) func raw(_ x: Int, _ y: Int) -> UInt32 { storage[y * width + x] }

    static func color(_ v: UInt32) -> RGBA {
        let a = Double(v >> 24)
        guard a > 0 else { return RGBA(0, 0, 0, 0) }
        return RGBA(min(1, Double(v & 0xFF) / a), min(1, Double((v >> 8) & 0xFF) / a), min(1, Double((v >> 16) & 0xFF) / a), a / 255)
    }

    /// Whether two raw pixels differ by at most `limit` (0...255) in every channel.
    @inline(__always) static func similar(_ a: UInt32, _ b: UInt32, _ limit: Int32) -> Bool {
        if a == b { return true }
        return abs(Int32(a & 0xFF) - Int32(b & 0xFF)) <= limit
            && abs(Int32((a >> 8) & 0xFF) - Int32((b >> 8) & 0xFF)) <= limit
            && abs(Int32((a >> 16) & 0xFF) - Int32((b >> 16) & 0xFF)) <= limit
            && abs(Int32(a >> 24) - Int32(b >> 24)) <= limit
    }
}
