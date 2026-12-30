import AppKit
import KarecikKit
import SwiftUI

/// The palette, and any other color through the system panel.
struct ColorDots: View {
    let model: EditorModel
    var body: some View {
        let current = model.inspectedStyle.color
        HStack(spacing: 0) {
            ForEach(Array(RGBA.palette.enumerated()), id: \.offset) { i, color in
                Button { model.setStyle(\.color, color) } label: { dot(AnyShapeStyle(color.color), selected: color == current, light: color == RGBA.palette[7]) }
                    .buttonStyle(.plain).help(Text("Color \(i + 1) (\(i + 1))")).accessibilityLabel(Text("Color \(i + 1)"))
                    .accessibilityAddTraits(color == current ? .isSelected : [])
            }
            let custom = !RGBA.palette.contains(current)
            Button { ColorPanel.shared.open(current) { model.setStyle(\.color, $0) } } label: {
                dot(custom ? AnyShapeStyle(current.color) : AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)), selected: custom)
            }
            .buttonStyle(.plain).help(Text("Other color…")).accessibilityLabel(Text("Other color"))
        }
    }

    private func dot(_ fill: AnyShapeStyle, selected: Bool, light: Bool = false) -> some View {
        Circle().fill(fill)
            .overlay(Circle().strokeBorder(.primary.opacity(light ? 0.25 : 0.1), lineWidth: 1))
            .frame(width: selected ? 14 : 16, height: selected ? 14 : 16)
            .padding(selected ? 3 : 2)
            .overlay { if selected { Circle().strokeBorder(.primary.opacity(0.75), lineWidth: 1.5) } }
            .frame(width: 23, height: 28)
            .contentShape(Rectangle())
            .animation(Theme.snap, value: selected)
    }
}

/// Bridges the shared color panel to a closure.
final class ColorPanel: NSObject {
    static let shared = ColorPanel()
    private var change: ((RGBA) -> Void)?

    func open(_ color: RGBA, change: @escaping (RGBA) -> Void) {
        self.change = nil
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = color.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(picked))
        self.change = change
        panel.orderFront(nil)
    }
    /// The change belongs to an editor, which must not stay in memory for it.
    func close() {
        change = nil
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
    }

    @objc private func picked(_ panel: NSColorPanel) {
        guard let c = panel.color.usingColorSpace(.sRGB) else { return }
        change?(RGBA(c.redComponent, c.greenComponent, c.blueComponent))
    }
}

/// A track that swells from thin to thick: it shows what it sets.
struct WedgeSlider: View {
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    private let width: CGFloat = 84

    var body: some View {
        // Square root scale: fine steps where lines are thin.
        let t = sqrt(max(0, min(1, (value - range.lowerBound) / (range.upperBound - range.lowerBound))))
        ZStack(alignment: .leading) {
            Wedge().fill(.primary.opacity(0.14))
            Wedge().fill(Theme.ember).mask(alignment: .leading) { Rectangle().frame(width: width * t) }
            Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                .frame(width: 14, height: 14).offset(x: (width - 14) * t)
        }
        .frame(width: width, height: 28)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            let t = max(0, min(1, (drag.location.x - 7) / (width - 14)))
            value = (range.lowerBound + (range.upperBound - range.lowerBound) * t * t).rounded()
        })
        .accessibilityElement().accessibilityValue(Text("\(Int(value))"))
        .accessibilityAdjustableAction { value = min(range.upperBound, max(range.lowerBound, value + ($0 == .increment ? 1 : -1))) }
    }

    private struct Wedge: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: 1, y: r.midY - 0.75))
                p.addLine(to: CGPoint(x: r.maxX - 5, y: r.midY - 5))
                p.addArc(center: CGPoint(x: r.maxX - 5, y: r.midY), radius: 5, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                p.addLine(to: CGPoint(x: 1, y: r.midY + 0.75))
                p.closeSubpath()
            }
        }
    }
}

