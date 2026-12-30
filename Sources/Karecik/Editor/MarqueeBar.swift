import KarecikKit
import SwiftUI

/// What to do with the selected area.
struct MarqueeBar: View {
    let model: EditorModel
    static let width: CGFloat = 268

    var body: some View {
        HStack(spacing: 0) {
            Button { model.cropToMarquee() } label: {
                Label("Crop", systemImage: "crop").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).frame(height: 28)
                    .foregroundStyle(.white).background(Theme.ember, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).help(Text("Crop (Return)")).padding(.trailing, 4)
            item("doc.on.doc", "Copy area (⌘C)") { model.copyMarquee() }
            item("text.viewfinder", "Copy text") { model.copyText() }
            item("checkerboard.rectangle", "Hide") { model.hideMarquee() }
            item("eraser", "Erase (Delete)") { model.eraseMarquee() }
            item("arrow.down.and.line.horizontal.and.arrow.up", "Remove these rows") { model.cutOut(rows: true) }
            item("arrow.right.and.line.vertical.and.arrow.left", "Remove these columns") { model.cutOut(rows: false) }
            item("arrow.up.left.and.down.right.magnifyingglass", "Zoom to area") { if let area = model.marquee { model.canvas?.zoom(to: area) } }
        }
        .padding(5)
        .floatingSurface(cornerRadius: 12)
    }

    private func item(_ symbol: String, _ label: LocalizedStringKey, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).smallIcon() }
            .buttonStyle(PressStyle()).help(Text(label)).accessibilityLabel(Text(label))
    }
}
