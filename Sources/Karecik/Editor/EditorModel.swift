import AppKit
import KarecikKit
import Observation

/// State of one editor window. The canvas draws it, the toolbar changes it.
@Observable
final class EditorModel {
    private(set) var shot: Shot { didSet { canvas?.shotChanged(from: oldValue); if !isGesture { onEdit?() } } }

    var tool: Tool = .select {
        didSet {
            guard tool != oldValue else { return }
            if tool != .select { setMarquee(nil) }
            if tool.kind.map({ kind in !selected.allSatisfy { $0.kind == kind } }) ?? (tool != .select) { selection = [] }
            probe = nil
            canvas?.toolChanged()
        }
    }
    var selection: Set<UUID> = [] { didSet { if selection != oldValue { canvas?.overlayChanged() } } }

    /// Area selection in whole base pixels.
    private(set) var marquee: CGRect?
    /// Average color and text contrast inside the marquee, filled in shortly after it settles.
    var areaInfo: AreaInfo?
    /// What the ruler or color tool sees under the cursor.
    var probe: Probe? { didSet { canvas?.overlayChanged() } }
    /// How different (0...1) two neighboring pixels must be to count as an edge.
    var tolerance = 0.08 { didSet { canvas?.refreshProbe() } }
    /// Text object being typed into.
    var editingText: UUID?
    /// A pointer drag is running: floating bars step back.
    var isDragging = false
    /// Shown zoom, 100 means one point per point.
    var percent = 100
    var busy = false
    /// The marquee in canvas coordinates, for placing its bar.
    var marqueeFrame: CGRect?
    @ObservationIgnored var styles: ToolStyles
    /// Bumped when a tool's remembered style changes, so the inspector redraws.
    private(set) var styleVersion = 0

    @ObservationIgnored weak var canvas: CanvasView?
    @ObservationIgnored weak var controller: EditorWindowController?
    var window: NSWindow? { controller?.window }
    /// Called after every committed change.
    @ObservationIgnored var onEdit: (() -> Void)?
    @ObservationIgnored var areaTask: Task<Void, Never>?
    @ObservationIgnored var pixelCache: (base: CGImage, buffer: PixelBuffer)?
    /// Comes back when the backdrop is switched on again.
    @ObservationIgnored var lastBackdrop = Backdrop()
    @ObservationIgnored private var history = History<Shot>()
    @ObservationIgnored private var gestureStart: Shot?
    private var historyVersion = 0
    private var isGesture: Bool { gestureStart != nil }

    init(shot: Shot, styles: ToolStyles) {
        self.shot = shot
        self.styles = styles
        if let backdrop = shot.backdrop { lastBackdrop = backdrop }
    }

    /// Whether number keys and the palette apply.
    var usesColor: Bool { inspectedKind.map { ![.redact, .spotlight, .image].contains($0) || inspectedStyle.redaction == .solid && $0 == .redact } ?? !selection.isEmpty }

    /// Sizes in `Style` are stored for a Retina picture. Multiply by this for the current one.
    var unit: CGFloat { max(0.5, shot.scale / 2) }

    // MARK: Changes and undo

    /// One undoable change. Quick repeats with the same key become one step.
    func edit(_ name: String, key: String? = nil, _ change: (inout Shot) -> Void) {
        guard gestureStart == nil else { live(change); return }
        var next = shot
        change(&next)
        history.record(shot, name: name, key: key)
        historyVersion += 1
        shot = next
    }

    /// Starts a drag or text entry: `live` changes show at once, `commit` makes them one undo step.
    func begin() { if gestureStart == nil { gestureStart = shot } }

    func live(_ change: (inout Shot) -> Void) {
        var next = shot
        change(&next)
        shot = next
    }

    func commit(_ name: String) {
        guard let start = gestureStart else { return }
        gestureStart = nil
        guard start.annotations != shot.annotations || start.crop != shot.crop || start.backdrop != shot.backdrop || start.base !== shot.base else { return }
        history.record(start, name: name)
        historyVersion += 1
        onEdit?()
    }

    func cancel() {
        guard let start = gestureStart else { return }
        shot = start
        gestureStart = nil
        pruneSelection()
    }

    var undoName: String? { _ = historyVersion; return history.undoName }
    var redoName: String? { _ = historyVersion; return history.redoName }

    // Not during a drag: the step would leave the history without being shown.
    func undo() { if !isGesture { restore(history.undo(from: shot)) } }
    func redo() { if !isGesture { restore(history.redo(from: shot)) } }

    private func restore(_ value: Shot?) {
        guard let value else { return }
        historyVersion += 1
        shot = value
        setMarquee(nil)
        pruneSelection()
    }

    private func pruneSelection() { selection.formIntersection(shot.annotations.map(\.id)) }

    // MARK: Marquee

    func setMarquee(_ rect: CGRect?) {
        let next = rect.flatMap { Marquee.pixels($0, in: shot.frame) }
        guard next != marquee else { return }
        marquee = next
        areaInfo = nil
        if next != nil { selection = [] }
        canvas?.overlayChanged()
        scheduleAreaInfo()
    }

    // MARK: Style

    var selected: [Annotation] { shot.annotations.filter { selection.contains($0.id) } }

    /// The kind the inspector describes: the selection's when it is uniform, else the tool's.
    var inspectedKind: Annotation.Kind? {
        let kinds = Set(selected.map(\.kind))
        return kinds.count == 1 ? kinds.first : kinds.isEmpty ? tool.kind : nil
    }

    /// Style in Retina units, from the first selected object or the current tool.
    var inspectedStyle: Style {
        _ = styleVersion
        return selected.first?.style.scaled(by: 1 / unit) ?? styles[tool]
    }

    func setStyle<T: Equatable>(_ path: WritableKeyPath<Style, T>, _ value: T) {
        for tool in Set(selected.compactMap { Tool.drawing($0.kind) }).union(selection.isEmpty ? [tool] : []) {
            var style = styles[tool]
            style[keyPath: path] = value
            styles[tool] = style
        }
        styleVersion += 1
        let ids = selection, unit = unit
        guard !ids.isEmpty else { return }
        edit(String(localized: "Change Style"), key: "style\(path.hashValue)") { shot in
            for i in shot.annotations.indices where ids.contains(shot.annotations[i].id) {
                var style = shot.annotations[i].style.scaled(by: 1 / unit)
                style[keyPath: path] = value
                shot.annotations[i].style = style.scaled(by: unit)
            }
        }
        canvas?.styleChanged()
    }

    /// A new object with the tool's remembered style, sized for this picture.
    func make(_ kind: Annotation.Kind, rect: CGRect = .zero, points: [CGPoint] = []) -> Annotation {
        var a = Annotation(kind: kind, rect: rect, points: points, style: styles[Tool.drawing(kind) ?? tool].scaled(by: unit))
        a.style.seed = .random(in: 1...UInt64(UInt32.max))
        if kind == .counter { a.number = (shot.annotations.filter { $0.kind == .counter }.map(\.number).max() ?? 0) + 1 }
        return a
    }
}

/// Facts about the pixels in the marquee.
struct AreaInfo: Equatable {
    var average: RGBA
    /// Most common color and the color that stands out from it most.
    var background: RGBA?
    var text: RGBA?
}

/// Live readout of the ruler and color tools at one pixel.
enum Probe: Equatable {
    /// Free space around the cursor: left/right and top/bottom ends in base pixels.
    case distances(at: CGPoint, horizontal: ClosedRange<CGFloat>, vertical: ClosedRange<CGFloat>)
    case color(at: CGPoint, RGBA)
}
