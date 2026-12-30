import AppKit
import KarecikKit
import Observation

struct LibraryItem: Identifiable, Codable, Equatable {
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
}

/// Past captures with editable annotations, in Application Support. Newest first.
@Observable
final class LibraryStore {
    static let shared = LibraryStore()
    private(set) var items: [LibraryItem] = []
    @discardableResult func add(_ capture: Capture) -> LibraryItem? { nil }
    func update(_ item: LibraryItem, with shot: Shot) {}
    func shot(for item: LibraryItem) -> Shot? { nil }
    func thumbnail(for item: LibraryItem) -> NSImage? { nil }
    func open(_ item: LibraryItem) { if let shot = shot(for: item) { EditorController.open(shot, item: item) } }
    func delete(_ item: LibraryItem) {}
    /// Removes items older than the setting, except pinned ones.
    func prune() {}
}
