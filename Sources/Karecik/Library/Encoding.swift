import CoreGraphics
import Foundation
import UniformTypeIdentifiers

/// Chooses the file format for a picture.
nonisolated enum Encoding {
    static func encode(_ image: CGImage, format: AppSettings.ImageFormat, dpi: CGFloat, quality: Double) -> (data: Data, ext: String)? {
        let choice = format == .auto ? (prefersPNG(image) ? .png : .jpeg) : format
        let (type, ext): (UTType, String) = switch choice {
        case .jpeg: (.jpeg, "jpg")
        case .heic: (.heic, "heic")
        case .png, .auto: (.png, "png")
        }
        // JPEG has no transparency; without a fill it would turn black.
        let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let source = type == .jpeg && hasAlpha(image)
            ? ImageCoding.resized(image, maxSide: CGFloat(max(image.width, image.height)), background: white) ?? image
            : image
        return ImageCoding.data(source, type: type, dpi: dpi, quality: type == .png ? nil : quality).map { ($0, ext) }
    }

    static func hasAlpha(_ image: CGImage) -> Bool {
        ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
    }

    /// Interface pictures repeat exact colors from one pixel to the next, photos almost never
    /// do. Looks at short runs spread over the picture; anything see-through also needs PNG.
    static func prefersPNG(_ image: CGImage) -> Bool {
        let run = min(image.width, 256), rows = min(image.height, 48)
        guard run > 1, let ctx = ImageCoding.context(width: run, height: rows), let memory = ctx.data else { return true }
        ctx.interpolationQuality = .none
        for row in 0..<rows {
            let x = (image.width - run) * (row % 4) / 3
            let y = (image.height - 1) * row / max(rows - 1, 1)
            if let strip = image.cropping(to: CGRect(x: x, y: y, width: run, height: 1)) {
                ctx.draw(strip, in: CGRect(x: 0, y: row, width: run, height: 1))
            }
        }
        let pixels = memory.bindMemory(to: UInt32.self, capacity: ctx.bytesPerRow / 4 * rows)
        var same = 0
        for row in 0..<rows {
            let line = pixels + row * ctx.bytesPerRow / 4
            for x in 0..<run {
                // Alpha is the last byte, the top one of a little endian word.
                if line[x] >> 24 < 255 { return true }
                if x > 0, line[x] == line[x - 1] { same += 1 }
            }
        }
        return Double(same) / Double(rows * (run - 1)) > 0.4
    }
}
