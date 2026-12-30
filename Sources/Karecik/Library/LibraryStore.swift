import AppKit
import KarecikKit
import Observation

nonisolated struct LibraryItem: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var appName: String?
    var windowTitle: String?
    var width = 0
    var height = 0
    var scale: CGFloat = 2
    /// Recognized text, for search. Filled in the background.
    var text: String?
    var pinned = false
    /// Set when saved edits change the picture, so thumbnails reload.
    var edited: Date?
}

/// Past captures with editable annotations, in Application Support. Newest first.
@Observable
final class LibraryStore {
    typealias Reader = @Sendable (CGImage) async -> String?

    static let shared = LibraryStore(
        root: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Karecik/Library", isDirectory: true))

    private(set) var items: [LibraryItem] = []

    @ObservationIgnored private let disk: LibraryDisk
    @ObservationIgnored private let days: () -> Int
    @ObservationIgnored private let read: Reader
    /// Serial, so writes and deletes of one item happen in the order they were asked for.
    @ObservationIgnored private let queue = DispatchQueue(label: "karecik.library", qos: .utility)
    /// Shots not on disk yet.
    @ObservationIgnored private var pending: [UUID: Shot] = [:]
    @ObservationIgnored private var revisions: [UUID: Int] = [:]
    /// The base picture each item has on disk, to skip rewriting unchanged pixels. Weak: full-size
    /// pictures must not stay in memory for as long as the app runs.
    @ObservationIgnored private var savedBases: [UUID: WeakImage] = [:]
    private struct WeakImage { weak var image: CGImage? }
    @ObservationIgnored private var readers: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private let thumbnails = NSCache<NSUUID, NSImage>()
    @ObservationIgnored private var indexing = false

    init(root: URL, days: @escaping () -> Int = { AppSettings.shared.libraryDays }, read: @escaping Reader = { await LibraryStore.readText($0) }) {
        disk = LibraryDisk(root: root)
        self.days = days
        self.read = read
        thumbnails.countLimit = 300
        thumbnails.totalCostLimit = 128 << 20
        items = disk.items()
    }

    nonisolated static func readText(_ image: CGImage) async -> String? {
        guard let result = try? await TextRecognizer.recognize(image) else { return nil }
        return result.string(keepLineBreaks: true)
    }

    @discardableResult func add(_ capture: Capture) -> LibraryItem? {
        let item = LibraryItem(date: capture.date, appName: capture.appName, windowTitle: capture.windowTitle,
                               width: capture.image.width, height: capture.image.height, scale: capture.scale)
        let shot = capture.shot
        items.insert(item, at: items.firstIndex { $0.date <= item.date } ?? items.endIndex)
        pending[item.id] = shot
        let disk = disk
        write({ try disk.create(item, shot: shot) }) { store, saved in
            guard saved else {
                store.remove([item.id])
                Toast.show(String(localized: "Could not save to the library"), symbol: "exclamationmark.triangle")
                return
            }
            store.savedBases[item.id] = WeakImage(image: shot.base)
            if store.revisions[item.id] == nil { store.pending[item.id] = nil }
        }
        index(item.id, shot.base)
        return item
    }

    /// False when the item is no longer in the library, so nothing was kept.
    @discardableResult func update(_ item: LibraryItem, with shot: Shot) -> Bool {
        guard let current = self.item(item.id) else { return false }
        let revision = (revisions[item.id] ?? 0) + 1
        revisions[item.id] = revision
        pending[item.id] = shot
        // Without a remembered base the pixels are rewritten, which is always safe.
        let newBase = savedBases[item.id]?.image !== shot.base
        let resized = current.width != Int(shot.frame.width) || current.height != Int(shot.frame.height)
        let disk = disk
        write({ try disk.write(shot, id: item.id, includingBase: newBase) }) { store, saved in
            guard store.revisions[item.id] == revision else { return }
            guard saved else {
                Toast.show(String(localized: "Could not save to the library"), symbol: "exclamationmark.triangle")
                return
            }
            store.pending[item.id] = nil
            store.revisions[item.id] = nil
            store.savedBases[item.id] = WeakImage(image: shot.base)
            store.thumbnails.removeObject(forKey: item.id as NSUUID)
            store.change(item.id) {
                $0.edited = Date()
                if resized { $0.width = Int(shot.frame.width); $0.height = Int(shot.frame.height) }
            }
            if newBase, current.text == nil { store.index(item.id, shot.base) }
        }
        return true
    }

    func shot(for item: LibraryItem) -> Shot? {
        if let shot = pending[item.id] { return shot }
        let shot = disk.shot(item)
        savedBases[item.id] = WeakImage(image: shot?.base)
        return shot
    }

    func thumbnail(for item: LibraryItem) -> NSImage? {
        if let cached = thumbnails.object(forKey: item.id as NSUUID) { return cached }
        let image = ImageCoding.thumbnail(at: disk.thumbnailURL(item.id), maxSide: Int(LibraryDisk.thumbnailSide))
            ?? pending[item.id].flatMap { ImageCoding.resized($0.base, maxSide: LibraryDisk.thumbnailSide) }
        return image.map { remember($0, item.id) }
    }

    /// Same as `thumbnail(for:)`, decoding off the main actor. For scrolling grids.
    func loadThumbnail(for item: LibraryItem) async -> NSImage? {
        if let cached = thumbnails.object(forKey: item.id as NSUUID) { return cached }
        let url = disk.thumbnailURL(item.id)
        let image = await Task.detached(priority: .userInitiated) {
            ImageCoding.thumbnail(at: url, maxSide: Int(LibraryDisk.thumbnailSide))
        }.value
        return image.map { remember($0, item.id) } ?? thumbnail(for: item)
    }

    private func remember(_ image: CGImage, _ id: UUID) -> NSImage {
        let result = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        thumbnails.setObject(result, forKey: id as NSUUID, cost: image.bytesPerRow * image.height)
        return result
    }

    func open(_ item: LibraryItem) { if let shot = shot(for: item) { EditorController.open(shot, item: item) } }

    /// Where the item's files live, for revealing in Finder.
    func folder(for item: LibraryItem) -> URL { disk.folder(item.id) }

    func delete(_ item: LibraryItem) { remove([item.id]) }

    func delete(_ ids: Set<UUID>) { remove(ids) }

    func deleteAll(keepStarred: Bool) { remove(Set(items.filter { !(keepStarred && $0.pinned) }.map(\.id))) }

    func setPinned(_ pinned: Bool, ids: Set<UUID>) {
        for id in ids { change(id) { $0.pinned = pinned } }
    }

    /// Removes items older than the setting, except pinned ones.
    func prune() {
        let days = days()
        guard days > 0 else { return }
        let limit = Date().addingTimeInterval(-Double(days) * 86400)
        remove(Set(items.filter { !$0.pinned && $0.date < limit }.map(\.id)))
    }

    /// Reads the text of items that never got it, for example after quitting mid way.
    func indexMissing() {
        guard !indexing else { return }
        indexing = true
        Task {
            for item in items where item.text == nil && readers[item.id] == nil {
                let url = disk.baseURL(item.id)
                let base = await Task.detached(priority: .utility) { ImageCoding.load(url)?.image }.value
                if let base {
                    index(item.id, base)
                    await readers[item.id]?.value
                }
            }
            indexing = false
        }
    }

    /// Waits until queued writes and text reading are done.
    func settle() async {
        while let task = readers.values.first { await task.value }
        await finishWriting()
    }

    /// Waits until everything asked for so far is on disk.
    func finishWriting() async {
        // Twice: finishing a write may queue the metadata that describes it.
        for _ in 0..<2 {
            await withCheckedContinuation { done in
                queue.async { DispatchQueue.main.async { done.resume() } }
            }
        }
    }

    private func index(_ id: UUID, _ image: CGImage) {
        let read = read
        readers[id] = Task {
            let text = await Task.detached(priority: .utility) { await read(image) }.value
            readers[id] = nil
            if let text { change(id) { $0.text = text } }
        }
    }

    func contains(_ item: LibraryItem) -> Bool { self.item(item.id) != nil }

    private func item(_ id: UUID) -> LibraryItem? { items.first { $0.id == id } }

    private func change(_ id: UUID, _ edit: (inout LibraryItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        edit(&items[index])
        let item = items[index], disk = disk
        write({ try disk.write(item) })
    }

    private func remove(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        items.removeAll { ids.contains($0.id) }
        for id in ids {
            pending[id] = nil
            revisions[id] = nil
            savedBases[id] = nil
            thumbnails.removeObject(forKey: id as NSUUID)
        }
        let disk = disk
        write({ ids.forEach(disk.delete) })
    }

    private func write(_ work: @escaping @Sendable () throws -> Void,
                       then: (@MainActor @Sendable (LibraryStore, Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            let saved = (try? work()) != nil
            guard let then else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { if let self { then(self, saved) } }
            }
        }
    }
}
