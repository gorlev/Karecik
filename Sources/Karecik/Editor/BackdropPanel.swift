import AppKit
import KarecikKit
import SwiftUI
import UniformTypeIdentifiers

/// Fill, spacing, and shape of the backdrop, next to its live preview on the canvas.
struct BackdropPanel: View {
    let model: EditorModel
    static let width: CGFloat = 216
    private let columns = Array(repeating: GridItem(.fixed(42), spacing: 7), count: 4)

    var body: some View {
        // Short windows scroll the panel.
        ViewThatFits(in: .vertical) {
            content
            ScrollView(showsIndicators: false) { content }
        }
        .frame(width: Self.width)
        .floatingSurface(cornerRadius: 16)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var content: some View {
        let backdrop = model.shot.backdrop
        return VStack(alignment: .leading, spacing: Theme.s4) {
            HStack {
                Text("Backdrop").font(.system(size: 13, weight: .semibold))
                Spacer()
                Toggle(isOn: Binding(get: { model.shot.backdrop != nil }, set: { model.setBackdrop($0 ? model.lastBackdrop : nil) })) { Text("Backdrop") }
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(GradientPreset.all) { preset in
                    swatch(.gradient(preset.id), Text(LocalizedName.color(preset.id.capitalized))) { Rectangle().fill(preset.gradient) }
                }
                solidSwatch
                swatch(.blurredSelf, Text("Blurred screenshot")) {
                    Rectangle().fill(.quaternary).overlay { Image(systemName: "drop.halffull").foregroundStyle(.secondary) }
                }
                imageSwatch
                swatch(.transparent, Text("Transparent")) { Checkers() }
            }
            Group {
                slider("Padding", \.padding, 0...0.3)
                slider("Corners", \.cornerRadius, 0...40)
                slider("Shadow", \.shadow, 0...1)
            }
            .disabled(backdrop == nil).opacity(backdrop == nil ? 0.4 : 1)
            HStack(spacing: 2) {
                ForEach(Backdrop.Aspect.allCases, id: \.self) { aspect in aspectButton(aspect, selected: backdrop?.aspect == aspect) }
            }
            .disabled(backdrop == nil).opacity(backdrop == nil ? 0.4 : 1)
        }
        .padding(Theme.s4)
    }

    private func set(_ change: (inout Backdrop) -> Void) {
        var next = model.shot.backdrop ?? model.lastBackdrop
        change(&next)
        model.setBackdrop(next)
    }

    // MARK: Fill

    private func tile<Fill: View>(_ label: Text, selected: Bool, action: @escaping () -> Void, @ViewBuilder fill: () -> Fill) -> some View {
        Button(action: action) {
            fill()
                .font(.system(size: 13, weight: .medium))
                .frame(width: 36, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.12)))
                .padding(3)
                .overlay { if selected { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.ember, lineWidth: 2) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).help(label).accessibilityLabel(label).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch<Fill: View>(_ fill: Backdrop.Fill, _ label: Text, @ViewBuilder content: () -> Fill) -> some View {
        tile(label, selected: model.shot.backdrop?.fill == fill, action: { set { $0.fill = fill } }, fill: content)
    }

    private var solidSwatch: some View {
        var color = RGBA(hex: 0xE9E4DC), selected = false
        if case .solid(let c)? = model.shot.backdrop?.fill { color = c; selected = true }
        return tile(Text("Solid color"), selected: selected) {
            set { $0.fill = .solid(color) }
            ColorPanel.shared.open(color) { picked in set { $0.fill = .solid(picked) } }
        } fill: {
            Rectangle().fill(color.color).overlay { Image(systemName: "eyedropper").foregroundStyle(.black.opacity(0.45)) }
        }
    }

    private var imageSwatch: some View {
        var picture: CGImage?
        if case .image(let id)? = model.shot.backdrop?.fill { picture = model.shot.assets[id] }
        return tile(Text("Your own image…"), selected: picture != nil, action: chooseImage) {
            if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill() } else {
                Rectangle().fill(.quaternary).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
        }
    }

    private func chooseImage() {
        guard let window = model.window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url, let image = Exporter.loadImage(url)?.image { model.setBackdropImage(image) }
        }
    }

    // MARK: Shape

    private func slider(_ title: LocalizedStringKey, _ path: WritableKeyPath<Backdrop, Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: Theme.s2) {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            LineSlider(value: Binding(get: { (model.shot.backdrop ?? model.lastBackdrop)[keyPath: path] }, set: { v in set { $0[keyPath: path] = v } }), range: range, width: 120)
        }
        .frame(height: 20)
        .accessibilityElement(children: .combine)
    }

    private func aspectButton(_ aspect: Backdrop.Aspect, selected: Bool) -> some View {
        let label: LocalizedStringKey = switch aspect {
        case .auto: "Auto"
        case .square: "1:1"
        case .wide16x9: "16:9"
        case .classic4x3: "4:3"
        case .portrait4x5: "4:5"
        case .story9x16: "9:16"
        }
        return Button { set { $0.aspect = aspect } } label: {
            Text(label).font(.system(size: 11, weight: selected ? .semibold : .medium).monospacedDigit()).fixedSize()
                .foregroundStyle(selected ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity).frame(height: 24)
                .background(Theme.ember.opacity(selected ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct Checkers: View {
    var body: some View {
        Canvas { ctx, size in
            for y in 0..<Int(size.height / 5 + 1) { for x in 0..<Int(size.width / 5 + 1) where (x + y) % 2 == 0 {
                ctx.fill(Path(CGRect(x: x * 5, y: y * 5, width: 5, height: 5)), with: .color(.primary.opacity(0.14)))
            } }
        }
    }
}

extension GradientPreset {
    var gradient: LinearGradient {
        let a = angle * .pi / 180, x = cos(a) / 2, y = sin(a) / 2
        return LinearGradient(colors: colors.map(\.color), startPoint: UnitPoint(x: 0.5 - x, y: 0.5 - y), endPoint: UnitPoint(x: 0.5 + x, y: 0.5 + y))
    }
}
