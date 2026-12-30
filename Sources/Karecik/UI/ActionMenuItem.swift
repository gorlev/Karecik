import AppKit

/// A menu item that runs an action and shows its current global shortcut.
final class ActionMenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, symbol: String? = nil, key: String = "", modifiers: NSEvent.ModifierFlags = .command, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    /// `key` is used when the action has no global shortcut.
    convenience init(_ action: AppAction, symbol: Bool = true, key: String = "", modifiers: NSEvent.ModifierFlags = .command) {
        self.init(action.title, symbol: symbol ? action.symbol : nil, key: key, modifiers: modifiers) { Coordinator.shared.run(action) }
        // A shortcut that failed to register would swallow typing if the menu still listened to it.
        if let combo = AppSettings.shared.hotkey(for: action), HotkeyCenter.shared.conflicts[action] == nil {
            keyEquivalent = combo.menuKeyEquivalent
            keyEquivalentModifierMask = combo.modifiers
        }
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func fire() { run() }
}

extension NSMenu {
    /// Items with nil for separators.
    convenience init(_ title: String, items: [NSMenuItem?]) {
        self.init(title: title)
        items.forEach { addItem($0 ?? .separator()) }
    }

    var asItem: NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = self
        return item
    }
}
