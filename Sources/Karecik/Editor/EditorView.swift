import AppKit
import KarecikKit

/// Canvas with the floating controls above it: the whole content of an editor window.
final class EditorView: NSView {
    let canvas: CanvasView
    private let chrome: ChromeHost
    private let model: EditorModel

    init(model: EditorModel) {
        self.model = model
        let regions = ChromeRegions()
        canvas = CanvasView(model: model)
        chrome = ChromeHost(model: model, regions: regions)
        super.init(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        canvas.isCovered = { [regions] in regions.contains($0) }
        for view in [canvas, chrome] as [NSView] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
        canvas.setInsets(insets, animated: false)
        canvas.onToolChange = { [weak self] in self.map { $0.canvas.setInsets($0.insets, animated: true) } }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        canvas.setInsets(insets, animated: false)
    }

    private var insets: Viewport.Insets {
        var insets = Self.insets
        // Small windows let the panel cover the picture rather than squeeze it.
        if model.tool == .backdrop, bounds.width > 760 { insets.right = BackdropPanel.width + EditorChrome.margin * 2 }
        return insets
    }

    static let insets = Viewport.Insets(top: EditorChrome.topInset, left: 20, bottom: EditorChrome.bottomInset, right: 20)
}
