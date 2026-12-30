import CoreGraphics
import Foundation

struct RecognizedText: Sendable {
    struct Line: Sendable {
        var text: String
        /// Image pixels, origin top left.
        var rect: CGRect
        /// Rects of ranges inside the line, for redaction.
        var box: @Sendable (Range<String.Index>) -> CGRect?
    }
    var lines: [Line] = []
    var codes: [String] = []
    func string(keepLineBreaks: Bool) -> String { "" }
}

enum TextRecognizer {
    /// On-device text and QR code recognition.
    static func recognize(_ image: CGImage) async throws -> RecognizedText { RecognizedText() }
}
