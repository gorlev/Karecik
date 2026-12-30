import AppKit

/// The menu bar while a window is open.
enum MainMenu {
    /// `editing` takes the place of the plain Edit menu. The editor passes its own menus here.
    static func make(editing: [NSMenu]? = nil) -> NSMenu {
        let bar = NSMenu()
        for menu in [app(), file()] + (editing ?? [edit()]) + [view(), window(), help()] { bar.addItem(menu.asItem) }
        return bar
    }

    private static func app() -> NSMenu {
        let services = NSMenu(title: String(localized: "Services"))
        NSApp.servicesMenu = services
        let others = system(String(localized: "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        return NSMenu("Karecik", items: [
            ActionMenuItem(String(localized: "About Karecik")) { SettingsController.show(.about) },
            nil,
            ActionMenuItem(.showSettings, symbol: false, key: ","),
            nil,
            services.asItem,
            nil,
            system(String(localized: "Hide Karecik"), #selector(NSApplication.hide(_:)), "h"),
            others,
            system(String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:))),
            nil,
            system(String(localized: "Quit Karecik"), #selector(NSApplication.terminate(_:)), "q"),
        ])
    }

    private static func file() -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        menu.delegate = FileMenu.shared
        FileMenu.shared.menuNeedsUpdate(menu)
        return menu
    }

    static func edit() -> NSMenu {
        NSMenu(String(localized: "Edit"), items: [
            system(String(localized: "Undo"), Selector(("undo:")), "z"),
            system(String(localized: "Redo"), Selector(("redo:")), "z", [.command, .shift]),
            nil,
            system(String(localized: "Cut"), #selector(NSText.cut(_:)), "x"),
            system(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"),
            system(String(localized: "Paste"), #selector(NSText.paste(_:)), "v"),
            system(String(localized: "Delete"), #selector(NSText.delete(_:))),
            system(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"),
        ])
    }

    private static func view() -> NSMenu {
        NSMenu(String(localized: "View"), items: [
            system(String(localized: "Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
    }

    private static func window() -> NSMenu {
        let menu = NSMenu(String(localized: "Window"), items: [
            system(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            system(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:))),
            nil,
            system(String(localized: "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = menu
        return menu
    }

    private static func help() -> NSMenu {
        let menu = NSMenu(String(localized: "Help"), items: [
            ActionMenuItem(String(localized: "Karecik Help"), key: "?") { NSWorkspace.shared.open(AppInfo.repository.appending(path: "blob/main/README.md")) },
            ActionMenuItem(String(localized: "Welcome Tour")) { OnboardingController.show() },
            nil,
            ActionMenuItem(String(localized: "Report a Problem…")) { NSWorkspace.shared.open(AppInfo.repository.appending(path: "issues/new/choose")) },
        ])
        NSApp.helpMenu = menu
        return menu
    }

    private static func system(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}

/// Rebuilt on opening, because shortcuts can change in Settings.
private final class FileMenu: NSObject, NSMenuDelegate {
    static let shared = FileMenu()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let items: [NSMenuItem?] = [
            ActionMenuItem(.captureArea), ActionMenuItem(.captureScreen), ActionMenuItem(.captureWindow),
            ActionMenuItem(.captureActiveWindow), ActionMenuItem(.captureScrolling), ActionMenuItem(.captureRepeat),
            ActionMenuItem(.captureDelayed),
            nil,
            ActionMenuItem(.recordScreen), ActionMenuItem(.recognizeText), ActionMenuItem(.pickColor),
            nil,
            ActionMenuItem(.openFile, key: "o"), ActionMenuItem(.openClipboard, key: "n"),
            ActionMenuItem(.restoreLast, key: "t", modifiers: [.command, .shift]), ActionMenuItem(.pinClipboard),
            ActionMenuItem(.showLibrary, key: "l", modifiers: [.command, .shift]),
            nil,
            NSMenuItem(title: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ]
        items.forEach { menu.addItem($0 ?? .separator()) }
    }
}

enum AppInfo {
    static let repository = URL(string: "https://github.com/gorlev/karecik")!
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }
}
