import AppKit
import KarecikKit
import SwiftUI

final class LibraryController: NSObject, NSWindowDelegate {
    private static var current: LibraryController?
    private static let sizeKey = "libraryThumbnailSize"

    private let store = LibraryStore.shared
    private let model: LibraryModel
    private var window: NSWindow?

    static func show() {
        let controller = current ?? LibraryController()
        current = controller
        controller.present()
    }

    private override init() {
        model = LibraryModel(source: { LibraryStore.shared.items })
        model.size = UserDefaults.standard.string(forKey: Self.sizeKey).flatMap(LibraryModel.Size.init) ?? .medium
        super.init()
    }

    private func present() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 620),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = String(localized: "Library")
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            let shortcut = AppSettings.shared.hotkey(for: .captureArea).map(Self.describe) ?? ""
            window.contentView = NSHostingView(rootView: LibraryView(model: model, actions: actions, captureShortcut: shortcut))
            window.contentMinSize = NSSize(width: 720, height: 420)
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("Library")
            self.window = window
        }
        guard let window else { return }
        DockPresence.track(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        store.indexMissing()
    }

    /// Modifier symbols and the key, for digits and letters; empty otherwise.
    static func describe(_ combo: KeyCombo) -> String {
        let keys = [18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
                    0: "A", 1: "S", 8: "C", 9: "V", 12: "Q", 13: "W", 14: "E", 15: "R"]
        guard let key = keys[combo.keyCode] else { return "" }
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { combo.modifiers.contains($0.0) }.map(\.1).joined() + key
    }

    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(model.size.rawValue, forKey: Self.sizeKey)
        Self.current = nil
    }

    static var snapshots: [Snapshot] {
        let size = CGSize(width: 920, height: 600)
        func window(_ name: String, items: [LibraryItem], configure: @escaping (LibraryModel) -> Void = { _ in }) -> Snapshot {
            Snapshot(name, size: size) {
                let model = LibraryModel(source: { items })
                configure(model)
                var actions = LibraryActions()
                actions.thumbnail = { item in
                    let kind = SampleArt.Kind.allCases[item.width % SampleArt.Kind.allCases.count]
                    return NSImage(cgImage: SampleArt.image(kind, width: 640, height: 640 * item.height / item.width), size: .zero)
                }
                return LibraryView(model: model, actions: actions)
            }
        }
        let samples = samples
        return [
            window("library-grid", items: samples) { $0.click(samples[1].id, command: false, shift: false) },
            window("library-search", items: samples) { $0.query = "spacing" },
            window("library-large", items: samples) { $0.size = .large },
            window("library-nomatch", items: samples) { $0.query = "zebra" },
            window("library-empty", items: []),
        ]
    }

    private static var samples: [LibraryItem] {
        let rows: [(String, String, Int, Int, Int, String, Bool)] = [
            ("Safari", "Plan a slower week", 2560, 1600, 0, "Plan a slower week Start free", true),
            ("Xcode", "Frame.swift", 1601, 1200, 0, "struct Frame contains spacing", false),
            ("Numbers", "Weekly signups", 1602, 1000, 0, "Weekly signups 1,284 this week", false),
            ("Messages", "Design review", 1403, 900, 0, "The spacing looks great now", false),
            ("Safari", "Pricing", 1600, 1800, 0, "Pricing", false),
            ("Terminal", "swift build", 1801, 1100, 1, "Compiling Karecik", false),
            ("Figma", "Header exploration", 2002, 900, 1, "Header spacing 24", false),
            ("Safari", "Release notes", 1203, 1500, 1, "Release notes", false),
            ("Numbers", "Budget", 1600, 1000, 4, "Budget", false),
        ]
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        return rows.enumerated().map { index, row in
            var item = LibraryItem(date: noon.addingTimeInterval(Double(-row.4 * 86400 - index * 660)),
                                   appName: row.0, windowTitle: row.1, width: row.2, height: row.3)
            item.text = row.5
            item.pinned = row.6
            return item
        }
    }

    private var actions: LibraryActions {
        LibraryActions(
            open: { [store] items in items.forEach(store.open) },
            copy: { [weak self] in self?.copy($0) },
            copyText: { [weak self] in self?.copyText($0) },
            saveAs: { [weak self] item in
                if let self, let shot = store.shot(for: item) { Exporter.saveAs(shot, from: window) }
            },
            pinToScreen: { [store] items in
                for item in items {
                    if let shot = store.shot(for: item), let image = ShotRenderer.export(shot) {
                        PinController.pin(image, scale: shot.scale, at: nil)
                    }
                }
            },
            setStarred: { [store] starred, items in store.setPinned(starred, ids: Set(items.map(\.id))) },
            reveal: { [store] items in NSWorkspace.shared.activateFileViewerSelecting(items.map(store.folder)) },
            delete: { [weak self] in self?.confirmDelete($0) },
            deleteAll: { [weak self] in self?.confirmDeleteAll() },
            quickLook: { [weak self] items in items.compactMap { self?.file($0) } },
            file: { [weak self] in self?.file($0) },
            thumbnail: { [store] in await store.loadThumbnail(for: $0) },
            capture: { [weak self] in
                self?.window?.close()
                Coordinator.shared.run(.captureArea)
            })
    }

    private func file(_ item: LibraryItem) -> URL? {
        store.shot(for: item).flatMap(Exporter.temporaryFile)
    }

    private func copy(_ items: [LibraryItem]) {
        guard let first = items.first else { return }
        if items.count == 1, let shot = store.shot(for: first) {
            Exporter.copy(shot)
        } else {
            let files = items.compactMap(file)
            guard !files.isEmpty else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects(files as [NSURL])
        }
        Toast.show(String(localized: "Copied"), symbol: "checkmark")
    }

    private func copyText(_ items: [LibraryItem]) {
        Task {
            var texts: [String] = []
            for item in items {
                // The stored text is that of the original picture, before anything was hidden.
                if item.edited == nil, let text = item.text {
                    texts.append(text)
                } else if let shot = store.shot(for: item), let image = await shot.legible(), let text = await LibraryStore.readText(image) {
                    texts.append(text)
                }
            }
            let text = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
            guard !text.isEmpty else { Toast.show(String(localized: "No text found"), symbol: "text.viewfinder"); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            Toast.show(String(localized: "Text copied"), detail: text, symbol: "text.viewfinder")
        }
    }

    private func confirmDeleteAll() {
        guard !store.items.isEmpty, let window else { return }
        let starred = store.items.count(where: \.pinned), offersKeep = starred > 0 && starred < store.items.count
        let alert = NSAlert()
        alert.messageText = String(localized: "Delete every capture in the library?")
        alert.informativeText = starred > 0
            ? String(localized: "This also deletes starred captures and cannot be undone. Files in your folder stay.")
            : String(localized: "This cannot be undone. Files in your folder stay.")
        alert.addButton(withTitle: String(localized: "Delete All")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        if offersKeep { alert.addButton(withTitle: String(localized: "Keep Starred")) }
        // Return must not empty the library.
        alert.buttons[0].keyEquivalent = ""
        alert.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response != .alertSecondButtonReturn, let self else { return }
                self.store.deleteAll(keepStarred: response == .alertThirdButtonReturn)
                self.model.clearSelection()
            }
        }
    }

    private func confirmDelete(_ items: [LibraryItem]) {
        guard !items.isEmpty, let window else { return }
        let alert = NSAlert()
        alert.messageText = items.count == 1
            ? String(localized: "Delete this capture?")
            : String(localized: "Delete \(items.count) captures?")
        alert.informativeText = String(localized: "This cannot be undone.")
        alert.addButton(withTitle: String(localized: "Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .alertFirstButtonReturn, let self else { return }
                self.store.delete(Set(items.map(\.id)))
                self.model.clearSelection()
            }
        }
    }
}
