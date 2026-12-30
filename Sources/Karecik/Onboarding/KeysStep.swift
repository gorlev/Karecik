import SwiftUI

/// The main shortcuts as keys that go down when the real ones do.
struct KeysStep: View {
    var keys: KeyWatcher
    var frozen = false
    @State private var settings = AppSettings.shared
    @State private var login = LoginItem.shared

    var body: some View {
        VStack(spacing: 0) {
            if shortcuts.isEmpty {
                StepHeading(title: "Your keys", detail: "You chose your own shortcuts. They are all in Settings.")
            } else {
                StepHeading(title: "Your keys", detail: "Hold these two, then press a number. Try it now.")
                keyboard.padding(.top, Theme.s6)
            }
            options.padding(.top, 20)
            Label("Everything stays on this Mac. No account, no tracking.", systemImage: "lock.fill")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .padding(.top, Theme.s4)
        }
        .onAppear { if !frozen { keys.start(shortcuts.map(\.combo)) } }
        .onDisappear { keys.stop() }
    }

    private struct Shortcut: Identifiable {
        var action: AppAction
        var combo: KeyCombo
        var name: LocalizedStringKey
        var id: String { action.id }
    }

    /// Shortcuts that share the default modifiers, in keyboard order.
    private var shortcuts: [Shortcut] {
        let names: [(AppAction, LocalizedStringKey)] = [
            (.captureRepeat, "Repeat"), (.recognizeText, "Copy text"), (.captureScreen, "Screen"), (.captureArea, "Area"),
            (.captureWindow, "Window"), (.captureScrolling, "Scrolling"), (.recordScreen, "Record"),
        ]
        return names.compactMap { action, name in
            guard let combo = settings.hotkey(for: action), combo.modifiers == [.option, .shift] else { return nil }
            return Shortcut(action: action, combo: combo, name: name)
        }
    }

    private var keyboard: some View {
        HStack(alignment: .top, spacing: Theme.s2) {
            KeyCap(label: "⌥", size: 48, pressed: keys.modifiers.contains(.option)).accessibilityLabel("Option")
            KeyCap(label: "⇧", size: 48, pressed: keys.modifiers.contains(.shift)).accessibilityLabel("Shift")
            Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                .frame(width: 24, height: 48)
            ForEach(shortcuts) { item in
                let fired = keys.fired == item.combo
                VStack(spacing: Theme.s2) {
                    KeyCap(label: item.combo.keyLabel, size: 48, pressed: keys.down.contains(item.combo.keyCode))
                    VStack(spacing: 3) {
                        Image(systemName: item.action.symbol).font(.system(size: 14)).frame(height: 18)
                            .symbolEffect(.bounce, value: fired)
                        Text(item.name).font(.system(size: 11, weight: .medium)).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.8).frame(height: 28, alignment: .top)
                    }
                    .foregroundStyle(fired ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary))
                }
                .frame(width: 58)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(item.action.title), Option Shift \(item.combo.keyLabel)")
            }
        }
    }

    private var options: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Open at login")
                Spacer()
                Toggle("Open at login", isOn: Binding { login.isOn } set: { login.set($0) })
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Theme.ember)
            }
            .padding(.horizontal, Theme.s4).frame(height: 40)
            Divider().padding(.horizontal, Theme.s4)
            HStack {
                Text("After a capture")
                Spacer()
                Picker("After a capture", selection: $settings.afterCapture) {
                    ForEach(AppSettings.AfterCapture.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            .padding(.horizontal, Theme.s4).frame(height: 40)
        }
        .font(.system(size: 13))
        .frame(width: 480)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Follows the physical keyboard while the keys are on screen. Global shortcuts pause meanwhile,
/// so practising does not take real screenshots.
@Observable
final class KeyWatcher {
    private(set) var modifiers: NSEvent.ModifierFlags = []
    private(set) var down: Set<Int> = []
    /// The last complete shortcut.
    private(set) var fired: KeyCombo?
    @ObservationIgnored private var monitor: Any?

    init(holding combo: KeyCombo? = nil) {
        guard let combo else { return }
        modifiers = combo.modifiers
        down = [combo.keyCode]
        fired = combo
    }

    func start(_ combos: [KeyCombo]) {
        guard monitor == nil else { return }
        HotkeyCenter.shared.suspend(true)
        let codes = Set(combos.map(\.keyCode))
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            modifiers = event.modifierFlags.intersection([.option, .shift, .command, .control])
            guard event.type != .flagsChanged else { return event }
            let code = Int(event.keyCode)
            guard codes.contains(code), !modifiers.contains(.command) else { return event }
            if event.type == .keyDown {
                down.insert(code)
                let combo = KeyCombo(keyCode: code, modifiers: modifiers)
                if combos.contains(combo) { fired = combo }
            } else { down.remove(code) }
            return nil
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        HotkeyCenter.shared.suspend(false)
    }
}
