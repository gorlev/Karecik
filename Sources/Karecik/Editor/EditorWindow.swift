import AppKit
import KarecikKit
import SwiftUI
import UniformTypeIdentifiers

/// Undo belongs to the text while typing, and to the picture otherwise.
final class EditorWindow: NSWindow {
    private var editor: EditorWindowController? { windowController as? EditorWindowController }
    private var textUndo: UndoManager? { (firstResponder as? NSTextView)?.undoManager }

    @objc func undo(_ sender: Any?) { if let textUndo { textUndo.undo() } else { editor?.model.undo() } }
    @objc func redo(_ sender: Any?) { if let textUndo { textUndo.redo() } else { editor?.model.redo() } }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let model = editor?.model, item.action == #selector(undo) || item.action == #selector(redo) else { return super.validateMenuItem(item) }
        let isUndo = item.action == #selector(undo)
        if let textUndo {
            item.title = isUndo ? String(localized: "Undo") : String(localized: "Redo")
            return isUndo ? textUndo.canUndo : textUndo.canRedo
        }
        let name = isUndo ? model.undoName : model.redoName
        item.title = switch (isUndo, name) {
        case (true, let name?): String(localized: "Undo \(name)")
        case (false, let name?): String(localized: "Redo \(name)")
        case (true, nil): String(localized: "Undo")
        case (false, nil): String(localized: "Redo")
        }
        return name != nil
    }
}

