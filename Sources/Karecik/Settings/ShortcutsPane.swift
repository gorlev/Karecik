import SwiftUI

struct ShortcutsPane: View {
    @State private var settings = AppSettings.shared
    @State private var center = HotkeyCenter.shared
    @State private var recorder = ShortcutRecorder()
    @State private var asksRestore = false

    private let groups: [(LocalizedStringKey, [AppAction])] = [
        ("Capture", [.captureArea, .captureScreen, .captureWindow, .captureActiveWindow, .captureScrolling, .captureRepeat, .captureDelayed]),
        ("Record and read", [.recordScreen, .recognizeText, .pickColor]),
        ("Open", [.showLibrary, .restoreLast, .openClipboard, .openFile, .pinClipboard, .showSettings]),
    ]

    var body: some View {
        Form {
            ForEach(groups, id: \.1) { title, actions in
                Section(title) { ForEach(actions) { row($0) } }
            }
            Section {
                VStack(alignment: .leading, spacing: Theme.s2) {
                    Text("Prefer ⇧⌘3, ⇧⌘4, and ⇧⌘5?").fontWeight(.medium)
                    Text("macOS keeps them for its own screenshots. Open Keyboard settings, choose Keyboard Shortcuts, then Screenshots, and turn them off. After that you can record them here.")
                        .foregroundStyle(.secondary)
                    Button("Open Keyboard Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                    }
                    .padding(.top, Theme.s1)
                }
                .padding(.vertical, Theme.s1)
            }
            Section {
                Button("Restore default shortcuts…") { asksRestore = true }
                    .disabled(settings.hotkeys == AppSettings.defaultHotkeys)
            }
        }
        .confirmationDialog("Restore the default shortcuts?", isPresented: $asksRestore) {
            Button("Restore") { settings.hotkeys = AppSettings.defaultHotkeys }
        } message: { Text("Shortcuts you recorded are replaced.") }
        .onAppear { center.reload() }
        .onDisappear { recorder.stop() }
    }

    private func row(_ action: AppAction) -> some View {
        LabeledContent {
            ShortcutField(action: action, recorder: recorder)
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title)
                    if recorder.action == action, recorder.needsModifier {
                        Text("Add ⌃, ⌥, or ⌘").font(.callout).foregroundStyle(.secondary)
                    } else if let conflict = center.conflicts[action] {
                        Label(text(for: conflict), systemImage: "exclamationmark.triangle.fill")
                            .labelStyle(.titleAndIcon).font(.callout).foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: action.symbol).foregroundStyle(.secondary).frame(width: 20)
            }
        }
    }

    private func text(for conflict: HotkeyCenter.Conflict) -> String {
        switch conflict {
        case .sameAs(let other): String(localized: "Already used for \(other.title)")
        case .system: String(localized: "macOS uses this shortcut")
        case .otherApp: String(localized: "Another app uses this shortcut")
        }
    }
}

/// Shows a shortcut and records a new one on click.
private struct ShortcutField: View {
    var action: AppAction
    var recorder: ShortcutRecorder
    @State private var settings = AppSettings.shared
    @State private var hovering = false

    var body: some View {
        let recording = recorder.action == action, combo = settings.hotkey(for: action)
        HStack(spacing: Theme.s1) {
            if combo != nil, hovering, !recording {
                Button { settings.hotkeys[action.rawValue] = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.tertiary)
                    .help("Remove shortcut").accessibilityLabel("Remove shortcut")
            }
            Button { recording ? recorder.stop() : recorder.start(action) } label: {
                Group {
                    if recording {
                        let held = recorder.held.glyphs.joined()
                        Text(held.isEmpty ? String(localized: "Press keys") : held).foregroundStyle(Theme.ember)
                    } else if let combo {
                        HStack(spacing: 5) { ForEach(Array(combo.glyphs.enumerated()), id: \.offset) { Text(verbatim: $0.element) } }
                    } else {
                        Text("Add").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .frame(minWidth: 72).frame(height: 22).padding(.horizontal, 6)
                .background(.primary.opacity(hovering || recording ? 0.1 : combo == nil ? 0 : 0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.ember, lineWidth: recording ? 1.5 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(recording ? "Esc cancels, Delete removes the shortcut" : "Click, then press the new shortcut")
            .accessibilityLabel(combo.map { "\(action.title), \($0.label)" } ?? "\(action.title), no shortcut")
        }
        .onHover { hovering = $0 }
    }
}
