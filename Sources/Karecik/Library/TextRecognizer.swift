import CoreGraphics
import Foundation
import Vision

nonisolated struct RecognizedText: Sendable {
    struct Line: Sendable {
        var text: String
        /// Image pixels, origin top left.
        var rect: CGRect
        /// Rects of ranges inside the line, for redaction.
        var box: @Sendable (Range<String.Index>) -> CGRect?
    }
    /// In reading order.
    var lines: [Line] = []
    var codes: [String] = []

    /// All text, then any codes that were found. Without line breaks, lines are joined into
    /// running text and words split by a hyphen are put back together.
    func string(keepLineBreaks: Bool) -> String {
        var text = ""
        var previous: Line?
        for line in lines {
            if let previous {
                if ReadingOrder.sameRow(previous.rect, line.rect) {
                    text += " "
                } else if keepLineBreaks {
                    text += "\n"
                } else if text.hasSuffix("-"), text.dropLast().last?.isLetter == true, line.text.first?.isLowercase == true {
                    text.removeLast()
                } else {
                    text += " "
                }
            }
            text += line.text
            previous = line
        }
        return ([text] + codes).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

enum TextRecognizer {
    /// On-device text and QR code recognition.
    static func recognize(_ image: CGImage) async throws -> RecognizedText {
        try await recognize(image, languages: AppSettings.shared.ocrLanguages)
    }

    /// An empty language list lets the system detect the language.
    static func recognize(_ image: CGImage, languages: [String]) async throws -> RecognizedText {
        try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try read(image, languages: languages) }) }
        }
    }

    /// Vision blocks its thread while its own tasks run. On a thread that Swift tasks share,
    /// a few reads at once would leave none for those tasks, and nothing would ever finish.
    nonisolated private static let queue = DispatchQueue(label: "karecik.text", qos: .userInitiated)

    nonisolated private static func read(_ image: CGImage, languages: [String]) throws -> RecognizedText {
        var lines: [RecognizedText.Line] = []
        var codes: [String] = []
        for tile in Tiles.split(width: image.width, height: image.height) {
            guard let part = tile.rect.height == CGFloat(image.height) ? image : image.cropping(to: tile.rect) else { continue }

            let text: VNRecognizeTextRequest
            do {
                text = try perform(.accurate, on: part, languages: languages)
            } catch {
                // The accurate model can fail to load, for example while macOS rebuilds its cache.
                // The fast one needs no such model and still reads most text.
                text = try perform(.fast, on: part, languages: languages)
            }
            let barcodes = VNDetectBarcodesRequest()
            try VNImageRequestHandler(cgImage: part).perform([barcodes])

            for observation in text.results ?? [] {
                guard let candidate = observation.topCandidates(1).first else { continue }
                let rect = pixels(observation.boundingBox, in: tile.rect)
                // Lines in an overlap belong to the tile whose core holds their middle.
                guard tile.core.contains(rect.midY) else { continue }
                let found = Candidate(text: candidate, tile: tile.rect)
                lines.append(.init(text: candidate.string, rect: rect, box: { found.box($0) }))
            }
            for code in barcodes.results ?? [] {
                if let value = code.payloadStringValue, !codes.contains(value) { codes.append(value) }
            }
        }
        return RecognizedText(lines: ReadingOrder.sorted(lines, rect: \.rect), codes: codes)
    }

    nonisolated private static func perform(_ level: VNRequestTextRecognitionLevel, on image: CGImage,
                                            languages: [String]) throws -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = true
        // The fast level knows fewer languages.
        let known = level == .fast ? try request.supportedRecognitionLanguages() : languages
        let wanted = languages.filter(known.contains)
        if wanted.isEmpty { request.automaticallyDetectsLanguage = true } else { request.recognitionLanguages = wanted }
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request
    }

    /// Vision's normalized, bottom-left rectangle as image pixels from the top left.
    nonisolated private static func pixels(_ box: CGRect, in tile: CGRect) -> CGRect {
        CGRect(x: tile.minX + box.minX * tile.width, y: tile.minY + (1 - box.maxY) * tile.height,
               width: box.width * tile.width, height: box.height * tile.height)
    }

    /// Keeps Vision's candidate alive for later range lookups. It is only read after creation.
    private nonisolated struct Candidate: @unchecked Sendable {
        let text: VNRecognizedText
        let tile: CGRect
        func box(_ range: Range<String.Index>) -> CGRect? {
            (try? text.boundingBox(for: range)).map { TextRecognizer.pixels($0.boundingBox, in: tile) }
        }
    }
}
