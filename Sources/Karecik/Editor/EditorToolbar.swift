import AppKit
import KarecikKit
import SwiftUI

/// The one floating bar: tools in groups, then what to do with the finished picture.
struct EditorToolbar: View {
    let model: EditorModel
    let width: CGFloat
    @Namespace private var pill

    private static let button: CGFloat = 30, divider: CGFloat = 13

    var body: some View {
        let hidden = hiddenTools
        HStack(spacing: 0) {
            ForEach(Array(Tool.groups.enumerated()), id: \.offset) { i, group in
                let shown = group.filter { !hidden.contains($0) }
                if !shown.isEmpty {
                    if i > 0 { separator }
                    ForEach(shown) { ToolButton(tool: $0, model: model, pill: pill) }
                }
            }
            MoreMenu(model: model, hidden: Tool.allCases.filter(hidden.contains), pill: pill)
            separator
            action("pin", Text("Pin to screen (⌥⌘P)")) { model.controller?.pinPicture(nil) }
            if AppSettings.shared.uploadKind != .off {
                action("icloud.and.arrow.up", Text("Upload and copy link (⌘⇧U)")) { model.controller?.uploadPicture(nil) }
            }
            action("square.and.arrow.down", Text("Save (⌘S)")) { model.controller?.saveDocument(nil) }
            DragOutHandle(model: model)
                .frame(width: 34, height: 24)
                .padding(.leading, 3).padding(.trailing, 7)
                .help(Text("Drag the finished picture into any app"))
            Button { model.controller?.copyPicture() } label: {
                Text("Copy").font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 13).frame(height: 30)
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                    .background(Color.primary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).help(Text("Copy the picture (⌘C)"))
        }
        .padding(.horizontal, 7)
        .frame(height: EditorChrome.barHeight)
        .floatingSurface(cornerRadius: 15)
        .fixedSize()
    }

    private var separator: some View {
        Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 18).padding(.horizontal, 6)
    }

    private func action(_ symbol: String, _ label: Text, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).barIcon() }
            .buttonStyle(PressStyle()).help(label).accessibilityLabel(label)
    }

    /// Tools that do not fit and move into the menu.
    private var hiddenTools: Set<Tool> {
        let upload = AppSettings.shared.uploadKind != .off
        let fixed = 14 + Self.button * (upload ? 4 : 3) + 44 + 62 + Self.divider
        var hidden: Set<Tool> = []
        for tool in [nil] + Tool.overflowOrder.map(Optional.some) {
            if let tool { hidden.insert(tool) }
            let groups = Tool.groups.map { $0.filter { !hidden.contains($0) }.count }.filter { $0 > 0 }
            let needed = fixed + CGFloat(groups.reduce(0, +)) * Self.button + CGFloat(groups.count - 1) * Self.divider
            if needed <= width { break }
        }
        return hidden
    }
}

private struct ToolButton: View {
    let tool: Tool
    let model: EditorModel
    let pill: Namespace.ID

    var body: some View {
        let active = model.tool == tool
        Button { model.choose(tool) } label: {
            Image(systemName: tool.symbol).barIcon(active: active)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.ember)
                            .matchedGeometryEffect(id: "tool", in: pill)
                    }
                }
        }
        .buttonStyle(PressStyle())
        .help(Text("\(tool.title) (\(tool.key))"))
        .accessibilityLabel(Text(tool.title))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Tools that did not fit, and changes to the picture itself.
private struct MoreMenu: View {
    let model: EditorModel
    let hidden: [Tool]
    let pill: Namespace.ID

    var body: some View {
        let current = hidden.contains(model.tool) ? model.tool : nil
        Menu {
            if !hidden.isEmpty {
                ForEach(hidden) { tool in
                    Button { model.choose(tool) } label: { Label(tool.title, systemImage: tool.symbol) }
                }
                Divider()
            }
            Button { model.copyText() } label: { Label("Copy Text", systemImage: "text.viewfinder") }
            Button { model.hideSensitive() } label: { Label("Hide Sensitive Info", systemImage: "eye.slash") }
            Divider()
            Button { model.controller?.resizePicture(nil) } label: { Label("Resize…", systemImage: "arrow.up.left.and.arrow.down.right") }
            Button { model.rotate() } label: { Label("Rotate Right", systemImage: "rotate.right") }
            Button { model.flip(horizontal: true) } label: { Label("Flip Horizontal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
            Button { model.trimBorders() } label: { Label("Trim Borders", systemImage: "scissors") }
            Divider()
            Button { model.controller?.addImage(nil) } label: { Label("Add Image…", systemImage: "photo.badge.plus") }
            Button { model.controller?.addCaptureBelow(nil) } label: { Label("Add Capture Below", systemImage: "rectangle.badge.plus") }
            Divider()
            Button { model.controller?.printDocument(nil) } label: { Label("Print…", systemImage: "printer") }
        } label: {
            Image(systemName: current?.symbol ?? "ellipsis").barIcon(active: current != nil)
                .background {
                    if current != nil {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.ember).matchedGeometryEffect(id: "tool", in: pill)
                    }
                }
        }
        .menuStyle(.button).buttonStyle(PressStyle()).menuIndicator(.hidden)
        .fixedSize()
        .help(Text("More"))
        .accessibilityLabel(Text("More"))
    }
}

extension Image {
    func barIcon(active: Bool = false) -> some View {
        font(.system(size: 14, weight: .medium))
            .foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.82)))
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
    }
}

/// Plain button that gives a little under the pointer.
struct PressStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.primary.opacity(hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(Theme.snap, value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}
