import AppKit
import KarecikKit
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, capture, saving, shortcuts, textAndRecording, upload, privacy, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .capture: String(localized: "Capture")
        case .saving: String(localized: "Saving")
        case .shortcuts: String(localized: "Shortcuts")
        case .textAndRecording: String(localized: "Text and recording")
        case .upload: String(localized: "Upload")
        case .privacy: String(localized: "Privacy")
        case .about: String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .capture: "camera.viewfinder"
        case .saving: "folder.fill"
        case .shortcuts: "command"
        case .textAndRecording: "text.viewfinder"
        case .upload: "icloud.and.arrow.up"
        case .privacy: "hand.raised.fill"
        case .about: "info"
        }
    }

    var color: Color {
        switch self {
        case .general, .about: Color(red: 0.52, green: 0.54, blue: 0.58)
        case .capture: Theme.ember
        case .saving: Color(red: 0.16, green: 0.52, blue: 0.93)
        case .shortcuts: Color(red: 0.27, green: 0.29, blue: 0.34)
        case .textAndRecording: Color(red: 0.89, green: 0.2, blue: 0.36)
        case .upload: Color(red: 0.1, green: 0.62, blue: 0.62)
        case .privacy: Color(red: 0.2, green: 0.66, blue: 0.36)
        }
    }
}

@Observable
final class SettingsModel {
    var tab: SettingsTab {
        didSet { if remembers { UserDefaults.standard.set(tab.rawValue, forKey: Self.key) } }
    }
    private let remembers: Bool
    static let key = "settingsTab"

    init(tab: SettingsTab? = nil, remembers: Bool = false) {
        self.remembers = remembers
        self.tab = tab ?? UserDefaults.standard.string(forKey: Self.key).flatMap(SettingsTab.init) ?? .general
    }
}

final class SettingsController {
    static let sidebarWidth: CGFloat = 200, size = CGSize(width: 760, height: 690)
    fileprivate static var window: NSWindow?
    private static let model = SettingsModel(remembers: true)

    static var snapshots: [Snapshot] {
        SettingsTab.allCases.map { tab in
            Snapshot("settings-\(tab.rawValue)", size: size) { mockWindow(tab) { SettingsPane(tab: tab) } }
        } + ["s3", "custom"].map { kind in
            Snapshot("settings-upload-\(kind)", size: size) { mockUpload(kind) }
        }
    }

    private static func mockUpload(_ kind: String) -> some View {
        // Registered values stay in memory, so the real preferences are not touched.
        let store = UserDefaults(suiteName: "settings-snapshot") ?? .standard
        store.register(defaults: ["uploadKind": kind])
        return mockWindow(.upload) {
            UploadPane(settings: AppSettings(store: store), secrets: NoSecrets()).formStyle(.grouped).tint(Theme.ember)
        }
    }

    private static func mockWindow(_ tab: SettingsTab, @ViewBuilder pane: () -> some View) -> some View {
        HStack(spacing: 0) {
            SettingsSidebar(model: SettingsModel(tab: tab)).frame(width: sidebarWidth)
            Divider()
            pane()
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private struct NoSecrets: SecretStoring {
        func get(_ name: String) -> String? { nil }
        func set(_ value: String?, for name: String) -> Bool { false }
    }

    static func show() { show(nil) }

    static func show(_ tab: SettingsTab?) {
        if let tab { model.tab = tab }
        let window = window ?? make()
        self.window = window
        window.title = model.tab.title
        DockPresence.track(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    fileprivate static func closed() { window = nil }

    private static func make() -> NSWindow {
        let split = NSSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: SettingsSidebar(model: model)))
        sidebar.minimumThickness = sidebarWidth
        sidebar.maximumThickness = sidebarWidth
        sidebar.canCollapse = false
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(NSSplitViewItem(viewController: NSHostingController(rootView: SettingsContent(model: model))))

        let window = SettingsWindow(contentViewController: split)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbar = NSToolbar(identifier: "settings")
        window.toolbarStyle = .unified
        // macOS starts its title strip a few pixels left of the sidebar's edge. SettingsContent draws one that fits.
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.setContentSize(size)
        window.contentMinSize = CGSize(width: size.width, height: 420)
        window.contentMaxSize = CGSize(width: size.width, height: 900)
        window.center()
        window.setFrameAutosaveName("Settings")
        window.initialFirstResponder = nil
        return window
    }
}

/// Escape closes it, like other settings windows.
private final class SettingsWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    override func close() {
        super.close()
        // Closing alone does not make SwiftUI views disappear. Panes save fields, give shortcuts
        // back, and stop checking permissions when they do.
        contentViewController = nil
        SettingsController.closed()
    }
}

private struct SettingsContent: View {
    var model: SettingsModel
    var body: some View {
        SettingsPane(tab: model.tab).id(model.tab)
            .safeAreaInset(edge: .top, spacing: 0) {
                Divider().background(Color(nsColor: .windowBackgroundColor), ignoresSafeAreaEdges: .top)
            }
            .onChange(of: model.tab) { SettingsController.window?.title = model.tab.title }
    }
}
