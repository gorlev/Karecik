import AppKit
import Observation

/// User preferences, stored in UserDefaults. Read anywhere through `AppSettings.shared`.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    enum AfterCapture: String, CaseIterable { case preview, editor, nothing }
    enum ImageFormat: String, CaseIterable { case auto, png, jpeg, heic }
    enum ColorFormat: String, CaseIterable { case hex, hexBare, rgb, hsl, oklch, swiftUI, cssRGB }
    enum WindowBackground: String, CaseIterable { case transparentShadow, transparent, wallpaper, solid }
    enum EscapeAction: String, CaseIterable { case close, copyAndClose, saveAndClose }
    enum UploadKind: String, CaseIterable { case off, s3, custom }
    enum RecordFormat: String, CaseIterable { case mp4, gif }

    // Capture
    var afterCapture: AfterCapture { didSet { set("afterCapture", afterCapture.rawValue) } }
    var autoCopy: Bool { didSet { set("autoCopy", autoCopy) } }
    var autoSave: Bool { didSet { set("autoSave", autoSave) } }
    var includeCursor: Bool { didSet { set("includeCursor", includeCursor) } }
    var playSound: Bool { didSet { set("playSound", playSound) } }
    var freezeScreen: Bool { didSet { set("freezeScreen", freezeScreen) } }
    var showLoupe: Bool { didSet { set("showLoupe", showLoupe) } }
    var hideDesktopIcons: Bool { didSet { set("hideDesktopIcons", hideDesktopIcons) } }
    var delaySeconds: Int { didSet { set("delaySeconds", delaySeconds) } }
    var windowBackground: WindowBackground { didSet { set("windowBackground", windowBackground.rawValue) } }
    var maxScrollHeight: Int { didSet { set("maxScrollHeight", maxScrollHeight) } }
    /// Seconds before the preview thumbnail leaves. 0 keeps it until dismissed.
    var previewSeconds: Int { didSet { set("previewSeconds", previewSeconds) } }

    // Files
    var saveFolder: URL { didSet { set("saveFolder", saveFolder.path) } }
    var filenameTemplate: String { didSet { set("filenameTemplate", filenameTemplate) } }
    var imageFormat: ImageFormat { didSet { set("imageFormat", imageFormat.rawValue) } }
    var jpegQuality: Double { didSet { set("jpegQuality", jpegQuality) } }
    var downscaleTo1x: Bool { didSet { set("downscaleTo1x", downscaleTo1x) } }
    /// Keep every capture, with editable annotations, in the local library.
    var keepLibrary: Bool { didSet { set("keepLibrary", keepLibrary) } }
    /// Delete library items older than this. 0 keeps them forever.
    var libraryDays: Int { didSet { set("libraryDays", libraryDays) } }

    // Editor
    var escapeAction: EscapeAction { didSet { set("escapeAction", escapeAction.rawValue) } }
    var editorOnTop: Bool { didSet { set("editorOnTop", editorOnTop) } }
    var openAt100Percent: Bool { didSet { set("openAt100Percent", openAt100Percent) } }
    var colorFormat: ColorFormat { didSet { set("colorFormat", colorFormat.rawValue) } }
    /// Measure in physical pixels rather than points.
    var measureInPixels: Bool { didSet { set("measureInPixels", measureInPixels) } }

    // Text
    var ocrLanguages: [String] { didSet { set("ocrLanguages", ocrLanguages) } }
    var ocrKeepLineBreaks: Bool { didSet { set("ocrKeepLineBreaks", ocrKeepLineBreaks) } }

    // Recording
    var recordFormat: RecordFormat { didSet { set("recordFormat", recordFormat.rawValue) } }
    var recordFPS: Int { didSet { set("recordFPS", recordFPS) } }
    var recordMicrophone: Bool { didSet { set("recordMicrophone", recordMicrophone) } }
    var recordSystemAudio: Bool { didSet { set("recordSystemAudio", recordSystemAudio) } }
    var recordClicks: Bool { didSet { set("recordClicks", recordClicks) } }

    // Upload. Off by default: with it off, Karecik never opens a network connection.
    var uploadKind: UploadKind { didSet { set("uploadKind", uploadKind.rawValue) } }
    var s3Endpoint: String { didSet { set("s3Endpoint", s3Endpoint) } }
    var s3Region: String { didSet { set("s3Region", s3Region) } }
    var s3Bucket: String { didSet { set("s3Bucket", s3Bucket) } }
    var s3AccessKey: String { didSet { set("s3AccessKey", s3AccessKey) } }
    var s3PublicBaseURL: String { didSet { set("s3PublicBaseURL", s3PublicBaseURL) } }
    var customUploadURL: String { didSet { set("customUploadURL", customUploadURL) } }

    // App
    var showMenuBarIcon: Bool { didSet { set("showMenuBarIcon", showMenuBarIcon) } }
    var didOnboard: Bool { didSet { set("didOnboard", didOnboard) } }
    var hotkeys: [String: KeyCombo] {
        didSet { set("hotkeys", try? JSONEncoder().encode(hotkeys)); HotkeyCenter.shared.reload() }
    }

    func hotkey(for action: AppAction) -> KeyCombo? { hotkeys[action.rawValue] }

    static var standardFilenameTemplate: String { String(localized: "Karecik {date} at {time}") }

    static var defaultHotkeys: [String: KeyCombo] {
        Dictionary(uniqueKeysWithValues: AppAction.allCases.compactMap { a in a.defaultHotkey.map { (a.rawValue, $0) } })
    }

    @ObservationIgnored private let store: UserDefaults
    private func set(_ key: String, _ value: Any?) { store.set(value, forKey: key) }

    init(store: UserDefaults = .standard) {
        self.store = store
        func value<T>(_ key: String, _ fallback: T) -> T { store.object(forKey: key) as? T ?? fallback }
        func choice<E: RawRepresentable>(_ key: String, _ fallback: E) -> E where E.RawValue == String {
            store.string(forKey: key).flatMap(E.init(rawValue:)) ?? fallback
        }
        afterCapture = choice("afterCapture", .preview)
        autoCopy = value("autoCopy", true)
        autoSave = value("autoSave", false)
        includeCursor = value("includeCursor", false)
        playSound = value("playSound", true)
        freezeScreen = value("freezeScreen", true)
        showLoupe = value("showLoupe", true)
        hideDesktopIcons = value("hideDesktopIcons", false)
        delaySeconds = value("delaySeconds", 3)
        windowBackground = choice("windowBackground", .transparentShadow)
        maxScrollHeight = value("maxScrollHeight", 20000)
        previewSeconds = value("previewSeconds", 8)
        saveFolder = store.string(forKey: "saveFolder").map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Karecik")
        filenameTemplate = value("filenameTemplate", Self.standardFilenameTemplate)
        imageFormat = choice("imageFormat", .png)
        jpegQuality = value("jpegQuality", 0.85)
        downscaleTo1x = value("downscaleTo1x", false)
        keepLibrary = value("keepLibrary", true)
        libraryDays = value("libraryDays", 30)
        escapeAction = choice("escapeAction", .copyAndClose)
        editorOnTop = value("editorOnTop", false)
        openAt100Percent = value("openAt100Percent", false)
        colorFormat = choice("colorFormat", .hex)
        measureInPixels = value("measureInPixels", false)
        ocrLanguages = value("ocrLanguages", [])
        ocrKeepLineBreaks = value("ocrKeepLineBreaks", true)
        recordFormat = choice("recordFormat", .mp4)
        recordFPS = value("recordFPS", 30)
        recordMicrophone = value("recordMicrophone", false)
        recordSystemAudio = value("recordSystemAudio", false)
        recordClicks = value("recordClicks", true)
        uploadKind = choice("uploadKind", .off)
        s3Endpoint = value("s3Endpoint", "")
        s3Region = value("s3Region", "auto")
        s3Bucket = value("s3Bucket", "")
        s3AccessKey = value("s3AccessKey", "")
        s3PublicBaseURL = value("s3PublicBaseURL", "")
        customUploadURL = value("customUploadURL", "")
        showMenuBarIcon = value("showMenuBarIcon", true)
        didOnboard = value("didOnboard", false)
        hotkeys = store.data(forKey: "hotkeys").flatMap { try? JSONDecoder().decode([String: KeyCombo].self, from: $0) }
            ?? Self.defaultHotkeys
    }
}