/// Icon and slider for one value of the inspector.
struct CompactSlider: View {
    let symbol: String
    let label: Text
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            LineSlider(value: $value, range: range, width: 72)
        }
        .help(label).accessibilityElement(children: .combine).accessibilityLabel(label)
    }
}

struct LineSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let width: CGFloat

    var body: some View {
        let t = max(0, min(1, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
        ZStack(alignment: .leading) {
            Capsule().fill(.primary.opacity(0.14)).frame(height: 4)
            Capsule().fill(Theme.ember).frame(width: 7 + (width - 14) * t, height: 4)
            Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5).frame(width: 14, height: 14).offset(x: (width - 14) * t)
        }
        .frame(width: width, height: 28)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            let t = max(0, min(1, (drag.location.x - 7) / (width - 14)))
            value = range.lowerBound + (range.upperBound - range.lowerBound) * t
        })
        .accessibilityElement().accessibilityValue(Text("\(Int(t * 100))%"))
        .accessibilityAdjustableAction {
            let step = (range.upperBound - range.lowerBound) / 20
            value = min(range.upperBound, max(range.lowerBound, value + ($0 == .increment ? step : -step)))
        }
    }
}

/// A few icons, one chosen.
struct Choice<T: Hashable>: View {
    let model: EditorModel
    let path: WritableKeyPath<Style, T>
    let options: [(T, String, LocalizedStringKey)]
    @Namespace private var pill

    init(_ path: WritableKeyPath<Style, T>, _ model: EditorModel, _ options: [(T, String, LocalizedStringKey)]) {
        self.path = path; self.model = model; self.options = options
    }

    var body: some View {
        let current = model.inspectedStyle[keyPath: path]
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, symbol, label in
                Button { model.setStyle(path, value) } label: {
                    Image(systemName: symbol).smallIcon(active: value == current)
                        .background {
                            if value == current { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.ember.opacity(0.14)).matchedGeometryEffect(id: "choice", in: pill) }
                        }
                }
                .buttonStyle(.plain).help(Text(label)).accessibilityLabel(Text(label))
                .accessibilityAddTraits(value == current ? .isSelected : [])
            }
        }
        .animation(Theme.snap, value: current)
    }
}

/// One switch as an icon.
struct Toggles: View {
    let model: EditorModel
    let path: WritableKeyPath<Style, Bool>
    let symbol: String
    let label: LocalizedStringKey

    init(_ path: WritableKeyPath<Style, Bool>, _ model: EditorModel, _ symbol: String, _ label: LocalizedStringKey) {
        self.path = path; self.model = model; self.symbol = symbol; self.label = label
    }

    var body: some View {
        let on = model.inspectedStyle[keyPath: path]
        Button { model.setStyle(path, !on) } label: {
            Image(systemName: symbol).smallIcon(active: on)
                .background(Theme.ember.opacity(on ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain).help(Text(label)).accessibilityLabel(Text(label)).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// "Aa" in each of the four faces.
struct FontPicker: View {
    let model: EditorModel
    var body: some View {
        let current = model.inspectedStyle.font
        HStack(spacing: 0) {
            ForEach(Style.Font.allCases, id: \.self) { font in
                Button { model.setStyle(\.font, font) } label: {
                    Text(verbatim: "Aa").font(face(font)).foregroundStyle(font == current ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.primary.opacity(0.7)))
                        .frame(width: 30, height: 28)
                        .background(Theme.ember.opacity(font == current ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(Text(name(font))).accessibilityLabel(Text(name(font)))
                .accessibilityAddTraits(font == current ? .isSelected : [])
            }
        }
    }
    private func face(_ font: Style.Font) -> Font {
        var style = Style()
        style.font = font
        style.fontSize = 13
        return Font(TextLayout.font(style))
    }
    private func name(_ font: Style.Font) -> LocalizedStringKey {
        switch font {
        case .sans: "Sans"
        case .serif: "Serif"
        case .mono: "Mono"
        case .hand: "Handwritten"
        }
    }
}