/// Owns one editor window: opening, saving, closing, and the menu commands.
final class EditorWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let model: EditorModel
    private(set) var item: LibraryItem?
    private var persistTask: Task<Void, Never>?
    /// Changes that exist nowhere but in this window.
    private var unsaved = false

    init(_ shot: Shot, item: LibraryItem?) {
        model = EditorModel(shot: shot, styles: ToolStyles(store: .standard))
        self.item = item
        let window = EditorWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = item?.windowTitle ?? item?.appName ?? String(localized: "Screenshot")
        window.contentMinSize = CGSize(width: 640, height: 420)
        window.backgroundColor = CanvasView.surface
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.delegate = self
        model.controller = self
        model.onEdit = { [weak self] in self?.edited() }
        let view = EditorView(model: model)
        window.contentView = view
        window.initialFirstResponder = view.canvas
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: Opening

    func present(offset: CGFloat) {
        guard let window else { return }
        let settings = AppSettings.shared
        if settings.editorOnTop { window.level = .floating }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let size = Self.windowSize(for: model.shot, in: visible.size)
        var frame = CGRect(x: visible.midX - size.width / 2 + offset, y: visible.midY - size.height / 2 - offset, width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - size.width).rounded()
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - size.height).rounded()

        DockPresence.track(window)
        NSApp.activate()
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(calm ? frame : frame.offsetBy(dx: 0, dy: -14), display: true)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(model.canvas)
        window.contentView?.layoutSubtreeIfNeeded()
        if settings.openAt100Percent { model.canvas?.zoom(toFactor: 1, animated: false) } else { model.canvas?.openLongPicture() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            window.animator().alphaValue = 1
            window.animator().setFrame(frame, display: true)
        }
        // The ruler and the color tool answer at once when the pixels are ready.
        Task { _ = await model.pixelBuffer() }
    }

    /// The picture at 100% plus the bars, no larger than most of the screen.
    static func windowSize(for shot: Shot, in screen: CGSize) -> CGSize {
        let picture = CanvasView.documentRect(shot).size, insets = EditorView.insets
        return CGSize(width: min(max(760, picture.width / shot.scale + insets.left + insets.right), screen.width * 0.94).rounded(),
                      height: min(max(480, picture.height / shot.scale + insets.top + insets.bottom), screen.height * 0.94).rounded())
    }

    // MARK: Library

    private func edited() {
        if item == nil, AppSettings.shared.keepLibrary {
            item = LibraryStore.shared.add(Capture(image: model.shot.base, scale: model.shot.scale))
        }
        guard let item, LibraryStore.shared.contains(item) else { markUnsaved(); return }
        persistTask?.cancel()
        persistTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.persist() }
        }
    }

    private func persist() {
        persistTask?.cancel()
        persistTask = nil
        // Deleted from the library meanwhile: this window has the only copy.
        if let item, !LibraryStore.shared.update(item, with: model.shot) { markUnsaved() }
    }

    private func markUnsaved() { unsaved = true; window?.isDocumentEdited = true }
    private func saved() { unsaved = false; window?.isDocumentEdited = false }

    // MARK: Closing

    /// Escape: leave the way the user chose in Settings.
    func finish() {
        switch AppSettings.shared.escapeAction {
        case .close: window?.performClose(nil)
        case .copyAndClose: if copyPicture() { window?.close() }
        case .saveAndClose: if save() { window?.close() }
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.canvas?.endTextEditing()
        if persistTask != nil { persist() }
        guard unsaved else { return true }
        saveAlert().beginSheetModal(for: sender) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn: if self?.save() == true { sender.close() }
            case .alertThirdButtonReturn: sender.close()
            default: break
            }
        }
        return false
    }

    /// Hands pending edits to the library, or asks about them. False when the user wants to stay.
    func prepareToQuit() -> Bool {
        model.canvas?.endTextEditing()
        if persistTask != nil { persist() }
        guard unsaved else { return true }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        switch saveAlert().runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func saveAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(localized: "Save this screenshot?")
        alert.informativeText = String(localized: "It is not kept in the library, so your changes would be lost.")
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Don’t Save")).hasDestructiveAction = true
        return alert
    }

    func windowWillClose(_ notification: Notification) {
        model.canvas?.endTextEditing()
        if persistTask != nil { persist() }
        EditorController.closed(self)
    }

    // MARK: Finished picture

    @discardableResult func copyPicture() -> Bool {
        model.canvas?.endTextEditing()
        guard Exporter.copy(model.shot) else {
            Toast.show(String(localized: "Could not copy"), symbol: "exclamationmark.triangle"); return false
        }
        saved()
        Toast.show(String(localized: "Copied"), symbol: "checkmark")
        return true
    }

    @discardableResult private func save() -> Bool {
        model.canvas?.endTextEditing()
        guard let url = Exporter.save(model.shot, appName: item?.appName, windowTitle: item?.windowTitle) else {
            Toast.show(String(localized: "Could not save"), symbol: "exclamationmark.triangle"); return false
        }
        saved()
        Toast.show(String(localized: "Saved"), detail: url.lastPathComponent, symbol: "checkmark")
        return true
    }

    @objc func saveDocument(_ sender: Any?) { save() }
    @objc func saveDocumentAs(_ sender: Any?) { model.canvas?.endTextEditing(); Exporter.saveAs(model.shot, from: window) { [weak self] in self?.saved() } }
    @objc func printDocument(_ sender: Any?) { model.canvas?.endTextEditing(); Exporter.print(model.shot, from: window) }

    @objc func pinPicture(_ sender: Any?) {
        let shot = model.shot
        Task {
            guard let image = await Task.detached(operation: { ShotRenderer.export(shot) }).value else { return }
            PinController.pin(image, scale: shot.scale, at: pictureOnScreen(CGSize(width: CGFloat(image.width) / shot.scale, height: CGFloat(image.height) / shot.scale)))
        }
    }

    /// Full-size rect in screen coordinates, centered where the picture is now.
    private func pictureOnScreen(_ size: CGSize) -> CGRect? {
        guard let canvas = model.canvas, let window else { return nil }
        let r = window.convertToScreen(canvas.convert(canvas.viewport.toView(canvas.documentRect), to: nil))
        return CGRect(x: r.midX - size.width / 2, y: r.midY - size.height / 2, width: size.width, height: size.height)
    }

    @objc func uploadPicture(_ sender: Any?) {
        guard !model.busy else { return }
        model.busy = true
        Task {
            defer { model.busy = false }
            do {
                let url = try await Exporter.upload(model.shot)
                Toast.show(String(localized: "Link copied"), detail: url.absoluteString, symbol: "link")
            } catch is CancellationError {} catch {
                Toast.show(String(localized: "Upload failed"), detail: error.localizedDescription, symbol: "exclamationmark.triangle")
            }
        }
    }

    @objc func saveComparison(_ sender: Any?) {
        guard let overlay = model.selected.first(where: { $0.kind == .image }) else { return }
        let after = model.shot
        var before = after
        before.annotations.removeAll { $0.id == overlay.id }
        let first = before
        Task {
            let pair = await Task.detached { (ShotRenderer.export(first), ShotRenderer.export(after)) }.value
            if let a = pair.0, let b = pair.1 { Exporter.saveComparisonGIF(before: a, after: b, from: window) }
        }
    }

    // MARK: Adding

    @objc func addImage(_ sender: Any?) {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.beginSheetModal(for: window) { [model] response in
            if response == .OK, let url = panel.url, let image = Exporter.loadImage(url)?.image { model.addOverlay(image) }
        }
    }

    @objc func addCaptureBelow(_ sender: Any?) { addCapture(.bottom) }
    @objc func addCaptureRight(_ sender: Any?) { addCapture(.right) }
    @objc func addCaptureAbove(_ sender: Any?) { addCapture(.top) }
    @objc func addCaptureLeft(_ sender: Any?) { addCapture(.left) }

    private func addCapture(_ edge: ImageOps.Edge) {
        guard Permissions.screenRecording else { OnboardingController.showPermission(); return }
        window?.orderOut(nil)
        Task {
            // Gives the window server a moment to take the editor off the screen.
            try? await Task.sleep(for: .milliseconds(120))
            let capture = try? await CaptureService.shared.area()
            window?.makeKeyAndOrderFront(nil)
            if let image = capture?.image { model.append(image, edge: edge) }
        }
    }

    @objc func resizePicture(_ sender: Any?) {
        guard let window else { return }
        let size = model.shot.frame.size
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let view = ResizeSheet(original: size, scale: model.shot.scale) { [model, weak window, weak sheet] chosen in
            if let sheet { window?.endSheet(sheet) }
            if let chosen, chosen != size { model.resize(to: chosen) }
        }
        sheet.contentViewController = NSHostingController(rootView: view)
        window.beginSheet(sheet)
    }
}
