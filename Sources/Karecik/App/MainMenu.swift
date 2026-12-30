import AppKit

/// The menu bar while a window is open.
enum MainMenu {
    static func make() -> NSMenu {
        let bar = NSMenu()
        for menu in [app(), file()] + EditorMenus.make() + [window(), help()] { bar.addItem(menu.asItem) }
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

    private static func window() -> NSMenu {
        let menu = NSMenu(String(localized: "Window"), items: [
            system(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            system(String(localized: "menu.windowZoom", defaultValue: "Zoom"), #selector(NSWindow.performZoom(_:))),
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
        ] + EditorMenus.fileItems()
        items.forEach { menu.addItem($0 ?? .separator()) }
    }
}

enum AppInfo {
    static let repository = URL(string: "https://github.com/gorlev/Karecik")!
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }
}
