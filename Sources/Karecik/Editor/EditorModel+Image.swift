import AppKit
import KarecikKit

/// Changes to the picture itself. Pixel work runs in the background.
extension EditorModel {
    /// Computes new pixels away from the main actor, then applies them as one undoable change.
    private func changePixels(_ name: String, _ work: @escaping @Sendable (Shot) -> Shot?, then done: (() -> Void)? = nil) {
        guard !busy else { return }
        busy = true
        let before = shot
        Task {
            let after = await Task.detached(priority: .userInitiated) { work(before) }.value
            busy = false
            guard let after, shot.base === before.base else { return }
            edit(name) { shot in
                // Objects added meanwhile are kept as they are.
                let new = shot.annotations.filter { a in !before.annotations.contains { $0.id == a.id } }
                shot.base = after.base; shot.crop = after.crop; shot.annotations = after.annotations + new
                shot.assets.merge(after.assets) { old, _ in old }
            }
            setMarquee(nil)
            done?()
        }
    }

    // MARK: Crop

    func cropToMarquee() {
        guard let marquee else { return }
        edit(String(localized: "Crop")) { $0.crop = marquee == $0.baseRect ? nil : marquee }
        setMarquee(nil)
    }

    func resetCrop() {
        guard shot.crop != nil else { return }
        edit(String(localized: "Reset Crop")) { $0.crop = nil }
        setMarquee(nil)
    }

    /// Hides evenly colored borders. The pixels stay, like with any crop.
    func trimBorders() {
        changePixels(String(localized: "Trim Borders")) { shot in
            guard let image = ImageOps.crop(shot.base, to: shot.frame), let inner = ImageOps.autoCrop(image) else { return nil }
            var next = shot
            next.crop = inner.offsetBy(dx: shot.frame.minX, dy: shot.frame.minY)
            return next
        }
    }

    func fitMarqueeToContent() {
        guard let area = marquee else { return }
        Task {
            guard let buffer = await pixelBuffer(), marquee == area else { return }
            setMarquee(await Task.detached { Measure.snapRect(around: area, in: buffer) }.value)
        }
    }

    // MARK: Marquee content

    func eraseMarquee() {
        guard let area = marquee else { return }
        changePixels(String(localized: "Erase")) { shot in
            guard let image = ImageOps.erase(shot.base, area) else { return nil }
            var next = shot
            next.base = image
            return next
        }
    }

    func hideMarquee() {
        guard let area = marquee else { return }
        let a = make(.redact, rect: area)
        edit(String(localized: "Hide")) { $0.annotations.append(a) }
        setMarquee(nil)
        selection = [a.id]
    }

    func copyMarquee() {
        guard let marquee else { return }
        var part = shot
        part.crop = marquee
        Exporter.copy(part)
        Toast.show(String(localized: "Area copied"), symbol: "checkmark")
        setMarquee(nil)
    }

    /// Removes the marquee's rows or columns across the whole picture and closes the gap.
    func cutOut(rows: Bool) {
        guard let area = marquee else { return }
        changePixels(rows ? String(localized: "Remove Rows") : String(localized: "Remove Columns")) { shot in
            let strip: ImageOps.Strip = rows ? .rows(Int(area.minY)..<Int(area.maxY)) : .columns(Int(area.minX)..<Int(area.maxX))
            guard let image = ImageOps.cutOut(shot.base, strip) else { return nil }
            var next = shot
            next.base = image
            let start = rows ? area.minY : area.minX, end = rows ? area.maxY : area.maxX, length = rows ? area.height : area.width
            if var crop = shot.crop {
                if rows { crop.size.height -= length } else { crop.size.width -= length }
                next.crop = crop
            }
            next.annotations = shot.annotations.compactMap { a in
                let b = AnnotationGeometry.bounds(a)
                // What lay on the removed part goes with it.
                if (rows ? b.minY : b.minX) >= start, (rows ? b.maxY : b.maxX) <= end { return nil }
                guard (rows ? b.midY : b.midX) >= end else { return a }
                return AnnotationGeometry.moved(a, by: rows ? CGVector(dx: 0, dy: -length) : CGVector(dx: -length, dy: 0))
            }
            return next
        }
    }

    // MARK: Whole picture

