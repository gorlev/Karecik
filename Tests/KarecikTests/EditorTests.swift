import CoreGraphics
import Foundation
import KarecikKit
import Testing
@testable import Karecik

@MainActor
struct EditorTests {
    @Test func sensitiveAreasCoverMailsAndCardsOnly() async throws {
        let shot = SampleShot.make()
        let text = try await TextRecognizer.recognize(shot.base, languages: ["en-US"])
        let areas = EditorModel.sensitiveAreas(in: text, frame: shot.frame)
        // Middles of the two e-mail addresses and the two card numbers in the sample.
        for point in [CGPoint(x: 893, y: 903), CGPoint(x: 893, y: 981), CGPoint(x: 1349, y: 903), CGPoint(x: 1349, y: 981)] {
            #expect(areas.contains { $0.contains(point) }, "nothing covers \(point): \(areas)")
        }
        #expect(areas.count == 4)
        #expect(areas.allSatisfy { $0.height < 60 && $0.width < 340 })
    }

    @Test func undoDuringADragKeepsTheHistory() {
        let model = EditorModel(shot: SampleShot.make(), styles: ToolStyles(store: UserDefaults(suiteName: "editor-tests")!))
        let start = model.shot.annotations.count
        model.edit("Add") { $0.annotations.append(Annotation(kind: .arrow, points: [.zero, CGPoint(x: 9, y: 9)])) }
        model.begin()
        model.undo()
        model.cancel()
        #expect(model.shot.annotations.count == start + 1)
        model.undo()
        #expect(model.shot.annotations.count == start)
        model.redo()
        #expect(model.shot.annotations.count == start + 1)
    }
}
