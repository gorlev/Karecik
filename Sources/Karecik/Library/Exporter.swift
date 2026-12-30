import AppKit
import KarecikKit

/// Pictures in and out: clipboard, files, printing, upload.
enum Exporter {
    static func clipboardImage() -> CGImage? { nil }
    static func loadImage(_ url: URL) -> (image: CGImage, scale: CGFloat)? { nil }
    static func copy(_ shot: Shot) {}
    /// Encoded with the user's format. `ext` is the file extension.
    static func encode(_ shot: Shot) -> (data: Data, ext: String)? { nil }
    /// Saves into the user's folder. Shows no UI.
    @discardableResult static func save(_ shot: Shot, appName: String? = nil, windowTitle: String? = nil) -> URL? { nil }
    static func saveAs(_ shot: Shot, from window: NSWindow?) {}
    /// Temporary file for drag and drop and sharing.
    static func temporaryFile(_ shot: Shot) -> URL? { nil }
    static func print(_ shot: Shot, from window: NSWindow?) {}
    /// Uploads to the user's own storage and copies the link.
    static func upload(_ shot: Shot) async throws -> URL { throw CancellationError() }
    /// Two-frame before and after GIF.
    static func saveComparisonGIF(before: CGImage, after: CGImage, from window: NSWindow?) {}
}
