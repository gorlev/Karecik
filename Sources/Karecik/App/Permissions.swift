import AppKit
import ApplicationServices
import AVFoundation

enum Permissions {
    enum Pane: String {
        case screenRecording = "Privacy_ScreenCapture", accessibility = "Privacy_Accessibility", microphone = "Privacy_Microphone"
    }

    /// The system answer can stay "no" until the app restarts. Titles of other apps' windows are
    /// only readable with the permission, so they reveal a switch that was just turned on.
    static var screenRecording: Bool { CGPreflightScreenCaptureAccess() || canReadWindowTitles }
    static var accessibility: Bool { AXIsProcessTrusted() }
    static var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }

    static func requestScreenRecording() { CGRequestScreenCaptureAccess() }

    static func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
    static func openSettings(_ pane: Pane) { openSettings(pane.rawValue) }

    /// Starts a second copy and quits this one. macOS applies some permissions only at launch.
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, _ in
            guard app != nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    private static var canReadWindowTitles: Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let own = ProcessInfo.processInfo.processIdentifier
        return windows.contains {
            $0[kCGWindowLayer as String] as? Int == 0 && $0[kCGWindowOwnerPID as String] as? Int32 != own
                && ($0[kCGWindowName as String] as? String)?.isEmpty == false
        }
    }
}
