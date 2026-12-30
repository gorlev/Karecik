import AppKit
import KarecikKit

/// One run of the overlay on all displays, from the hotkey to a choice or a cancel.
///
/// Every way out goes through `finish`, which takes everything down and resumes the caller once.
final class OverlaySession {
    struct Surface { let display: Display; let panel: OverlayPanel; let view: OverlayView }

    let mode: OverlayMode
    var settings: AppSettings { .shared }
    private let feed: OverlayFeed
    private(set) var surfaces: [Surface] = []
    private var continuation: CheckedContinuation<OverlayResult?, Never>?
    private var finished = false
    /// Works while another app still has the keyboard, so the overlay can always be left.
    private var escape: EscapeKey?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    // Input state, used by OverlaySession+Input.
    /// AppKit global. Ours, not the system's: it moves slower with Command held and by single pixels with the arrows.
    var cursor = NSEvent.mouseLocation
    var isSlow = false
    var isZoomed = false
    var pressed: (surface: Surface, pixel: CGPoint, point: CGPoint)?
    var drag: SelectionDrag?
    var windows: [WindowInfo] = []
    var collected: [RGBA] = []
    var showsHints: Bool
    var copiedUntil = Date.distantPast
    private var icons: [pid_t: NSImage] = [:]

    init(mode: OverlayMode, feed: OverlayFeed) {
        self.mode = mode
        self.feed = feed
        showsHints = HintCounter.shouldShow
    }

    /// Shows the overlay and waits for a choice. nil when cancelled.
    func run() async -> OverlayResult? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                if Task.isCancelled || finished { finish(nil) } else { open() }
            }
        } onCancel: {
            Task { @MainActor in self.finish(nil) }
        }
    }

    func finish(_ result: OverlayResult?) {
        finished = true
        guard let continuation else { return }
        self.continuation = nil
        feed.stop()
        escape?.stop()
        escape = nil
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        for surface in surfaces {
            surface.view.input = nil
            surface.panel.orderOut(nil)
            surface.panel.close()
        }
        surfaces = []
        NSCursor.arrow.set()
        continuation.resume(returning: result)
    }

    private func open() {
        windows = WindowList.onScreen()
        surfaces = feed.displays.map { display in
            let view = OverlayView(geometry: display.geometry)
            view.input = self
            return Surface(display: display, panel: OverlayPanel(frame: display.geometry.frame, content: view), view: view)
        }
        guard !surfaces.isEmpty else { finish(nil); return }
        escape = EscapeKey { [weak self] in self?.cancel() }
        HintCounter.count()
        update()
        for surface in surfaces {
            surface.panel.orderFrontRegardless()
            surface.panel.makeFirstResponder(surface.view)
        }
        CATransaction.flush()
        observe()
        feed.start { [weak self] display, picture, isFrozen in
            guard let self, let surface = surfaces.first(where: { $0.display == display }) else { return }
            if isFrozen { surface.view.freeze(picture.image) } else { surface.view.show(picture) }
            // Without a new sample, or every sample would ask for the next one.
            update(samples: false)
        }
        // Asks for the first live sample, before the mouse moves.
        update()
        // Taking the keyboard closes popovers in other apps, so let the pictures be taken first.
        if feed.freezes {
            Task { [weak self, feed] in
                await feed.waitUntilFrozen(atMost: .milliseconds(350))
                self?.takeKeys()
            }
        } else { takeKeys() }
    }

    private func observe() {
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ work: @escaping (OverlaySession) -> Void) {
            observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { work(self) } }
            }))
        }
        // Also sent for brightness and color changes, which do no harm.
        on(.default, NSApplication.didChangeScreenParametersNotification) { if Display.all != $0.feed.displays { $0.finish(nil) } }
        on(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) {
            if !$0.feed.freezes { $0.windows = WindowList.onScreen(); $0.update() }
        }
    }

    func takeKeys() {
        guard !finished, !surfaces.contains(where: { $0.panel.isKeyWindow }) else { return }
        (activeSurface ?? surfaces.first)?.panel.makeKey()
    }

    /// The display under the cursor, or the one a drag belongs to.
    var activeSurface: Surface? {
        pressed?.surface ?? surfaces.first { $0.display.geometry.contains(cursor) }
    }

    // MARK: Showing state

    func update(samples: Bool = true) {
        let active = activeSurface
        for surface in surfaces {
            surface.view.render(surface.display == active?.display ? state(for: surface) : OverlayState(mode: mode))
        }
        if samples, let active, !feed.freezes, settings.showLoupe || isZoomed { feed.sample(active.display, around: pixel(on: active)) }
    }

    func pixel(on surface: Surface) -> CGPoint { surface.display.geometry.pixel(at: cursor) }

    private func state(for surface: Surface) -> OverlayState {
        let geometry = surface.display.geometry, pixel = pixel(on: surface)
        var state = OverlayState(mode: mode, cursor: pixel, showsHints: showsHints, collected: collected)
        if let drag {
            let rect = geometry.points(drag.rect)
            state.selection = rect
            state.anchor = CGPoint(x: drag.anchor.x / geometry.scale, y: drag.anchor.y / geometry.scale)
            state.sizeText = Self.sizeText(drag.rect.size, scale: settings.measureInPixels ? 1 : geometry.scale)
        } else if let window = hoveredWindow {
            let rect = geometry.aligned(geometry.local(window.frame))
            if !rect.isEmpty {
                state.hover = .init(rect: rect, appName: window.appName, title: window.title, pid: window.pid, icon: icon(of: window.pid))
            }
        }
        state.loupe = mode == .color ? (isZoomed ? .pickerZoomed : .picker)
            : isZoomed ? .zoomed : settings.showLoupe && mode != .window ? .normal : nil
        if state.loupe != nil, let color = surface.view.picture?.color(at: pixel) {
            state.readout = .init(color: color, text: ColorText.string(color, settings.colorFormat),
                                  name: mode == .color ? LocalizedName.color(ColorNames.name(for: color)) : nil, copied: copiedUntil > Date())
        }
        return state
    }

    /// "640 × 400". Half points are real on Retina displays, so they show.
    static func sizeText(_ pixels: CGSize, scale: CGFloat) -> String {
        let format = FloatingPointFormatStyle<Double>.number.grouping(.never).precision(.fractionLength(0...1))
        return "\(Double(pixels.width / scale).formatted(format)) × \(Double(pixels.height / scale).formatted(format))"
    }

    var hoveredWindow: WindowInfo? { mode == .color ? nil : WindowList.topmost(at: cursor, in: windows) }

    private func icon(of pid: pid_t) -> NSImage? {
        if let icon = icons[pid] { return icon }
        let icon = NSRunningApplication(processIdentifier: pid)?.icon
        icons[pid] = icon
        return icon
    }
}

/// The hint bar introduces itself a few times, then waits for "?".
enum HintCounter {
    private static let key = "overlayHintUses"
    static var shouldShow: Bool { UserDefaults.standard.integer(forKey: key) < 4 }
    static func count() {
        let uses = UserDefaults.standard.integer(forKey: key)
        if uses < 4 { UserDefaults.standard.set(uses + 1, forKey: key) }
    }
}
