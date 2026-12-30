import AppKit
import KarecikKit
import SwiftUI

/// Settings of the tool in hand or the selected objects. Only what applies is shown.
struct Inspector: View {
    let model: EditorModel
    let width: CGFloat

    static func hasContent(_ model: EditorModel) -> Bool {
        model.marquee == nil && (model.inspectedKind != nil || model.tool == .color || !model.selection.isEmpty)
    }

    var body: some View {
        // Narrow windows scroll the row instead of clipping it.
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }.frame(width: width)
        }
        .frame(height: EditorChrome.inspectorHeight)
        .floatingSurface(cornerRadius: 13)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var row: some View {
        HStack(spacing: Theme.s3) { content }
            .padding(.horizontal, Theme.s3)
            .frame(height: EditorChrome.inspectorHeight)
            .fixedSize()
    }

    @ViewBuilder private var content: some View {
        let style = model.inspectedStyle
        switch model.inspectedKind {
        case .arrow:
            colors; divider; thickness(1...40)
            Choice(\.arrow, model, [(.tapered, "arrow.up.right", "Tapered"), (.line, "arrow.right", "Line"), (.double, "arrow.left.and.right", "Double"), (.dashed, "circle.dashed", "Dashed")])
        case .line:
            colors; divider; thickness(1...40)
            Toggles(\.dashed, model, "circle.dashed", "Dashed")
        case .rectangle, .oval:
            colors; divider; thickness(1...40)
            Choice(\.fill, model, [(.none, "square", "Outline"), (.translucent, "square.lefthalf.filled", "Tinted"), (.solid, "square.fill", "Filled")])
            HStack(spacing: 0) {
                Toggles(\.dashed, model, "circle.dashed", "Dashed")
                Toggles(\.sketch, model, "scribble", "Hand-drawn")
            }
        case .freehand: colors; divider; thickness(1...60)
        case .highlighter:
            colors; divider; thickness(8...120)
            Choice(\.squareCap, model, [(true, "square.fill", "Square ends"), (false, "circle.fill", "Round ends")])
        case .text:
            colors; divider
            slider("textformat.size", "Size", \.fontSize, 12...160)
            FontPicker(model: model)
            Choice(\.textLook, model, [(.plate, "a.square.fill", "On a plate"), (.callout, "bubble.left.fill", "Callout"), (.outline, "a.square", "Outlined"), (.plain, "character", "Plain")])
        case .counter:
            colors; divider
            slider("textformat.size", "Size", \.fontSize, 14...120)
            Choice(\.counter, model, [(.numbers, "1.circle", "Numbers"), (.letters, "a.circle", "Letters"), (.roman, "i.circle", "Roman")])
        case .redact:
            Choice(\.redaction, model, [(.pixelate, "checkerboard.rectangle", "Pixelate"), (.blur, "drop.halffull", "Blur"), (.erase, "eraser", "Erase"), (.solid, "rectangle.fill", "Solid color")])
            if style.redaction == .solid { divider; colors }
            if style.redaction == .blur || style.redaction == .pixelate { slider("circle.lefthalf.filled", "Strength", \.redactionStrength, 0.05...1) }
            divider
            Button { model.hideSensitive() } label: {
                Label("Hide sensitive info", systemImage: "eye.slash").font(.system(size: 12, weight: .medium)).padding(.horizontal, 6).frame(height: 28)
            }
            .buttonStyle(PressStyle()).disabled(model.busy)
            .help(Text("Finds e-mails, cards, keys, and phone numbers and hides them"))
        case .spotlight:
            slider("circle.lefthalf.filled", "Dim", \.dim, 0.1...0.95)
            slider("viewfinder", "Corners", \.cornerRadius, 0...80)
        case .magnifier:
            colors; divider
            slider("plus.magnifyingglass", "Zoom", \.magnification, 1.25...8)
            thickness(1...24)
        case .image:
            slider("circle.lefthalf.filled", "Opacity", \.opacity, 0.05...1)
            slider("viewfinder", "Corners", \.cornerRadius, 0...80)
            Toggles(\.shadow, model, "square.on.square", "Shadow")
            divider
            Button { model.controller?.saveComparison(nil) } label: {
                Text("Before and after GIF").font(.system(size: 12, weight: .medium)).padding(.horizontal, 6).frame(height: 28)
            }
            .buttonStyle(PressStyle()).help(Text("Saves a GIF that switches between the picture without and with this image"))
        case .ruler, .guide: measuring
        case nil:
            if model.tool == .color {
                hint(Text("Click or press Tab to copy the color"))
            } else { colors }
        }
    }

    @ViewBuilder private var measuring: some View {
        colors; divider
        if model.selection.isEmpty {
            CompactSlider(symbol: "waveform.path.ecg", label: Text("Edge tolerance (+ and −)"), value: Binding(get: { model.tolerance }, set: { model.tolerance = $0 }), range: 0.01...0.6)
            HStack(spacing: 0) {
                bar("arrow.left.and.line.vertical.and.arrow.right", Text("Add vertical guide")) { model.addGuide(horizontal: false) }
                bar("arrow.up.and.line.horizontal.and.arrow.down", Text("Add horizontal guide")) { model.addGuide(horizontal: true) }
            }
            hint(Text("Click to keep, drag to measure"))
        }
    }

    private func bar(_ symbol: String, _ label: Text, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).smallIcon() }.buttonStyle(PressStyle()).help(label).accessibilityLabel(label)
    }
    private func hint(_ text: Text) -> some View { text.font(.system(size: 12)).foregroundStyle(.secondary) }
    private var divider: some View { Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 16) }
    private var colors: some View { ColorDots(model: model) }

    private func thickness(_ range: ClosedRange<CGFloat>) -> some View {
        WedgeSlider(value: binding(\.lineWidth), range: range).help(Text("Thickness (+ and −)")).accessibilityLabel(Text("Thickness"))
    }
    private func slider<V: BinaryFloatingPoint>(_ symbol: String, _ label: LocalizedStringKey, _ path: WritableKeyPath<Style, V>, _ range: ClosedRange<Double>) -> some View {
        CompactSlider(symbol: symbol, label: Text(label), value: Binding(get: { Double(model.inspectedStyle[keyPath: path]) }, set: { model.setStyle(path, V($0)) }), range: range)
    }
    private func binding<T: Equatable>(_ path: WritableKeyPath<Style, T>) -> Binding<T> {
        Binding(get: { model.inspectedStyle[keyPath: path] }, set: { model.setStyle(path, $0) })
    }
}

extension Image {
    func smallIcon(active: Bool = false) -> some View {
        font(.system(size: 13, weight: .medium))
            .foregroundStyle(active ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.primary.opacity(0.7)))
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
    }
}
