import Foundation
import Testing
@testable import KarecikKit

@Test func annotationSurvivesCoding() throws {
    var a = Annotation(kind: .arrow, points: [.zero, CGPoint(x: 10, y: 5)])
    a.bend = 4
    let back = try JSONDecoder().decode(Annotation.self, from: JSONEncoder().encode(a))
    #expect(back == a)
}
