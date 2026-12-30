import AppKit
import KarecikKit
import SwiftUI

/// Where the floating bars are, so the pointer reaches the canvas everywhere else.
final class ChromeRegions {
    fileprivate(set) var frames: [String: CGRect] = [:]
    func contains(_ p: CGPoint) -> Bool { frames.values.contains { $0.contains(p) } }
}

/// Holds the bars above the canvas and lets events through between them.
final class ChromeHost: NSHostingView<AnyView> {
    private let regions: ChromeRegions
    init(model: EditorModel, regions: ChromeRegions) {
        self.regions = regions
        super.init(rootView: AnyView(EditorChrome(model: model, regions: regions)))
        safeAreaRegions = []
        sizingOptions = []
    }
    @available(*, unavailable) required init(rootView: AnyView) { fatalError() }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? {
        regions.contains(convert(point, from: superview)) ? super.hitTest(point) : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

private struct RegionReporter: ViewModifier {
    let name: String
    let regions: ChromeRegions
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("chrome")) } action: { regions.frames[name] = $0 }
            .onDisappear { regions.frames[name] = nil }
    }
}

extension View {
    func region(_ name: String, _ regions: ChromeRegions) -> some View { modifier(RegionReporter(name: name, regions: regions)) }
}

/// All floating controls of an editor window.
struct EditorChrome: View {
    let model: EditorModel
    let regions: ChromeRegions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let topInset: CGFloat = 38, barHeight: CGFloat = 44, inspectorHeight: CGFloat = 40, margin: CGFloat = 12
    static var bottomInset: CGFloat { margin + barHeight + 6 + inspectorHeight + margin }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                topStrip.frame(maxHeight: .infinity, alignment: .top)
                HStack {
                    Spacer()
                    if model.tool == .backdrop {
                        BackdropPanel(model: model)
                            .region("backdrop", regions)
                            .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.trailing, Self.margin)
                .padding(.top, Self.topInset).padding(.bottom, Self.margin + Self.barHeight + 8)

                if let frame = model.marqueeFrame, !model.isDragging, model.marquee != nil {
                    MarqueeBar(model: model)
                        .region("marquee", regions)
                        .fixedSize()
                        .position(barPosition(for: frame, in: geometry.size))
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                }
                VStack(spacing: 6) {
                    Spacer()
                    if Inspector.hasContent(model) {
                        Inspector(model: model, width: geometry.size.width - Self.margin * 2)
                            .region("inspector", regions)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.94, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 8)))
                    }
                    EditorToolbar(model: model, width: geometry.size.width - Self.margin * 2)
                        .region("bar", regions)
                }
                .padding(.bottom, Self.margin)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .animation(reduceMotion ? nil : Theme.snap, value: model.tool)
            .animation(reduceMotion ? nil : Theme.snap, value: model.inspectedKind)
            .animation(reduceMotion ? nil : Theme.snap, value: model.isDragging)
            .animation(reduceMotion ? nil : Theme.snap, value: model.marquee == nil)
        }
        .coordinateSpace(name: "chrome")
        .tint(Theme.ember)
        .ignoresSafeArea()
    }

    private var topStrip: some View {
        ZStack {
            Text(sizeText)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("Picture size \(sizeText)"))
            HStack(spacing: 8) {
                Spacer()
                if model.busy { ProgressView().controlSize(.small).scaleEffect(0.8).accessibilityLabel(Text("Working")) }
                ZoomControl(model: model).region("zoom", regions)
            }
            .padding(.trailing, 10)
        }
        // As tall as the title bar, so it lines up with the window buttons.
        .frame(height: 28)
        // Keeps the text readable when a zoomed picture slides below it.
        .background(Color(nsColor: CanvasView.surface).opacity(0.93))
    }

    /// Size of the exported picture in points, or pixels when the user measures in pixels.
    private var sizeText: String {
        let size = ShotRenderer.sceneSize(model.shot), s = AppSettings.shared.measureInPixels ? 1 : model.shot.scale
        return "\(Int((size.width / s).rounded())) × \(Int((size.height / s).rounded()))"
    }

    /// Below the marquee, above it, or inside it, wherever there is room.
    private func barPosition(for frame: CGRect, in size: CGSize) -> CGPoint {
        let half = MarqueeBar.width / 2 + 8
        let x = min(max(frame.midX, half), max(half, size.width - half))
        let floor = size.height - Self.margin - Self.barHeight - 8
        let below = frame.maxY + 26, above = frame.minY - 62
        let y = below + 20 < floor ? below : above > Self.topInset + 16 ? above : min(frame.maxY, floor) - 28
        return CGPoint(x: x, y: y)
    }
}

/// Percentage with a menu, minus and plus around it.
private struct ZoomControl: View {
    let model: EditorModel
    var body: some View {
        HStack(spacing: 0) {
            step("minus", Text("Zoom out (⌘−)")) { model.canvas?.zoomStep(up: false) }
            Menu {
                Button("Fit") { model.canvas?.fit() }
                Divider()
                ForEach([50, 100, 200, 400, 800], id: \.self) { percent in
                    Button("\(percent)%") { model.canvas?.zoom(toFactor: CGFloat(percent) / 100) }
                }
            } label: {
                Text("\(model.percent)%").font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .frame(width: 44)
            .help(Text("Zoom"))
            step("plus", Text("Zoom in (⌘+)")) { model.canvas?.zoomStep(up: true) }
        }
        .frame(height: 20)
        .background(.primary.opacity(0.05), in: Capsule())
    }
    private func step(_ symbol: String, _ label: Text, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(width: 22, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}
