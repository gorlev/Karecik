import Foundation
import KarecikKit
import Testing
@testable import Karecik

@MainActor
struct PrivacyTests {
    @Test func redactedTextIsNotRead() async throws {
        var shot = SampleShot.make()
        shot.annotations = []
        let area = CGRect(x: 700, y: 880, width: 760, height: 120)
        func text() async throws -> String {
            let image = try #require(await shot.legible(in: area))
            #expect(image.width == Int(area.width))
            return try await TextRecognizer.recognize(image, languages: ["en-US"]).string(keepLineBreaks: true)
        }
        #expect(try await text().contains("@"))
        shot.annotations = [Annotation(kind: .redact, rect: area)]
        #expect(try await !text().contains("@"))
    }

    @Test func onlyOldTemporaryFilesAreRemoved() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("karecik-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? files.removeItem(at: root) }
        let old = ["Karecik/a", "karecik-recording-b", "unrelated"], new = ["Karecik/c", "karecik-recording-d"]
        for name in old + new { try files.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true) }
        for name in old {
            try files.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400 * 5)], ofItemAtPath: root.appendingPathComponent(name).path)
        }
        TemporaryFiles.remove(in: root, before: Date(timeIntervalSinceNow: -86400))
        let left = (old + new).filter { files.fileExists(atPath: root.appendingPathComponent($0).path) }
        #expect(left == ["unrelated"] + new)
    }
}
