import AppKit
import KarecikKit

extension EditorController {
    static var snapshots: [Snapshot] {
        let large = CGSize(width: 1180, height: 790)
        return [
            shot("editor-annotated", large) { model in annotate(model); model.tool = .arrow },
            shot("editor-text", large) { model in
                annotate(model)
                model.selection = Set(model.shot.annotations.filter { $0.kind == .text }.map(\.id))
            },
            shot("editor-marquee", large) { model in model.setMarquee(CGRect(x: 420, y: 56, width: 560, height: 110)) },
            shot("editor-backdrop", large) { model in annotate(model); model.choose(.backdrop) },
            shot("editor-small", CGSize(width: 640, height: 420)) { model in annotate(model); model.tool = .rectangle },
            shot("editor-measure", large) { model in
                model.tool = .ruler
                Task {
                    guard await model.pixelBuffer() != nil, let canvas = model.canvas else { return }
                    canvas.pointer = CGPoint(x: 1450, y: 268)
                    canvas.refreshProbe()
                }
            },
            shot("editor-color", large) { model in
                model.tool = .color
                Task {
                    guard await model.pixelBuffer() != nil, let canvas = model.canvas else { return }
                    canvas.pointer = CGPoint(x: 1913, y: 102)
                    canvas.refreshProbe()
                }
            },
            shot("editor-zoomed", large) { model in
                annotate(model)
                model.canvas?.zoom(toFactor: 9, at: CGPoint(x: 330, y: 170), animated: false)
            },
            Snapshot("editor-resize", size: CGSize(width: 300, height: 210)) { ResizeSheet(original: CGSize(width: 2160, height: 1320), scale: 2) { _ in } },
        ]
    }

    private static func shot(_ name: String, _ size: CGSize, _ prepare: @escaping (EditorModel) -> Void) -> Snapshot {
        Snapshot(name, size: size, view: {
            let model = EditorModel(shot: SampleShot.make(), styles: ToolStyles(store: nil))
            let view = EditorView(model: model)
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutSubtreeIfNeeded()
            prepare(model)
            return view
        })
    }

    private static func annotate(_ model: EditorModel) {
        var list: [Annotation] = []
        func add(_ kind: Annotation.Kind, rect: CGRect = .zero, points: [CGPoint] = [], _ change: (inout Annotation) -> Void = { _ in }) {
            var a = model.make(kind, rect: rect, points: points)
            a.style.seed = 7
            change(&a)
            list.append(a)
        }
        add(.redact, rect: CGRect(x: 740, y: 880, width: 300, height: 40))
        add(.redact, rect: CGRect(x: 1194, y: 958, width: 300, height: 40)) { $0.style.redaction = .blur }
        add(.highlighter, points: [CGPoint(x: 446, y: 135), CGPoint(x: 930, y: 135)])
        add(.rectangle, rect: CGRect(x: 1548, y: 176, width: 563, height: 190)) { $0.style.color = RGBA.palette[4]; $0.style.cornerRadius = 24 }
        add(.arrow, points: [CGPoint(x: 1240, y: 560), CGPoint(x: 1450, y: 700)]) { $0.bend = -50; $0.style.lineWidth = 12 }
        add(.text, rect: CGRect(x: 900, y: 500, width: 0, height: 0)) { $0.text = "Best week so far"; $0.style.fontSize = 40 }
        add(.counter, rect: CGRect(x: 434, y: 194, width: 0, height: 0))
        add(.counter, rect: CGRect(x: 998, y: 194, width: 0, height: 0)) { $0.number = 2 }
        model.edit("Sample") { $0.annotations = list }
    }
}
