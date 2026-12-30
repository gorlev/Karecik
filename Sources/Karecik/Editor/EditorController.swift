import AppKit
import KarecikKit

/// One window per open screenshot.
final class EditorController {
    static var snapshots: [Snapshot] { [] }
    /// `item` is the library entry to keep up to date while editing.
    static func open(_ shot: Shot, item: LibraryItem? = nil) {}
}
