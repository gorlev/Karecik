import AppKit
import KarecikKit

/// Working with the objects on top of the picture.
extension EditorModel {
    static let objectType = NSPasteboard.PasteboardType("io.github.gorlev.karecik.objects")

    private struct Clip: Codable {
        var annotations: [Annotation]
        var assets: [UUID: Data]
    }

    func annotation(_ id: UUID) -> Annotation? { shot.annotations.first { $0.id == id } }

    /// Topmost object under a base-pixel point.
    func object(at p: CGPoint, tolerance: CGFloat) -> Annotation? {
        // Spotlights and hidden areas sit below everything else, whatever their order.
        let low: Set<Annotation.Kind> = [.redact, .spotlight]
        let all = shot.annotations.filter { AnnotationGeometry.hitTest($0, at: p, tolerance: tolerance) }
        return all.last { !low.contains($0.kind) } ?? all.last
    }

    func replace(_ annotations: [Annotation]) {
        live { shot in
            for a in annotations { if let i = shot.annotations.firstIndex(where: { $0.id == a.id }) { shot.annotations[i] = a } }
        }
    }

    func deleteSelection() {
        let ids = selection
        guard !ids.isEmpty else { return }
        edit(String(localized: "Delete")) { $0.annotations.removeAll { ids.contains($0.id) } }
        selection = []
    }

    func duplicateSelection() {
        insert(selected, offset: CGVector(dx: 32 * unit, dy: 32 * unit), name: String(localized: "Duplicate"))
    }

    /// Adds copies with fresh identities and selects them.
    func insert(_ annotations: [Annotation], offset: CGVector, name: String) {
        guard !annotations.isEmpty else { return }
        let copies = Self.copies(annotations, offset: offset)
        edit(name) { $0.annotations += copies }
        selection = Set(copies.map(\.id))
    }

    static func copies(_ annotations: [Annotation], offset: CGVector) -> [Annotation] {
        annotations.map { var a = AnnotationGeometry.moved($0, by: offset); a.id = UUID(); return a }
    }

    func nudgeSelection(by d: CGVector) {
        let ids = selection
        edit(String(localized: "Move"), key: "nudge") { shot in
            for i in shot.annotations.indices where ids.contains(shot.annotations[i].id) {
                shot.annotations[i] = AnnotationGeometry.moved(shot.annotations[i], by: d)
            }
        }
    }

    enum Order { case front, forward, backward, back }

    func reorder(_ order: Order) {
        let ids = selection
        guard !ids.isEmpty else { return }
        edit(String(localized: "Arrange")) { shot in
            var list = shot.annotations
            let chosen = list.filter { ids.contains($0.id) }, rest = list.filter { !ids.contains($0.id) }
            switch order {
            case .front: list = rest + chosen
            case .back: list = chosen + rest
            case .forward:
                for i in list.indices.dropLast().reversed() where ids.contains(list[i].id) && !ids.contains(list[i + 1].id) { list.swapAt(i, i + 1) }
            case .backward:
                for i in list.indices.dropFirst() where ids.contains(list[i].id) && !ids.contains(list[i - 1].id) { list.swapAt(i, i - 1) }
            }
            shot.annotations = list
        }
    }

    func selectNext(backward: Bool) {
        let ids = shot.annotations.map(\.id)
        guard !ids.isEmpty else { return }
        let current = ids.firstIndex { selection.contains($0) }
        let next = current.map { ($0 + (backward ? ids.count - 1 : 1)) % ids.count } ?? (backward ? ids.count - 1 : 0)
        setMarquee(nil)
        selection = [ids[next]]
    }

    func selectAll() {
        if shot.annotations.isEmpty { tool = .select; setMarquee(shot.frame) } else {
            tool = .select
            setMarquee(nil)
            selection = Set(shot.annotations.map(\.id))
        }
    }

    // MARK: Clipboard

    func copySelection() {
        let clip = Clip(annotations: selected, assets: Dictionary(uniqueKeysWithValues: selected.compactMap { a in
            guard let id = a.assetID, let image = shot.assets[id], let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
            return (id, data)
        }))
        guard let data = try? JSONEncoder().encode(clip) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(data, forType: Self.objectType)
        let text = selected.filter { $0.kind == .text }.map(\.text).joined(separator: "\n")
        if !text.isEmpty { board.setString(text, forType: .string) }
    }

    /// Objects first, then a picture, then plain text as a text object.
    func paste() {
        let board = NSPasteboard.general
        if let data = board.data(forType: Self.objectType), let clip = try? JSONDecoder().decode(Clip.self, from: data) {
            let images = clip.assets.compactMapValues { NSBitmapImageRep(data: $0)?.cgImage }
            let copies = Self.copies(clip.annotations, offset: CGVector(dx: 32 * unit, dy: 32 * unit))
            edit(String(localized: "Paste")) { $0.assets.merge(images) { old, _ in old }; $0.annotations += copies }
            selection = Set(copies.map(\.id))
        } else if let image = Exporter.clipboardImage() {
            addOverlay(image)
        } else if let text = board.string(forType: .string), !text.isEmpty {
            var a = make(.text, rect: CGRect(origin: canvas?.visibleCenter ?? shot.frame.origin, size: .zero))
            a.text = text
            edit(String(localized: "Paste")) { $0.annotations.append(a) }
            selection = [a.id]
        }
    }

    /// Places a picture on top, centered, no larger than the screenshot.
    func addOverlay(_ image: CGImage) {
        let frame = shot.frame, w = CGFloat(image.width), h = CGFloat(image.height)
        let fit = min(1, frame.width / w, frame.height / h)
        let size = CGSize(width: (w * fit).rounded(), height: (h * fit).rounded())
        var a = Annotation(kind: .image, rect: CGRect(x: (frame.midX - size.width / 2).rounded(), y: (frame.midY - size.height / 2).rounded(), width: size.width, height: size.height))
        a.style.shadow = false
        let id = UUID()
        a.assetID = id
        edit(String(localized: "Add Image")) { $0.assets[id] = image; $0.annotations.append(a) }
        tool = .select
        setMarquee(nil)
        selection = [a.id]
    }
}
