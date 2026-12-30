import AppKit
import KarecikKit

/// One window per open screenshot.
final class EditorController {
    private static var open: [EditorWindowController] = []

    /// `item` is the library entry to keep up to date while editing.
    static func open(_ shot: Shot, item: LibraryItem? = nil) {
        if let item, let existing = open.first(where: { $0.item?.id == item.id }) {
            NSApp.activate()
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        let controller = EditorWindowController(shot, item: item)
        open.append(controller)
        controller.present(offset: CGFloat(open.count - 1).truncatingRemainder(dividingBy: 6) * 24)
    }

    /// False when the user wants to stay because of unsaved changes.
    static func prepareToQuit() -> Bool { open.allSatisfy { $0.prepareToQuit() } }

    static func closed(_ controller: EditorWindowController) {
        open.removeAll { $0 === controller }
        if open.isEmpty { ColorPanel.shared.close() }
    }
}
