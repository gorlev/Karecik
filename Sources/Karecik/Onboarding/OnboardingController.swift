import AppKit
import SwiftUI

final class OnboardingController {
    static let size = CGSize(width: 760, height: 520)
    private static var window: NSWindow?

    static var snapshots: [Snapshot] {
        func shot(_ name: String, _ step: OnboardingModel.Step, at time: Double, granted: Bool = false, alone: Bool = false,
                  demo: Bool = false, keys: KeyWatcher = KeyWatcher()) -> Snapshot {
            Snapshot("welcome-\(name)", size: size) {
                OnboardingView(model: OnboardingModel(steps: alone ? [step] : OnboardingModel.Step.allCases, step: step,
                                                      granted: granted, frozen: time, showsDemoCapture: demo, keys: keys))
            }
        }
        return [0.35, 0.8, 1.15, 1.5, 1.86, 2.1].enumerated().map { shot("1-hello-frame\($0.offset + 1)", .welcome, at: $0.element) } + [
            shot("1-hello", .welcome, at: 10),
            shot("2-permission", .permission, at: 0.4),
            shot("2-permission-switching", .permission, at: 1.75),
            shot("2-permission-granted", .permission, at: 3, granted: true),
            shot("2-permission-alone", .permission, at: 3, alone: true),
            shot("3-try", .tryIt, at: 1.3),
            shot("3-try-captured", .tryIt, at: 1.3, demo: true),
            shot("4-keys", .keys, at: 0),
            shot("4-keys-pressed", .keys, at: 0, keys: KeyWatcher(holding: AppAction.captureArea.defaultHotkey)),
        ]
    }

    static func show() {
        // After "Relaunch" the tour continues where it was.
        let saved = OnboardingModel.Step(rawValue: UserDefaults.standard.integer(forKey: OnboardingModel.resumeKey)) ?? .welcome
        open(OnboardingModel(steps: OnboardingModel.Step.allCases, step: saved))
    }

    /// Only the Screen Recording step, when a capture was asked for without permission.
    static func showPermission() { open(OnboardingModel(steps: [.permission], step: .permission)) }

    private static func open(_ model: OnboardingModel) {
        if let window { NSApp.activate(); window.makeKeyAndOrderFront(nil); return }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = String(localized: "Welcome to Karecik")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { window.standardWindowButton(button)?.isHidden = true }
        window.isReleasedWhenClosed = false
        window.animationBehavior = .documentWindow
        model.close = { [weak window] in window?.close() }
        let host = NSHostingView(rootView: OnboardingView(model: model))
        host.sizingOptions = []
        host.safeAreaRegions = []
        window.contentView = host
        window.setContentSize(size)
        window.center()
        self.window = window
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated { 
                model.keys.stop()
                self.window?.contentView = nil
                self.window = nil
            }
        }
        DockPresence.track(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
