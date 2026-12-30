import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        // `Karecik --snapshot <folder>` renders every screen to PNG files without permissions.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
            app.setActivationPolicy(.prohibited)
            Snapshots.run(into: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            return
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        StatusItem.shared.install()
        HotkeyCenter.shared.reload()
        LibraryStore.shared.prune()
        TemporaryFiles.sweep()
        if !AppSettings.shared.didOnboard { OnboardingController.show() }
    }
    func application(_ application: NSApplication, open urls: [URL]) { urls.forEach(Coordinator.shared.handle) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { LibraryController.show() }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Edits, new captures, and recordings are written in the background. Quitting waits for them.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard EditorController.prepareToQuit() else { return .terminateCancel }
        Task {
            await ScreenRecorder.shared.finishSaving()
            await LibraryStore.shared.finishWriting()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

/// The app lives in the menu bar. While a real window is open it also gets a Dock icon and menus.
enum DockPresence {
    private static var windows = Set<ObjectIdentifier>()
    static func track(_ window: NSWindow) {
        let id = ObjectIdentifier(window)
        guard windows.insert(id).inserted else { return }
        NSApp.setActivationPolicy(.regular)
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated {
                windows.remove(id)
                if windows.isEmpty { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }
}
