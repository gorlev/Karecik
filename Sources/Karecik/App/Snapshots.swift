import AppKit
import SwiftUI

/// Off-screen renders of the app's screens, for reviews and the README.
struct Snapshot {
    var name: String
    var size: CGSize
    var view: () -> NSView
    init(_ name: String, size: CGSize, view: @escaping () -> NSView) { self.name = name; self.size = size; self.view = view }
    init(_ name: String, size: CGSize, @ViewBuilder content: @escaping () -> some View) {
        self.init(name, size: size, view: { NSHostingView(rootView: content()) })
    }
}

enum Snapshots {
    static let isRunning = CommandLine.arguments.contains("--snapshot")
    static var all: [Snapshot] {
        EditorController.snapshots + CaptureService.snapshots + ScreenRecorder.snapshots + ScrollCapture.snapshots
            + LibraryController.snapshots + PinController.snapshots + PreviewThumbnail.snapshots + Toast.snapshots
            + OnboardingController.snapshots + SettingsController.snapshots
    }

    static func run(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["ONLY"]
        for snapshot in all where only.map({ snapshot.name.hasPrefix($0) }) ?? true {
            for dark in [false, true] {
                let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: snapshot.size),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.backgroundColor = .windowBackgroundColor
                let view = snapshot.view()
                view.frame = CGRect(origin: .zero, size: snapshot.size)
                window.contentView = view
                window.orderBack(nil)
                // Let SwiftUI lay out and run short animations.
                RunLoop.main.run(until: Date().addingTimeInterval(0.6))
                view.layoutSubtreeIfNeeded()
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(snapshot.size.width * 2), pixelsHigh: Int(snapshot.size.height * 2),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                rep.size = snapshot.size
                view.cacheDisplay(in: view.bounds, to: rep)
                let file = folder.appendingPathComponent("\(snapshot.name)-\(dark ? "dark" : "light").png")
                try? rep.representation(using: .png, properties: [:])?.write(to: file)
                print(file.path)
                window.close()
            }
        }
    }
}
