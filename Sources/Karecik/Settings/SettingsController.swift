import AppKit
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
        case .general: "gearshape"
        case .capture: "camera.viewfinder"
        case .saving: "folder"
        case .shortcuts: "keyboard"
        case .textAndRecording: "text.viewfinder"
        case .upload: "icloud.and.arrow.up"
        case .privacy: "hand.raised"
        case .about: "info.circle"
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
    static let sidebarWidth: CGFloat = 200, size = CGSize(width: 760, height: 600)
    private static var window: NSWindow?
    private static let model = SettingsModel(remembers: true)

    static var snapshots: [Snapshot] {
        SettingsTab.allCases.map { tab in
            Snapshot("settings-\(tab.rawValue)", size: size) {
                HStack(spacing: 0) {
                    SettingsSidebar(model: SettingsModel(tab: tab)).frame(width: sidebarWidth)
                    Divider()
                    SettingsPane(tab: tab)
                }
            }
        }
    }

    static func show() { show(nil) }

    static func show(_ tab: SettingsTab?) {
        if let tab { model.tab = tab }
        let window = window ?? make()
        self.window = window
        DockPresence.track(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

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
}

private struct SettingsContent: View {
    var model: SettingsModel
    var body: some View { SettingsPane(tab: model.tab).navigationTitle(model.tab.title).id(model.tab) }
}
