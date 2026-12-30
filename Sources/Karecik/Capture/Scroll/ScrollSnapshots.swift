import SwiftUI

enum ScrollSnapshots {
    static var all: [Snapshot] {
        [
            panel("choose") { _ in },
            panel("access") { $0.phase = .needsAccess },
            panel("start", height: 400) { set($0, rows: 24) },
            panel("auto", height: 400) { set($0, rows: 90); $0.isAuto = true },
            panel("fast", height: 400) { set($0, rows: 60); $0.isTooFast = true },
            panel("nothing") { $0.phase = .nothingMoved },
        ]
    }

    private static func panel(_ name: String, height: CGFloat = 240, _ change: @escaping (ScrollPanelModel) -> Void) -> Snapshot {
        let model = ScrollPanelModel()
        change(model)
        return Snapshot("scroll-\(name)", size: CGSize(width: 280, height: height)) {
            PanelStage { ScrollPanel(model: model) }
        }
    }

    private static func set(_ model: ScrollPanelModel, rows: Int) {
        model.phase = .scrolling
        model.preview = page(rows: rows)
        model.height = rows * 132
    }

    /// The end of a long article, small.
    private static func page(rows: Int) -> CGImage? {
        let size = CGSize(width: 264, height: min(520, rows * 12))
        let view = VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<rows, id: \.self) { row in
                if row % 11 == 3 {
                    RoundedRectangle(cornerRadius: 4).fill([Color.orange, .teal, .indigo][row / 11 % 3].opacity(0.75)).frame(height: 54)
                } else {
                    Capsule().fill(.black.opacity(row % 11 == 0 ? 0.75 : 0.28))
                        .frame(width: CGFloat(row % 11 == 0 ? 120 : 232 - row * 37 % 90), height: row % 11 == 0 ? 9 : 5)
                }
            }
        }
        .padding(16)
        .frame(width: size.width, height: size.height, alignment: .bottomLeading)
        .background(.white)
        return ImageRenderer(content: view).cgImage
    }
}
