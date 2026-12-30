import Foundation

/// Files made for dragging, sharing, and recording. They show the user's screen, so they must not pile up.
nonisolated enum TemporaryFiles {
    /// Removes what earlier runs left behind. Recent files stay: the clipboard may still point to one.
    static func sweep(_ root: URL = FileManager.default.temporaryDirectory, olderThan age: TimeInterval = 2 * 86400) {
        Task.detached(priority: .background) { remove(in: root, before: Date(timeIntervalSinceNow: -age)) }
    }

    static func remove(in root: URL, before limit: Date) {
        let files = FileManager.default
        func children(_ folder: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        }
        let exports = children(root.appendingPathComponent("Karecik", isDirectory: true))
        let recordings = children(root).filter { $0.lastPathComponent.hasPrefix("karecik-recording-") }
        for folder in exports + recordings {
            guard let date = try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, date < limit else { continue }
            try? files.removeItem(at: folder)
        }
    }
}
