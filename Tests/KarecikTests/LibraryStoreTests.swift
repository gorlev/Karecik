import CoreGraphics
import Foundation
import KarecikKit
import Testing
@testable import Karecik

private func picture(_ width: Int = 120, _ height: Int = 80) -> CGImage {
    SampleArt.image(.chart, width: width, height: height)
}

@MainActor private func temporaryRoot() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("karecik-tests-\(UUID().uuidString)", isDirectory: true)
}

@MainActor private func store(_ root: URL, days: Int = 30) -> LibraryStore {
    LibraryStore(root: root, days: { days }, read: { _ in "Invoice 2041" })
}

private func capture(_ date: Date = Date(), app: String = "Safari") -> Capture {
    Capture(image: picture(), scale: 2, appName: app, windowTitle: "Start", date: date)
}

@MainActor @Suite struct LibraryStoreTests {
    @Test func addedCapturesComeBackNewestFirstWithTextAndThumbnail() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = store(root)
        let old = try #require(first.add(capture(Date(timeIntervalSinceNow: -60), app: "Notes")))
        let new = try #require(first.add(capture()))
        // Readable before anything reached the disk.
        #expect(first.shot(for: new)?.base.width == 120)
        await first.settle()

        let second = store(root)
        #expect(second.items.map(\.id) == [new.id, old.id])
        #expect(second.items.first?.text == "Invoice 2041")
        #expect(second.thumbnail(for: second.items[0]) != nil)
        #expect(second.shot(for: second.items[0])?.scale == 2)
    }

    @Test func editsAreSavedWithAnnotationsAndAssets() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = store(root)
        let item = try #require(first.add(capture()))
        await first.settle()

        var shot = try #require(first.shot(for: item))
        var note = Annotation(kind: .arrow, points: [.zero, CGPoint(x: 30, y: 20)])
        note.assetID = UUID()
        shot.annotations = [note]
        shot.assets[note.assetID!] = picture(10, 10)
        shot.crop = CGRect(x: 0, y: 0, width: 60, height: 40)
        first.update(item, with: shot)
        await first.settle()

        let second = store(root)
        let back = try #require(second.shot(for: second.items[0]))
        #expect(back.annotations == [note])
        #expect(back.crop == shot.crop)
        #expect(back.assets[note.assetID!]?.width == 10)
        #expect(second.items[0].width == 60)
        #expect(second.items[0].edited != nil)
    }

    @Test func editsOfADeletedItemAreRefused() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = store(root)
        let item = try #require(library.add(capture()))
        let shot = try #require(library.shot(for: item))
        #expect(library.update(item, with: shot))
        library.delete(item)
        #expect(!library.update(item, with: shot))
        #expect(!library.contains(item))
        await library.settle()
    }

    @Test func picturesDoNotStayInMemory() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = store(root)
        weak var base: CGImage?
        try await {
            var shot = capture().shot
            shot.annotations = [Annotation(kind: .redact, rect: CGRect(x: 10, y: 10, width: 40, height: 20)),
                                Annotation(kind: .highlighter, points: [.zero, CGPoint(x: 30, y: 20)])]
            let item = try #require(library.add(Capture(image: shot.base, scale: 2)))
            library.update(item, with: shot)
            base = shot.base
            await library.settle()
        }()
        // The last write lets go of the picture just after it reports back.
        for _ in 0..<50 where base != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(base == nil)
    }

    @Test func finishedWritesCanBeReadBack() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = LibraryStore(root: root, days: { 30 }, read: { _ in try? await Task.sleep(for: .seconds(60)); return nil })
        let item = try #require(library.add(capture()))
        var shot = try #require(library.shot(for: item))
        shot.annotations = [Annotation(kind: .arrow, points: [.zero, CGPoint(x: 30, y: 20)])]
        library.update(item, with: shot)
        // Quitting does not wait for text recognition.
        await library.finishWriting()
        let again = store(root)
        #expect(again.shot(for: again.items[0])?.annotations.count == 1)
    }

    @Test func damagedItemsAreSkipped() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = store(root)
        let good = try #require(first.add(capture()))
        let bad = try #require(first.add(capture()))
        await first.settle()
        try Data("{".utf8).write(to: root.appendingPathComponent("\(bad.id)/meta.json"))
        try Data("{".utf8).write(to: root.appendingPathComponent("\(good.id)/shot.json"))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("junk"), withIntermediateDirectories: true)

        let second = store(root)
        #expect(second.items.map(\.id) == [good.id])
        // A damaged document still gives the picture.
        #expect(second.shot(for: second.items[0])?.base.width == 120)
    }

    @Test func pruneKeepsStarredAndRecent() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = store(root, days: 7)
        let week = Date(timeIntervalSinceNow: -8 * 86400)
        let old = try #require(library.add(capture(week)))
        let starred = try #require(library.add(capture(week)))
        let recent = try #require(library.add(capture()))
        library.setPinned(true, ids: [starred.id])
        library.prune()
        await library.settle()
        #expect(library.items.map(\.id) == [recent.id, starred.id])
        #expect(!FileManager.default.fileExists(atPath: library.folder(for: old).path))
        #expect(store(root).items.last?.pinned == true)
    }

    @Test func deleteAllCanKeepStarred() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = store(root)
        let plain = try #require(library.add(capture()))
        let starred = try #require(library.add(capture()))
        library.setPinned(true, ids: [starred.id])
        library.deleteAll(keepStarred: true)
        await library.settle()
        #expect(library.items.map(\.id) == [starred.id])
        #expect(!FileManager.default.fileExists(atPath: library.folder(for: plain).path))
        library.deleteAll(keepStarred: false)
        await library.settle()
        #expect(store(root).items.isEmpty)
    }

    @Test func deletingBeforeTheWriteFinishedLeavesNothing() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = store(root)
        let item = try #require(library.add(capture()))
        library.delete(item)
        await library.settle()
        #expect(library.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: library.folder(for: item).path))
    }
}
