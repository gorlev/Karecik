import AppKit
import KarecikKit

enum Tool: String, CaseIterable, Codable, Identifiable {
    case select, arrow, line, rectangle, oval, freehand, highlighter, text, counter, magnifier
    case redact, spotlight, backdrop, ruler, color

    var id: String { rawValue }

    /// The order and grouping of the toolbar.
    static let groups: [[Tool]] = [
        [.select],
        [.arrow, .line, .rectangle, .oval, .freehand, .highlighter],
        [.text, .counter, .magnifier],
        [.redact, .spotlight],
        [.backdrop, .ruler, .color],
    ]
    /// Which tools move into the menu first when the window is narrow.
    static let overflowOrder: [Tool] = [.oval, .line, .magnifier, .color, .freehand, .ruler, .spotlight, .counter, .highlighter, .backdrop]

    var key: String {
        switch self {
        case .select: "V"
        case .arrow: "A"
        case .line: "L"
        case .rectangle: "R"
        case .oval: "O"
        case .freehand: "D"
        case .highlighter: "H"
        case .text: "T"
        case .counter: "N"
        case .magnifier: "M"
        case .redact: "B"
        case .spotlight: "S"
        case .backdrop: "K"
        case .ruler: "U"
        case .color: "I"
        }
    }

    /// Dotless ı is what the I key types on a Turkish keyboard.
    static func forKey(_ key: String) -> Tool? {
        let upper = key == "ı" || key == "i" ? "I" : key.uppercased()
        return allCases.first { $0.key == upper }
    }

    var title: String {
        switch self {
        case .select: String(localized: "Select and crop")
        case .arrow: String(localized: "Arrow")
        case .line: String(localized: "Line")
        case .rectangle: String(localized: "Rectangle")
        case .oval: String(localized: "Oval")
        case .freehand: String(localized: "Draw")
        case .highlighter: String(localized: "Highlighter")
        case .text: String(localized: "Text")
        case .counter: String(localized: "Step counter")
        case .magnifier: String(localized: "Magnifier")
        case .redact: String(localized: "Hide content")
        case .spotlight: String(localized: "Spotlight")
        case .backdrop: String(localized: "Backdrop")
        case .ruler: String(localized: "Measure")
        case .color: String(localized: "Pick color")
        }
    }

    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .arrow: "arrow.up.right"
        case .line: "line.diagonal"
        case .rectangle: "rectangle"
        case .oval: "circle"
        case .freehand: "scribble.variable"
        case .highlighter: "highlighter"
        case .text: "textformat"
        case .counter: "1.circle"
        case .magnifier: "plus.magnifyingglass"
        case .redact: "checkerboard.rectangle"
        case .spotlight: "flashlight.on.fill"
        case .backdrop: "photo.artframe"
        case .ruler: "ruler"
        case .color: "eyedropper"
        }
    }

    /// What the tool draws. nil for tools that do not add objects by dragging.
    var kind: Annotation.Kind? {
        switch self {
        case .arrow: .arrow
        case .line: .line
        case .rectangle: .rectangle
        case .oval: .oval
        case .freehand: .freehand
        case .highlighter: .highlighter
        case .text: .text
        case .counter: .counter
        case .magnifier: .magnifier
        case .redact: .redact
        case .spotlight: .spotlight
        case .ruler: .ruler
        case .select, .backdrop, .color: nil
        }
    }

    static func drawing(_ kind: Annotation.Kind) -> Tool? {
        kind == .guide ? .ruler : allCases.first { $0.kind == kind }
    }

    var cursor: NSCursor {
        switch self {
        case .select, .backdrop: .arrow
        case .text: .iBeam
        default: .crosshair
        }
    }

    var defaultStyle: Style {
        var style = Style()
        switch self {
        case .highlighter: style.color = RGBA.palette[2]; style.lineWidth = 30; style.shadow = false
        case .freehand: style.lineWidth = 8
        case .counter: style.fontSize = 32
        case .magnifier: style.color = RGBA.palette[7]; style.lineWidth = 6
        case .redact: style.color = RGBA.palette[6]; style.cornerRadius = 0; style.shadow = false
        case .spotlight: style.cornerRadius = 16; style.shadow = false
        case .ruler: style.lineWidth = 2; style.shadow = false
        default: break
        }
        return style
    }
}

/// The last used style of each tool. Sizes are kept for a Retina picture and converted to the
/// picture at hand, so a line looks equally thick on every display.
final class ToolStyles {
    private var styles: [String: Style]
    private let store: UserDefaults?
    private static let key = "editorStyles"

    /// `store` nil keeps everything in memory, for snapshots.
    init(store: UserDefaults?) {
        self.store = store
        styles = store?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Style].self, from: $0) } ?? [:]
    }

    subscript(tool: Tool) -> Style {
        get { styles[tool.rawValue] ?? tool.defaultStyle }
        set {
            styles[tool.rawValue] = newValue
            store?.set(try? JSONEncoder().encode(styles), forKey: Self.key)
        }
    }
}

extension Style {
    /// Multiplies everything measured in pixels.
    func scaled(by factor: CGFloat) -> Style {
        var style = self
        style.lineWidth *= factor; style.fontSize *= factor; style.cornerRadius *= factor
        return style
    }
}
