import CoreGraphics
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
}