    func rotate(clockwise: Bool = true) {
        remap(String(localized: "Rotate"), by: { ImageOps.rotation(of: $0, clockwise: clockwise) }) { ImageOps.rotate($0, clockwise: clockwise) }
    }

    func flip(horizontal: Bool) {
        remap(String(localized: "Flip"), by: { ImageOps.flipping($0, horizontal: horizontal) }, overlays: { ImageOps.flip($0, horizontal: horizontal) }) { ImageOps.flip($0, horizontal: horizontal) }
    }

    /// `size` is that of the visible picture, in pixels. Hidden, cropped parts scale along.
    func resize(to size: CGSize) {
        let x = size.width / shot.frame.width, y = size.height / shot.frame.height
        remap(String(localized: "Resize"), by: { _ in CGAffineTransform(scaleX: x, y: y) }) {
            ImageOps.resize($0, to: CGSize(width: max(1, (CGFloat($0.width) * x).rounded()), height: max(1, (CGFloat($0.height) * y).rounded())))
        }
    }

    private func remap(_ name: String, by transform: @escaping @Sendable (CGSize) -> CGAffineTransform, overlays: (@Sendable (CGImage) -> CGImage?)? = nil,
                       _ pixels: @escaping @Sendable (CGImage) -> CGImage?) {
        changePixels(name, { shot in
            guard let image = pixels(shot.base) else { return nil }
            let t = transform(shot.baseRect.size)
            var next = shot
            next.base = image
            next.crop = shot.crop?.applying(t).integral.intersection(next.baseRect)
            next.annotations = shot.annotations.map { AnnotationGeometry.transformed($0, by: t) }
            // Mirroring moves an overlay's frame; its own pixels have to be mirrored as well.
            if let overlays {
                for i in next.annotations.indices {
                    guard let id = next.annotations[i].assetID, let image = shot.assets[id].flatMap(overlays) else { continue }
                    let mirrored = UUID()
                    next.assets[mirrored] = image
                    next.annotations[i].assetID = mirrored
                }
            }
            return next
        }, then: { [weak self] in self?.canvas?.fit() })
    }

    /// Joins another picture to one side. A crop becomes permanent first, or its hidden part
    /// would show up between the two.
    func append(_ addition: CGImage, edge: ImageOps.Edge) {
        changePixels(String(localized: "Add Capture"), { shot in
            guard let visible = ImageOps.crop(shot.base, to: shot.frame), let joined = ImageOps.append(addition, to: visible, edge: edge) else { return nil }
            var next = shot
            let d = CGVector(dx: joined.origin.x - shot.frame.minX, dy: joined.origin.y - shot.frame.minY)
            next.base = joined.image
            next.crop = nil
            next.annotations = shot.annotations.map { AnnotationGeometry.moved($0, by: d) }
            return next
        }, then: { [weak self] in self?.canvas?.fit() })
    }

    // MARK: Backdrop

    func choose(_ next: Tool) {
        guard next == .backdrop else { tool = next; return }
        // The key works as a switch, and shows a backdrop at once.
        if tool == .backdrop { tool = .select; return }
        tool = .backdrop
        if shot.backdrop == nil { setBackdrop(lastBackdrop) }
    }

    func setBackdrop(_ backdrop: Backdrop?) {
        guard backdrop != shot.backdrop else { return }
        if let backdrop { lastBackdrop = backdrop }
        edit(String(localized: "Backdrop"), key: "backdrop") { $0.backdrop = backdrop }
    }

    func setBackdropImage(_ image: CGImage) {
        let id = UUID()
        var backdrop = shot.backdrop ?? Backdrop()
        backdrop.fill = .image(id)
        edit(String(localized: "Backdrop")) { $0.assets[id] = image; $0.backdrop = backdrop }
    }

    func addGuide(horizontal: Bool) {
        let c = canvas?.visibleCenter ?? CGPoint(x: shot.frame.midX, y: shot.frame.midY)
        let size = horizontal ? CGSize(width: shot.frame.width, height: 0) : CGSize(width: 0, height: shot.frame.height)
        let a = make(.guide, rect: CGRect(origin: .zero, size: size), points: [CGPoint(x: c.x.rounded(), y: c.y.rounded())])
        edit(String(localized: "Add Guide")) { $0.annotations.append(a) }
        tool = .select
        selection = [a.id]
    }
}
