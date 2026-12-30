import AppKit
import KarecikKit

/// Edit, Image, Tools, and View menus for the main menu bar. Commands find the front editor window
/// through the responder chain and are dimmed without one.
enum EditorMenus {
    private typealias Editor = EditorWindowController

    static func make() -> [NSMenu] { [edit, image, tools, view] }

    /// File commands an editor window answers, for the File menu.
    static func fileItems() -> [NSMenuItem] {
        [item(String(localized: "Save"), #selector(Editor.saveDocument), "s"),
         item(String(localized: "Save As…"), #selector(Editor.saveDocumentAs), "s", [.command, .shift]),
         item(String(localized: "Upload and Copy Link"), #selector(Editor.uploadPicture), "u", [.command, .shift]),
         item(String(localized: "Pin to Screen"), #selector(Editor.pinPicture), "p", [.command, .option]),
         .separator(),
         item(String(localized: "Print…"), #selector(Editor.printDocument), "p")]
    }

    private static func item(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
    private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        menu.items = items
        return menu
    }

    private static let arrange: () -> [NSMenuItem] = {
        [item(String(localized: "Bring to Front"), #selector(Editor.bringToFront), "]", [.command, .option]),
         item(String(localized: "Bring Forward"), #selector(Editor.bringForward), "]"),
         item(String(localized: "Send Backward"), #selector(Editor.sendBackward), "["),
         item(String(localized: "Send to Back"), #selector(Editor.sendToBack), "[", [.command, .option])]
    }

    private static var edit: NSMenu {
        menu(String(localized: "menu.edit", defaultValue: "Edit"), [
            item(String(localized: "Undo"), #selector(EditorWindow.undo), "z"),
            item(String(localized: "Redo"), #selector(EditorWindow.redo), "z", [.command, .shift]),
            .separator(),
            item(String(localized: "Cut"), #selector(Editor.cut), "x"),
            item(String(localized: "Copy"), #selector(Editor.copy as (Editor) -> (Any?) -> Void), "c"),
            item(String(localized: "Paste"), #selector(Editor.paste), "v"),
            item(String(localized: "Duplicate"), #selector(Editor.duplicateObjects), "d"),
            item(String(localized: "Delete"), #selector(Editor.delete)),
            item(String(localized: "Select All"), #selector(Editor.selectAll), "a"),
            .separator(),
        ] + arrange())
    }

    private static var image: NSMenu {
        let add = NSMenuItem(title: String(localized: "Add Capture"), action: nil, keyEquivalent: "")
        add.submenu = menu("", [
            item(String(localized: "Below"), #selector(Editor.addCaptureBelow)), item(String(localized: "Right"), #selector(Editor.addCaptureRight)),
            item(String(localized: "Above"), #selector(Editor.addCaptureAbove)), item(String(localized: "Left"), #selector(Editor.addCaptureLeft)),
        ])
        return menu(String(localized: "Image"), [
            item(String(localized: "Crop to Selection"), #selector(Editor.cropPicture), "k"),
            item(String(localized: "Reset Crop"), #selector(Editor.resetCrop), "k", [.command, .shift]),
            item(String(localized: "Trim Borders"), #selector(Editor.trimBorders)),
            item(String(localized: "Remove Selected Rows"), #selector(Editor.cutOutRows)),
            item(String(localized: "Remove Selected Columns"), #selector(Editor.cutOutColumns)),
            .separator(),
            item(String(localized: "Resize…"), #selector(Editor.resizePicture), "r", [.command, .option]),
            item(String(localized: "Rotate Right"), #selector(Editor.rotateRight), "r"),
            item(String(localized: "Rotate Left"), #selector(Editor.rotateLeft), "l"),
            item(String(localized: "Flip Horizontal"), #selector(Editor.flipHorizontal)),
            item(String(localized: "Flip Vertical"), #selector(Editor.flipVertical)),
            .separator(),
            item(String(localized: "Add Image…"), #selector(Editor.addImage)),
            add,
            item(String(localized: "Save Before and After GIF…"), #selector(Editor.saveComparison)),
            .separator(),
            item(String(localized: "Copy Text"), #selector(Editor.copyPictureText), "c", [.command, .option]),
            item(String(localized: "Hide Sensitive Info"), #selector(Editor.hideSensitiveInfo), "h", [.command, .option, .shift]),
        ])
    }

    private static var tools: NSMenu {
        var items: [NSMenuItem] = []
        for group in Tool.groups {
            if !items.isEmpty { items.append(.separator()) }
            for tool in group {
                let entry = item(tool.title, #selector(Editor.chooseTool))
                entry.representedObject = tool.rawValue
                entry.image = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: nil)
                // A badge, not a key equivalent: a bare letter there would steal typing in text fields.
                entry.badge = NSMenuItemBadge(string: tool.key)
                items.append(entry)
            }
        }
        return menu(String(localized: "Tools"), items)
    }

    private static var view: NSMenu {
        // Command-= zooms in too, without reaching for Shift.
        let zoomIn = item(String(localized: "Zoom In"), #selector(Editor.zoomIn), "=")
        zoomIn.isHidden = true
        zoomIn.allowsKeyEquivalentWhenHidden = true
        return menu(String(localized: "View"), [
            item(String(localized: "Zoom to Fit"), #selector(Editor.zoomToFit), "0"),
            item(String(localized: "Actual Size"), #selector(Editor.zoomActual), "1"),
            item(String(localized: "200%"), #selector(Editor.zoomDouble), "2"),
            .separator(),
            item(String(localized: "Zoom In"), #selector(Editor.zoomIn), "+"),
            zoomIn,
            item(String(localized: "Zoom Out"), #selector(Editor.zoomOut), "-"),
            .separator(),
            item(String(localized: "Keep on Top"), #selector(Editor.toggleOnTop)),
            item(String(localized: "Enter Full Screen"), #selector(NSWindow.toggleFullScreen), "f", [.command, .control]),
        ])
    }

    /// Right-click on the canvas.
    static func context(for model: EditorModel) -> NSMenu {
        let paste = item(String(localized: "Paste"), #selector(Editor.paste), "v")
        let copy = item(String(localized: "Copy"), #selector(Editor.copy as (Editor) -> (Any?) -> Void), "c")
        if !model.selection.isEmpty {
            return menu("", [item(String(localized: "Cut"), #selector(Editor.cut), "x"), copy, paste,
                             item(String(localized: "Duplicate"), #selector(Editor.duplicateObjects), "d"),
                             item(String(localized: "Delete"), #selector(Editor.delete)), .separator()] + arrange())
        }
        if model.marquee != nil {
            return menu("", [item(String(localized: "Crop to Selection"), #selector(Editor.cropPicture)), copy,
                             item(String(localized: "Copy Text"), #selector(Editor.copyPictureText)), .separator(),
                             item(String(localized: "Remove Selected Rows"), #selector(Editor.cutOutRows)),
                             item(String(localized: "Remove Selected Columns"), #selector(Editor.cutOutColumns))])
        }
        return menu("", [copy, paste, .separator(),
                         item(String(localized: "Reset Crop"), #selector(Editor.resetCrop)),
                         item(String(localized: "Trim Borders"), #selector(Editor.trimBorders)),
                         item(String(localized: "Resize…"), #selector(Editor.resizePicture)),
                         item(String(localized: "Rotate Right"), #selector(Editor.rotateRight)), .separator(),
                         item(String(localized: "Copy Text"), #selector(Editor.copyPictureText)),
                         item(String(localized: "Hide Sensitive Info"), #selector(Editor.hideSensitiveInfo))])
    }
}
