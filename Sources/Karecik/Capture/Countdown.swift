import AppKit
import Carbon.HIToolbox
import KarecikKit
import SwiftUI

/// Waits before a delayed capture. The rest of the screen stays usable, so menus can be opened
/// and windows arranged. Esc or a click on the ring cancels.
final class Countdown {
    static let ringSize = CGSize(width: 88, height: 88)
    private var panels: [NSPanel] = []
    private var escape: EscapeKey?
    private var timer: Task<Void, Never>?
    private var continuation: CheckedContinuation<Bool, Never>?

    /// False when cancelled.
    func run(seconds: Int, near area: ScreenArea, on display: Display) async -> Bool {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                if Task.isCancelled { finish(false) } else { open(seconds: seconds, area: area, display: display) }
            }
        } onCancel: {
            Task { @MainActor in self.finish(false) }
        }
    }

    private func open(seconds: Int, area: ScreenArea, display: Display) {
        let geometry = display.geometry
        let ring = Placement.beside(area.rect, size: Self.ringSize, bounds: geometry.bounds)
        let outline = area.rect.insetBy(dx: -4, dy: -4)
        let outlinePanel = Self.panel(geometry.global(outline), AreaOutline())
        outlinePanel.ignoresMouseEvents = true
        let ringPanel = Self.panel(geometry.global(ring), CountdownRing(seconds: seconds, start: Date()) { [weak self] in self?.finish(false) })
        panels = [outlinePanel, ringPanel]
        panels.forEach { $0.orderFrontRegardless() }
        escape = EscapeKey { [weak self] in self?.finish(false) }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.finish(true) }
        }
    }

    private func finish(_ completed: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        timer?.cancel()
        escape?.stop()
        escape = nil
        panels.forEach { $0.orderOut(nil); $0.close() }
        panels = []
        continuation.resume(returning: completed)
    }

    private static func panel(_ frame: CGRect, _ content: some View) -> NSPanel {
        let host = FirstMouseHost(rootView: content)
        host.safeAreaRegions = []
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.contentView = host
        panel.setFrame(frame, display: false)
        return panel
    }
}

/// The ring must react to the first click although Karecik is not the active app.
private final class FirstMouseHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct CountdownRing: View {
    let seconds: Int
    let start: Date
    /// For snapshots.
    var now: Date?
    let cancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : nil)) { timeline in
            let elapsed = max(0, (now ?? timeline.date).timeIntervalSince(start))
            let left = max(1, Int((Double(seconds) - elapsed).rounded(.up)))
            let shown = reduceMotion ? elapsed.rounded(.down) : elapsed
            ring(left: left, fraction: max(0, 1 - shown / Double(max(seconds, 1))))
        }
        .contentShape(Circle())
        .onTapGesture(perform: cancel)
        .help("Cancel (Esc)")
        .accessibilityElement()
        .accessibilityLabel("Cancel the delayed capture")
        .accessibilityAddTraits(.isButton)
    }

    private func ring(left: Int, fraction: Double) -> some View {
        ZStack {
            Circle().fill(Theme.ink.opacity(0.92))
            Circle().stroke(.white.opacity(0.14), lineWidth: 4).padding(8)
            Circle().trim(from: 0, to: fraction)
                .stroke(Theme.ember, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(8)
            VStack(spacing: 0) {
                Text("\(left)").font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reduceMotion ? nil : Theme.snap, value: left)
                Text("esc").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white)
        }
        .padding(4)
    }
}

/// Keeps the chosen area in view during the countdown. Drawn outside of it.
struct AreaOutline: View {
    var body: some View {
        Rectangle().strokeBorder(.black.opacity(0.35), lineWidth: 3)
            .overlay(Rectangle().inset(by: 1).stroke(style: StrokeStyle(lineWidth: 1, dash: [6, 4])).foregroundStyle(.white))
    }
}

/// Esc until `stop`, while another app has the keyboard. Carbon hotkeys need no permission.
final class EscapeKey {
    private static let signature: OSType = 0x4B726563 // "Krec"
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(_ action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let context, id.signature == EscapeKey.signature else { return OSStatus(eventNotHandledErr) }
            let key = Unmanaged<EscapeKey>.fromOpaque(context).takeUnretainedValue()
            // The action may release this object, so leave the handler first.
            MainActor.assumeIsolated {
                let action = key.action
                DispatchQueue.main.async { action() }
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: Self.signature, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    /// Gives Esc back to other apps. Must be called: the system does not know when this object goes away.
    func stop() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil; handler = nil
    }
}
