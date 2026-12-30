import AppKit
import KarecikKit

/// Reading the picture: measuring, colors, text.
extension EditorModel {
    /// Pixels of the current base, decoded once and in the background.
    func pixelBuffer() async -> PixelBuffer? {
        let base = shot.base
        if let cached = pixelCache, cached.base === base { return cached.buffer }
        let buffer = await Task.detached(priority: .userInitiated) { PixelBuffer(base) }.value
        if let buffer, shot.base === base { pixelCache = (base, buffer) }
        return buffer
    }

    // MARK: Area

    func scheduleAreaInfo() {
        areaTask?.cancel()
        guard let area = marquee else { return }
        areaTask = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let buffer = await pixelBuffer() else { return }
            let info = await Task.detached { () -> AreaInfo? in
                guard let average = ImageOps.averageColor(buffer, in: area) else { return nil }
                let pair = ImageOps.textColors(buffer, in: area)
                return AreaInfo(average: average, background: pair?.background, text: pair?.text)
            }.value
            guard !Task.isCancelled, marquee == area else { return }
            areaInfo = info
            canvas?.overlayChanged()
        }
    }

    // MARK: Ruler

    func makeRuler(from a: CGPoint, to b: CGPoint) -> Annotation {
        var ruler = make(.ruler, points: [a, b])
        ruler.text = AppSettings.shared.measureInPixels ? "px" : ""
        return ruler
    }

    // MARK: Text

    /// Copies the text inside the marquee, or of the whole visible picture.
    func copyText() {
        guard !busy else { return }
        busy = true
        let shot = shot, area = marquee
        Task {
            defer { busy = false }
            guard let image = await shot.legible(in: area), let result = try? await TextRecognizer.recognize(image) else {
                Toast.show(String(localized: "Could not read the text"), symbol: "exclamationmark.triangle"); return
            }
            let text = result.string(keepLineBreaks: AppSettings.shared.ocrKeepLineBreaks)
            guard !text.isEmpty else { Toast.show(String(localized: "No text found"), symbol: "text.viewfinder"); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            Toast.show(String(localized: "Text copied"), detail: text, symbol: "text.viewfinder")
        }
    }

    /// Where e-mails, card numbers, keys, and the like stand, with a little room around them.
    static func sensitiveAreas(in text: RecognizedText, frame: CGRect) -> [CGRect] {
        let boxes: [CGRect] = text.lines.flatMap { line in
            SensitivePatterns.matches(in: line.text).compactMap { line.box($0.range) }
        }
        return boxes.map { box in
            let room = CGSize(width: box.height * 0.15, height: box.height * 0.12)
            return box.insetBy(dx: -room.width, dy: -room.height).integral.intersection(frame)
        }
    }

    /// Finds e-mails, card numbers, keys, and the like, and covers them one after another.
    func hideSensitive() {
        guard !busy else { return }
        busy = true
        let base = shot.base, frame = shot.frame
        Task {
            defer { busy = false }
            guard let result = try? await TextRecognizer.recognize(base) else {
                Toast.show(String(localized: "Could not read the text"), symbol: "exclamationmark.triangle"); return
            }
            guard shot.base === base else { return }
            let rects = Self.sensitiveAreas(in: result, frame: frame)
            // Running it twice must not stack covers.
            let covered = shot.annotations.filter { $0.kind == .redact }.map(\.rect)
            let fresh = rects.filter { r in !r.isEmpty && !covered.contains { $0.contains(r.insetBy(dx: 2, dy: 2)) } }
            guard !fresh.isEmpty else {
                Toast.show(String(localized: "Nothing sensitive found"), symbol: "checkmark.shield"); return
            }
            setMarquee(nil)
            let covers = fresh.map { make(.redact, rect: $0) }
            let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            // The first change is an undo step of its own; the rest joins it.
            for cover in covers {
                edit(String(localized: "Hide Sensitive Info"), key: "sensitive") { $0.annotations.append(cover) }
                if !calm { try? await Task.sleep(for: .milliseconds(60)) }
            }
            Toast.show(covers.count == 1 ? String(localized: "1 item hidden") : String(localized: "\(covers.count) items hidden"), symbol: "eye.slash")
        }
    }
}

extension Shot {
    /// The visible picture for reading text: without decoration, but with everything hidden that was redacted.
    nonisolated func legible(in area: CGRect? = nil) async -> CGImage? {
        var plain = self
        plain.annotations.removeAll { $0.kind != .redact }
        plain.backdrop = nil
        if let area { plain.crop = area }
        return await Task.detached { [plain] in ShotRenderer.export(plain) }.value
    }
}

extension AppSettings.ColorFormat {
    /// The color written the way the user wants it.
    func notation(_ c: RGBA) -> String {
        switch self {
        case .hex: ColorFormat.hex(c)
        case .hexBare: ColorFormat.bareHex(c)
        case .rgb: ColorFormat.rgbValues(c)
        case .cssRGB: ColorFormat.rgb(c)
        case .hsl: ColorFormat.hsl(c)
        case .oklch: ColorFormat.oklch(c)
        case .swiftUI: ColorFormat.swiftUI(c)
        }
    }
}

extension CanvasView {
    /// Reads the pixels under the pointer for the ruler and color tools.
    func refreshProbe() {
        guard model.tool == .ruler || model.tool == .color, !model.isDragging, let p = pointer, model.shot.frame.contains(p) else {
            if model.probe != nil { model.probe = nil }
            return
        }
        guard let cache = model.pixelCache, cache.base === model.shot.base else {
            Task { if await model.pixelBuffer() != nil { refreshProbe() } }
            return
        }
        if model.tool == .color {
            model.probe = .color(at: p, cache.buffer.color(x: Int(p.x), y: Int(p.y)))
        } else if let edges = Measure.edges(from: p, in: cache.buffer, tolerance: model.tolerance) {
            let r = edges.rect.intersection(model.shot.frame)
            model.probe = .distances(at: p, horizontal: r.minX...r.maxX, vertical: r.minY...r.maxY)
        }
    }

    func copyProbedColor() {
        guard case .color(_, let color) = model.probe else { return }
        let text = AppSettings.shared.colorFormat.notation(color)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        Toast.show(text, detail: String(localized: "Color copied"), color: color.nsColor)
    }

    /// Keeps the measured lines. Shift keeps only the horizontal one, Option only the vertical one.
    func imprintProbe(flags: NSEvent.ModifierFlags) {
        guard case .distances(let p, let h, let v) = model.probe else { return }
        let x = p.x.rounded(.down) + 0.5, y = p.y.rounded(.down) + 0.5
        var rulers: [Annotation] = []
        if !flags.contains(.option) { rulers.append(model.makeRuler(from: CGPoint(x: h.lowerBound, y: y), to: CGPoint(x: h.upperBound, y: y))) }
        if !flags.contains(.shift) { rulers.append(model.makeRuler(from: CGPoint(x: x, y: v.lowerBound), to: CGPoint(x: x, y: v.upperBound))) }
        model.edit(String(localized: "Measure")) { $0.annotations += rulers }
    }

    /// Selects the evenly colored object under a point: a card, a button, a photo.
    func selectObjectArea(at p: CGPoint) {
        guard !model.busy else { return }
        model.busy = true
        Task {
            defer { model.busy = false }
            guard let buffer = await model.pixelBuffer() else { return }
            let rect = await Task.detached { Measure.objectRect(at: p, in: buffer) }.value
            if let rect, model.tool == .select { model.setMarquee(rect) }
        }
    }
}
