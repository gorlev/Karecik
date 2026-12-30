import AppKit
import KarecikKit
import SwiftUI

/// The card that springs into the bottom left corner after a capture.
final class PreviewThumbnail {
    private static var stack: [PreviewThumbnail] = []
    private static let limit = 4
    private static let margin: CGFloat = 24, spacing: CGFloat = 12

    private let capture: Capture
    private let item: LibraryItem?
    private let size: CGSize
    private let state = PreviewCardState()
    private let panel: FloatingPanel
    private let screen: CGRect
    private var timer: Task<Void, Never>?
    private var gone = false

    static func show(_ capture: Capture, item: LibraryItem?) {
        let card = PreviewThumbnail(capture, item: item)
        stack.insert(card, at: 0)
        stack.dropFirst(limit).forEach { $0.dismiss() }
        restack()
        card.panel.orderFrontRegardless()
        DispatchQueue.main.async { MainActor.assumeIsolated { card.state.shown = true } }
        card.startTimer()
    }

    private init(_ capture: Capture, item: LibraryItem?) {
        self.capture = capture
        self.item = item
        size = PreviewCard<EmptyView>.size(for: capture.image)
        let found = capture.screenRect.flatMap { rect in
            NSScreen.screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) }
        } ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        screen = found?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        // The margin leaves room for the shadow and the hover lift.
        panel = FloatingPanel(frame: CGRect(x: 0, y: 0, width: size.width + Self.margin * 2, height: size.height + Self.margin * 2))
        panel.level = .statusBar
        panel.hasShadow = false
        panel.contentView = FirstMouseHostingView(rootView: card)
    }

    private var card: some View {
        PreviewCard(image: capture.image, size: size, state: state, actions: actions) { [weak self] in
            CardCatcher(click: { self?.edit() },
                        hover: { self?.hover($0) },
                        swipe: { self?.swipe($0, ended: $1) },
                        file: { self.flatMap { Exporter.temporaryFile($0.capture.shot) } },
                        dropped: { self?.dismiss() })
        }
        .padding(Self.margin)
    }

    private var actions: PreviewCardActions {
        var actions = PreviewCardActions()
        actions.copy = { [weak self] in
            guard let self else { return }
            Exporter.copy(capture.shot)
            finish(.copy)
        }
        actions.save = { [weak self] in
            guard let self else { return }
            if Exporter.save(capture.shot, appName: capture.appName, windowTitle: capture.windowTitle) != nil {
                finish(.save)
            } else {
                Toast.show(String(localized: "Could not save"), symbol: "exclamationmark.triangle")
            }
        }
        actions.edit = { [weak self] in self?.edit() }
        actions.pin = { [weak self] in
            guard let self else { return }
            PinController.pin(capture.image, scale: capture.scale, at: capture.screenRect)
            dismiss()
        }
        actions.copyText = { [weak self] in self?.copyText() }
        if AppSettings.shared.uploadKind != .off { actions.upload = { [weak self] in self?.upload() } }
        actions.close = { [weak self] in self?.dismiss() }
        return actions
    }

    /// Shows the check for a moment, then leaves.
    private func finish(_ done: PreviewCardState.Done) {
        withAnimation(Theme.snap) { state.done = done }
        timer?.cancel()
        timer = Task {
            try? await Task.sleep(for: .seconds(0.9))
            if !Task.isCancelled { dismiss() }
        }
    }

    private func edit() {
        EditorController.open(capture.shot, item: item)
        dismiss()
    }

    private func copyText() {
        let capture = capture
        dismiss()
        Task {
            let result = try? await TextRecognizer.recognize(capture.image)
            let text = result?.string(keepLineBreaks: AppSettings.shared.ocrKeepLineBreaks) ?? ""
            guard !text.isEmpty else { Toast.show(String(localized: "No text found"), symbol: "text.viewfinder"); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            Toast.show(String(localized: "Text copied"), detail: text, symbol: "text.viewfinder")
        }
    }

    private func upload() {
        let shot = capture.shot
        dismiss()
        Toast.show(String(localized: "Uploading…"), symbol: "icloud.and.arrow.up")
        Task {
            do {
                let link = try await Exporter.upload(shot)
                Toast.show(String(localized: "Link copied"), detail: link.absoluteString, symbol: "link")
            } catch {
                Toast.show(String(localized: "Upload failed"), detail: error.localizedDescription, symbol: "exclamationmark.triangle")
            }
        }
    }

    private func hover(_ inside: Bool) {
        // Moving onto a button must not count as leaving.
        let over = inside || panel.frame.insetBy(dx: Self.margin, dy: Self.margin).contains(NSEvent.mouseLocation)
        state.hovered = over
        guard state.done == nil else { return }
        if over { timer?.cancel() } else { startTimer() }
    }

    private func swipe(_ offset: CGFloat, ended: Bool) {
        if !ended {
            state.swipe = offset
        } else if offset < -60 {
            dismiss()
        } else {
            withAnimation(Theme.snap) { state.swipe = 0 }
        }
    }

    private func startTimer() {
        timer?.cancel()
        let seconds = AppSettings.shared.previewSeconds
        guard seconds > 0 else { return }
        timer = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            // The card may be on its way into another app.
            if NSEvent.pressedMouseButtons != 0 { startTimer() } else { dismiss() }
        }
    }

    private func dismiss() {
        guard !gone else { return }
        gone = true
        timer?.cancel()
        state.hovered = false
        state.shown = false
        Self.stack.removeAll { $0 === self }
        Self.restack()
        Task {
            try? await Task.sleep(for: .seconds(0.45))
            panel.orderOut(nil)
        }
    }

    /// Newest at the bottom, older ones pushed up.
    private static func restack() {
        var bottom: [CGFloat: CGFloat] = [:]
        for card in stack {
            let base = bottom[card.screen.minX] ?? card.screen.minY + 16
            let frame = CGRect(x: card.screen.minX + 16 - margin, y: base - margin,
                               width: card.panel.frame.width, height: card.panel.frame.height)
            if card.panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.3
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 1.2, 0.4, 1)
                    card.panel.animator().setFrame(frame, display: true)
                }
            } else {
                card.panel.setFrame(frame, display: true)
            }
            bottom[card.screen.minX] = base + card.size.height + spacing
        }
    }

    static var snapshots: [Snapshot] {
        let canvas = CGSize(width: 320, height: 240)
        func shot(_ name: String, art: SampleArt.Kind, width: Int, height: Int, state: PreviewCardState, upload: Bool = false) -> Snapshot {
            Snapshot(name, size: canvas) {
                let image = SampleArt.image(art, width: width, height: height)
                var actions = PreviewCardActions()
                if upload { actions.upload = {} }
                return ZStack(alignment: .bottomLeading) {
                    Color(nsColor: .underPageBackgroundColor)
                    PreviewCard(image: image, size: PreviewCard<EmptyView>.size(for: image), state: state, actions: actions) { EmptyView() }
                        .padding(Theme.s4)
                }
            }
        }
        return [
            shot("preview-card", art: .browser, width: 960, height: 620, state: PreviewCardState(shown: true)),
            shot("preview-hover", art: .browser, width: 960, height: 620, state: PreviewCardState(shown: true, hovered: true), upload: true),
            shot("preview-copied", art: .code, width: 500, height: 640, state: PreviewCardState(shown: true, hovered: true, done: .copy)),
        ]
    }
}
