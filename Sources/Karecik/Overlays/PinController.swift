import AppKit
import KarecikKit
import SwiftUI

/// One floating picture that stays above other windows, on every Space.
final class PinController: NSObject {
    private(set) static var pins: [PinController] = []

    let image: CGImage
    let scale: CGFloat
    private(set) var clickThrough = false

    private let panel: FloatingPanel
    private let view: PinView
    private let state = PinState()
    private let natural: CGSize
    private var readoutTask: Task<Void, Never>?

    /// Floating picture above all windows. `rect` in AppKit screen coordinates, nil centers it.
    static func pin(_ image: CGImage, scale: CGFloat, at rect: CGRect?) {
        let screen = NSScreen.screens.first { rect?.intersects($0.frame) == true }
            ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        var frame = PinGeometry.initialFrame(image: CGSize(width: image.width, height: image.height), scale: scale,
                                             at: rect, screen: screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900))
        // New pins without a place step aside so they do not hide each other.
        if rect == nil { frame = frame.offsetBy(dx: CGFloat(pins.count % 6) * 24, dy: CGFloat(pins.count % 6) * -24) }
        let pin = PinController(image: image, scale: scale, frame: frame)
        pins.append(pin)
        pin.appear()
    }

    static func closeAll() { pins.forEach { $0.close() } }

    static func setClickThrough(_ on: Bool) { pins.forEach { $0.setClickThrough(on) } }

    private init(image: CGImage, scale: CGFloat, frame: CGRect) {
        self.image = image
        self.scale = scale
        natural = CGSize(width: CGFloat(image.width) / max(scale, 1), height: CGFloat(image.height) / max(scale, 1))
        panel = FloatingPanel(frame: frame)
        view = PinView(image: image)
        super.init()
        panel.takesKeys = true
        panel.hasShadow = true
        panel.contentView = view
        view.pin = self
        addControls()
    }

    private func addControls() {
        func place<V: View>(_ content: V, size: CGSize, x: NSLayoutXAxisAnchor, y: NSLayoutYAxisAnchor,
                            _ constraint: (NSView) -> [NSLayoutConstraint], hover: Bool = true) {
            let host = FirstMouseHostingView(rootView: content)
            host.sizingOptions = []
            host.translatesAutoresizingMaskIntoConstraints = false
            host.alphaValue = hover ? 0 : 1
            view.addSubview(host)
            NSLayoutConstraint.activate(constraint(host) + [
                host.widthAnchor.constraint(equalToConstant: size.width),
                host.heightAnchor.constraint(equalToConstant: size.height),
            ])
            if hover { view.controls.append(host) }
        }
        let inset = Theme.s2
        place(PinButton(symbol: "xmark", label: "Close", help: "Close (esc or double click)") { [weak self] in self?.close() },
              size: CGSize(width: 26, height: 26), x: view.leadingAnchor, y: view.topAnchor, { [view] in
            [$0.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: inset),
             $0.topAnchor.constraint(equalTo: view.topAnchor, constant: inset)]
        })
        place(PinActionBar(copy: { [weak self] in self?.copyImage() }, edit: { [weak self] in self?.edit() }),
              size: CGSize(width: 56, height: 26), x: view.trailingAnchor, y: view.topAnchor, { [view] in
            [$0.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -inset),
             $0.topAnchor.constraint(equalTo: view.topAnchor, constant: inset)]
        })
        place(PinOpacityControl(state: state), size: CGSize(width: 132, height: 26),
              x: view.centerXAnchor, y: view.bottomAnchor, { [view] in
            [$0.centerXAnchor.constraint(equalTo: view.centerXAnchor),
             $0.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset)]
        })
        place(PinReadout(state: state), size: CGSize(width: 96, height: 26),
              x: view.centerXAnchor, y: view.centerYAnchor, { [view] in
            [$0.centerXAnchor.constraint(equalTo: view.centerXAnchor),
             $0.centerYAnchor.constraint(equalTo: view.centerYAnchor)]
        }, hover: false)
        observeOpacity()
        fitControls()
    }

    /// The slider and the scroll wheel both write `state.opacity`.
    private func observeOpacity() {
        withObservationTracking {
            panel.alphaValue = state.opacity
        } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.observeOpacity() } }
        }
    }

    /// Small pins only have room for the close button.
    private func fitControls() {
        let size = panel.frame.size
        for (index, control) in view.controls.enumerated() where index > 0 {
            control.isHidden = size.width < 150 || size.height < (index == 2 ? 80 : 44)
        }
    }

    private func appear() {
        let target = panel.frame
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { panel.orderFrontRegardless(); return }
        panel.setFrame(target.insetBy(dx: target.width * 0.03, dy: target.height * 0.03), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.4, 0.4, 1)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = state.opacity
        }
    }

    func close() {
        readoutTask?.cancel()
        panel.orderOut(nil)
        Self.pins.removeAll { $0 === self }
    }

    func setClickThrough(_ on: Bool) {
        clickThrough = on
        panel.ignoresMouseEvents = on
        if on { view.showControls(false) }
    }

    func resize(by factor: CGFloat) {
        let frame = PinGeometry.resized(panel.frame, by: factor, around: NSEvent.mouseLocation, natural: natural)
        panel.setFrame(frame, display: true)
        fitControls()
        show(Double(frame.width / natural.width).formatted(.percent.precision(.fractionLength(0))))
    }

    func actualSize() {
        let frame = panel.frame
        resize(by: natural.width / frame.width)
    }

    func fade(by delta: Double) {
        state.opacity = PinGeometry.fade(state.opacity, by: delta)
        show(Double(state.opacity).formatted(.percent.precision(.fractionLength(0))))
    }

    func nudge(dx: CGFloat, dy: CGFloat) {
        panel.setFrameOrigin(CGPoint(x: panel.frame.minX + dx, y: panel.frame.minY + dy))
    }

    func copyImage() {
        Exporter.copy(Shot(base: image, scale: scale))
        Toast.show(String(localized: "Copied"), symbol: "checkmark")
    }

    func save() {
        if let url = Exporter.save(Shot(base: image, scale: scale)) {
            Toast.show(String(localized: "Saved"), detail: url.lastPathComponent, symbol: "checkmark")
        } else {
            Toast.show(String(localized: "Could not save"), symbol: "exclamationmark.triangle")
        }
    }

    func edit() {
        EditorController.open(Shot(base: image, scale: scale))
        close()
    }

    private func show(_ text: String) {
        state.readout = text
        readoutTask?.cancel()
        readoutTask = Task {
            try? await Task.sleep(for: .seconds(0.8))
            if !Task.isCancelled { state.readout = nil }
        }
    }

    static var snapshots: [Snapshot] {
        let size = CGSize(width: 520, height: 340)
        return [Snapshot("pin-hover", size: size) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                Image(decorative: SampleArt.image(.chart, width: 800, height: 500), scale: 2)
                    .resizable()
                    .frame(width: 400, height: 250)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.black.opacity(0.18)))
                    .overlay(alignment: .topLeading) { PinButton(symbol: "xmark", label: "Close", help: "Close", action: {}).padding(Theme.s2) }
                    .overlay(alignment: .topTrailing) { PinActionBar(copy: {}, edit: {}).padding(Theme.s2) }
                    .overlay(alignment: .bottom) { PinOpacityControl(state: PinState()).padding(Theme.s2) }
                    .overlay { Text("125%").hud() }
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
            }
        }]
    }
}
