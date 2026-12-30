import AppKit
import Observation

/// The little frame in the menu bar. A click opens the menu, or stops a running recording.
final class StatusItem: NSObject {
    static let shared = StatusItem()
    private var item: NSStatusItem?
    /// Kept after closing: the chosen item is its own target and may fire a moment later.
    private var openMenu: NSMenu?
    private var clock: Timer?
    private var recordingStart: Date?
    private var blinkTask: Task<Void, Never>?

    func install() {
        withObservationTracking {
            sync(visible: AppSettings.shared.showMenuBarIcon, recording: ScreenRecorder.shared.isRecording)
        } onChange: {
            Task { @MainActor in StatusItem.shared.install() }
        }
    }

    /// The brackets snap shut and open again. Called after each capture.
    func blink() {
        guard let button = item?.button, recordingStart == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        blinkTask?.cancel()
        blinkTask = Task {
            for frame in Self.blinkFrames {
                button.image = frame
                try? await Task.sleep(for: .milliseconds(16))
                if Task.isCancelled { return }
            }
            button.image = Self.icon
        }
    }

    private static let icon = BrandMark.image()
    private static let blinkFrames: [NSImage] = (0...24).map { i in
        let t = Double(i) / 60
        let shut = t < 0.08 ? Motion.easeIn(t / 0.08) : 1 - Motion.overshoot(Motion.ramp(t, 0.12, 0.4))
        return BrandMark.image(pose: BrandPose(blink: shut))
    }

    private func sync(visible: Bool, recording: Bool) {
        // Without an icon there would be no visible way to stop a recording.
        guard visible || recording else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        if item == nil {
            let new = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            new.autosaveName = "Karecik"
            new.button?.target = self
            new.button?.action = #selector(clicked)
            new.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
            new.button?.image = Self.icon
            item = new
        }
        setRecording(recording)
    }

    private func setRecording(_ on: Bool) {
        guard let button = item?.button, on != (recordingStart != nil) else { return }
        clock?.invalidate()
        blinkTask?.cancel()
        if on {
            recordingStart = Date()
            button.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: String(localized: "Stop recording"))
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            button.toolTip = String(localized: "Stop recording")
            showElapsed()
            let timer = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { StatusItem.shared.showElapsed() } }
            RunLoop.main.add(timer, forMode: .common)
            clock = timer
        } else {
            recordingStart = nil
            clock = nil
            button.title = ""
            button.image = Self.icon
            button.imagePosition = .imageOnly
            button.toolTip = nil
        }
    }

    private func showElapsed() {
        guard let recordingStart else { return }
        item?.button?.title = " " + Self.elapsed(Date().timeIntervalSince(recordingStart))
    }

    /// 0:07, 12:40, 1:02:03
    static func elapsed(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let tail = String(format: "%02d", s % 60)
        return s < 3600 ? "\(s / 60):\(tail)" : "\(s / 3600):\(String(format: "%02d", s / 60 % 60)):\(tail)"
    }

    @objc private func clicked() {
        if ScreenRecorder.shared.isRecording, NSApp.currentEvent?.type != .rightMouseDown {
            ScreenRecorder.shared.toggle()
            return
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        fill(menu)
        openMenu = menu
        // Assigned only while open, so the next click reaches `clicked` again.
        item?.menu = menu
        item?.button?.performClick(nil)
        item?.menu = nil
    }

    private func fill(_ menu: NSMenu) {
        var items: [NSMenuItem?] = []
        if !Permissions.screenRecording {
            items += [ActionMenuItem(String(localized: "Allow Screen Recording…"), symbol: "lock.open") { OnboardingController.showPermission() }, nil]
        }
        items += [
            ActionMenuItem(.captureArea), ActionMenuItem(.captureScreen), ActionMenuItem(.captureWindow),
            ActionMenuItem(.captureScrolling), ActionMenuItem(.captureRepeat), delayMenu(),
            nil,
            record(), ActionMenuItem(.recognizeText), ActionMenuItem(.pickColor),
            nil,
            recentMenu(), ActionMenuItem(.showLibrary), ActionMenuItem(.openFile), ActionMenuItem(.openClipboard),
            nil,
            ActionMenuItem(.pinClipboard),
        ]
        if PinController.pins.contains(where: \.clickThrough) {
            // Pins that let clicks through cannot be clicked, so the way back is here.
            items.append(ActionMenuItem(String(localized: "Make Pins Clickable"), symbol: "cursorarrow.click") { PinController.setClickThrough(false) })
        }
        if !PinController.pins.isEmpty {
            items.append(ActionMenuItem(String(localized: "Close All Pins"), symbol: "pin.slash") { PinController.closeAll() })
        }
        items += [
            nil,
            ActionMenuItem(.showSettings, key: ","),
            ActionMenuItem(String(localized: "Quit Karecik"), symbol: "power", key: "q") { NSApp.terminate(nil) },
        ]
        items.forEach { menu.addItem($0 ?? .separator()) }
    }

    private func record() -> NSMenuItem {
        guard ScreenRecorder.shared.isRecording else { return ActionMenuItem(.recordScreen) }
        return ActionMenuItem(String(localized: "Stop Recording"), symbol: "stop.circle") { Coordinator.shared.run(.recordScreen) }
    }

    private func delayMenu() -> NSMenuItem {
        let menu = NSMenu(AppAction.captureDelayed.title, items: [3, 5, 10].map { seconds in
            let item = ActionMenuItem(String(localized: "In \(seconds) Seconds")) {
                AppSettings.shared.delaySeconds = seconds
                Coordinator.shared.run(.captureDelayed)
            }
            item.state = AppSettings.shared.delaySeconds == seconds ? .on : .off
            return item
        })
        let item = menu.asItem
        item.image = NSImage(systemSymbolName: AppAction.captureDelayed.symbol, accessibilityDescription: nil)
        return item
    }

    private func recentMenu() -> NSMenuItem {
        let recent = LibraryStore.shared.items.prefix(8)
        let menu = NSMenu(String(localized: "Recent Captures"), items: recent.map { entry in
            let when = entry.date.formatted(.relative(presentation: .named))
            let item = ActionMenuItem([entry.appName, when].compactMap { $0 }.joined(separator: ", ")) { LibraryStore.shared.open(entry) }
            item.image = LibraryStore.shared.thumbnail(for: entry).map(Self.menuPicture)
            return item
        })
        let item = menu.asItem
        item.image = NSImage(systemSymbolName: "clock", accessibilityDescription: nil)
        item.isEnabled = !recent.isEmpty
        return item
    }

    /// Same box for every picture, so the titles line up.
    private static func menuPicture(_ picture: NSImage) -> NSImage {
        NSImage(size: NSSize(width: 48, height: 32), flipped: false) { box in
            let shape = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
            shape.addClip()
            let size = picture.size
            guard size.width > 0, size.height > 0 else { return false }
            let fill = max(box.width / size.width, box.height / size.height)
            let drawn = NSSize(width: size.width * fill, height: size.height * fill)
            picture.draw(in: NSRect(x: box.midX - drawn.width / 2, y: box.maxY - drawn.height, width: drawn.width, height: drawn.height))
            NSColor.labelColor.withAlphaComponent(0.15).setStroke()
            shape.lineWidth = 1
            shape.stroke()
            return true
        }
    }
}
