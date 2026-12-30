import AppKit
import KarecikKit
import UniformTypeIdentifiers

/// A fresh picture of the screen and where it came from.
struct Capture {
    var image: CGImage
    var scale: CGFloat
    var appName: String?
    var windowTitle: String?
    /// Screen area in AppKit coordinates, for placing pins and the preview.
    var screenRect: CGRect?
    var date = Date()

    var shot: Shot { Shot(base: image, scale: scale) }
}

/// Runs actions and decides what happens with each capture.
final class Coordinator {
    static let shared = Coordinator()
    private var busy = false

    func run(_ action: AppAction) {
        switch action {
        case .captureArea: capture { try await CaptureService.shared.area() }
        case .captureScreen: capture { try await CaptureService.shared.screen() }
        case .captureWindow: capture { try await CaptureService.shared.window() }
        case .captureActiveWindow: capture { try await CaptureService.shared.activeWindow() }
        case .captureScrolling: capture { try await ScrollCapture.shared.run() }
        case .captureRepeat: capture { try await CaptureService.shared.repeatArea() }
        case .captureDelayed: capture { try await CaptureService.shared.delayed() }
        case .recordScreen: ScreenRecorder.shared.toggle()
        case .recognizeText: recognizeText()
        case .pickColor: guarded { try await CaptureService.shared.pickColor() }
        case .openClipboard:
            if let image = Exporter.clipboardImage() { EditorController.open(Shot(base: image, scale: 2)) }
            else { Toast.show(String(localized: "No image on the clipboard"), symbol: "doc.on.clipboard") }
        case .openFile: openFile()
        case .pinClipboard:
            if let image = Exporter.clipboardImage() { PinController.pin(image, scale: 2, at: nil) }
            else { Toast.show(String(localized: "No image on the clipboard"), symbol: "doc.on.clipboard") }
        case .restoreLast:
            if let item = LibraryStore.shared.items.first { LibraryStore.shared.open(item) }
            else { Toast.show(String(localized: "The library is empty"), symbol: "photo.on.rectangle") }
        case .showLibrary: LibraryController.show()
        case .showSettings: SettingsController.show()
        }
    }

    /// karecik://capture/area and friends. Unknown paths do nothing.
    func handle(_ url: URL) {
        if url.isFileURL { open(url); return }
        guard url.scheme == "karecik" else { return }
        let path = [url.host(), url.path()].compactMap { $0 }.joined().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let action = AppAction(rawValue: path) { run(action) }
    }

    func open(_ file: URL) {
        guard let image = Exporter.loadImage(file) else {
            Toast.show(String(localized: "Could not open \(file.lastPathComponent)"), symbol: "exclamationmark.triangle"); return
        }
        EditorController.open(Shot(base: image.image, scale: image.scale))
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        NSApp.activate()
        if panel.runModal() == .OK { panel.urls.forEach(open) }
    }

    private func capture(_ take: @escaping () async throws -> Capture?) {
        guarded { if let capture = try await take() { self.finish(capture) } }
    }

    private func recognizeText() {
        guarded {
            guard let capture = try await CaptureService.shared.area() else { return }
            let result = try await TextRecognizer.recognize(capture.image)
            let text = result.string(keepLineBreaks: AppSettings.shared.ocrKeepLineBreaks)
            guard !text.isEmpty else { Toast.show(String(localized: "No text found"), symbol: "text.viewfinder"); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            Toast.show(String(localized: "Text copied"), detail: text, symbol: "text.viewfinder")
        }
    }

    /// One capture at a time, permission first, errors as a toast.
    private func guarded(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        guard Permissions.screenRecording else { OnboardingController.showPermission(); return }
        busy = true
        Task {
            defer { busy = false }
            do { try await work() }
            catch is CancellationError {}
            catch { Toast.show(String(localized: "Capture failed"), detail: error.localizedDescription, symbol: "exclamationmark.triangle") }
        }
    }

    private func finish(_ capture: Capture) {
        let settings = AppSettings.shared
        if settings.playSound { Sounds.shutter() }
        StatusItem.shared.blink()
        let item = settings.keepLibrary ? LibraryStore.shared.add(capture) : nil
        if settings.autoCopy { Exporter.copy(capture.shot) }
        if settings.autoSave { Exporter.save(capture.shot, appName: capture.appName, windowTitle: capture.windowTitle) }
        switch settings.afterCapture {
        case .preview: PreviewThumbnail.show(capture, item: item)
        case .editor: EditorController.open(capture.shot, item: item)
        case .nothing: if settings.autoCopy { Toast.show(String(localized: "Copied"), symbol: "checkmark") }
        }
    }
}
