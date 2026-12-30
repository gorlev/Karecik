import SwiftUI

/// What was recorded, and what to do with it.
struct ResultCard: View {
    @Bindable var model: ResultCardModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let trim = model.trim { TrimView(model: trim, onCancel: model.endTrim, onSave: model.saveTrim) } else { summary }
        }
        .padding(Theme.s3)
        .animation(reduceMotion ? nil : Theme.snap, value: model.trim == nil)
        .onHover { model.isHovered = $0 }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Theme.s3) {
            thumbnail
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.file.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(Text(verbatim: model.file.path))
                Text(verbatim: model.details)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: Theme.s1) {
                Button(action: model.reveal) { Text("Show in Finder") }
                    .buttonStyle(PanelButtonStyle())
                Button(action: model.beginTrim) { Text("Trim") }
                    .buttonStyle(PanelButtonStyle())
                    .disabled(!model.canTrim)
                    .help(Text("Cut the start and end"))
                Spacer()
                Button(action: model.delete) { Image(systemName: "trash") }
                    .buttonStyle(PanelIconStyle())
                    .help(Text("Move to Trash"))
                    .accessibilityLabel(Text("Move to Trash"))
            }
        }
        .frame(width: 264)
    }

    private var thumbnail: some View {
        ZStack {
            Color.black.opacity(0.85)
            if let poster = model.poster {
                Image(decorative: poster, scale: 2).resizable().aspectRatio(contentMode: .fit)
            }
        }
        .frame(width: 264, height: 148)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Label { Text("Copied to the clipboard") } icon: { Image(systemName: "checkmark") }
                .hud()
                .padding(Theme.s2)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: model.close) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Theme.ink.opacity(0.8), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help(Text("Close (Esc)"))
            .accessibilityLabel(Text("Close"))
            .padding(6)
        }
        .onDrag { NSItemProvider(contentsOf: model.file) ?? NSItemProvider() }
        .onTapGesture(count: 2, perform: model.open)
        .help(Text("Drag to any app, double-click to open"))
        .accessibilityLabel(Text("Recording preview"))
    }
}
