import AppKit
import SwiftUI

/// Short confirmation near the bottom of the active screen.
enum Toast {
    private static let model = ToastModel()
    private static var panel: NSPanel?
    private static var dismissal: Task<Void, Never>?
    private static let size = CGSize(width: 520, height: 96)

    static func show(_ title: String, detail: String? = nil, symbol: String? = nil, color: NSColor? = nil) {
        let message = ToastMessage(title: title, detail: detail, symbol: symbol, color: color)
        let panel = panel ?? makePanel()
        Self.panel = panel

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrame(CGRect(x: area.midX - size.width / 2, y: area.minY + 24, width: size.width, height: size.height),
                           display: true)
        }
        panel.orderFrontRegardless()
        withAnimation(animation) { model.message = message }

        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: [title, message.detail].compactMap { $0 }.joined(separator: ", "),
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])

        dismissal?.cancel()
        dismissal = Task {
            try? await Task.sleep(for: .seconds(message.detail == nil ? 1.6 : 2.6))
            guard !Task.isCancelled else { return }
            withAnimation(animation) { model.message = nil }
            try? await Task.sleep(for: .seconds(0.4))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private static var animation: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeOut(duration: 0.15) : Theme.snap
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = NSHostingView(rootView: ToastHost(model: model))
        return panel
    }

    static var snapshots: [Snapshot] {
        let size = CGSize(width: 520, height: 96)
        func shot(_ name: String, _ message: ToastMessage) -> Snapshot {
            Snapshot(name, size: size) {
                ZStack { Color(nsColor: .underPageBackgroundColor); ToastCapsule(message: message) }
            }
        }
        return [
            shot("toast-simple", ToastMessage(title: String(localized: "Copied"), symbol: "checkmark")),
            shot("toast-detail", ToastMessage(title: String(localized: "Text copied"), detail: "Invoice 2041\nDue on 14 March, payable by bank transfer to the account on file.", symbol: "text.viewfinder")),
            shot("toast-color", ToastMessage(title: String(localized: "Color copied"), detail: "#FF4F1F", color: Theme.emberNS)),
        ]
    }
}

struct ToastMessage: Equatable {
    var id = UUID()
    var title: String
    var detail: String?
    var symbol: String?
    var color: NSColor?

    init(title: String, detail: String? = nil, symbol: String? = nil, color: NSColor? = nil) {
        self.title = title
        // One line; recognized text arrives with many.
        let line = detail?.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        self.detail = line?.isEmpty == false ? String(line!.prefix(120)) : nil
        self.symbol = symbol
        self.color = color
    }
}

@Observable
private final class ToastModel {
    var message: ToastMessage?
}

private struct ToastHost: View {
    let model: ToastModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            if let message = model.message {
                ToastCapsule(message: message)
                    .id(message.id)
                    .transition(reduceMotion ? .opacity
                        : .asymmetric(insertion: .offset(y: 16).combined(with: .scale(scale: 0.9)).combined(with: .opacity),
                                      removal: .scale(scale: 0.96).combined(with: .opacity)))
            }
        }
        .padding(.bottom, Theme.s4)
    }
}

struct ToastCapsule: View {
    let message: ToastMessage

    var body: some View {
        HStack(spacing: Theme.s3) {
            if let color = message.color {
                Circle().fill(Color(nsColor: color))
                    .frame(width: 24, height: 24)
                    .overlay(Circle().strokeBorder(.white.opacity(0.35)))
            } else if let symbol = message.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ember)
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(message.title).font(.system(size: 13, weight: .semibold))
                if let detail = message.detail {
                    Text(detail).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.62))
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
        }
        .foregroundStyle(.white)
        .padding(.leading, message.symbol == nil && message.color == nil ? Theme.s4 : Theme.s3)
        .padding(.trailing, Theme.s4)
        .frame(minHeight: 44)
        .frame(maxWidth: 400)
        .fixedSize(horizontal: true, vertical: true)
        .background(Theme.ink.opacity(0.94), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }
}
