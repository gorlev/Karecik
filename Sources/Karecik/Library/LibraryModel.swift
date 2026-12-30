import AppKit
import Observation

/// What the library window shows and what is selected in it.
@Observable
final class LibraryModel {
    enum Size: String, CaseIterable {
        case small, medium, large
        var cell: CGFloat {
            switch self {
            case .small: 144
            case .medium: 196
            case .large: 280
            }
        }
    }

    var query = "" { didSet { trimSelection() } }
    var app: String? { didSet { trimSelection() } }
    var size = Size.medium
    private(set) var selection: Set<UUID> = []
    /// Where keyboard movement and Shift selection start from.
    private(set) var cursor: UUID?
    var preview: URL?
    var previews: [URL] = []

    @ObservationIgnored private let source: () -> [LibraryItem]
    @ObservationIgnored private var anchor: UUID?

    init(source: @escaping () -> [LibraryItem]) { self.source = source }

    var all: [LibraryItem] { source() }
    var apps: [String] { LibrarySearch.apps(all) }
    var sections: [LibrarySearch.Section] {
        LibrarySearch.sections(LibrarySearch.filter(all, query: query, app: app))
    }
    /// In the order they appear on screen.
    var visible: [LibraryItem] { sections.flatMap(\.items) }
    var selected: [LibraryItem] { visible.filter { selection.contains($0.id) } }
    var hitTerms: [String] { LibrarySearch.terms(query) }

    /// Plain click selects one, Command toggles, Shift extends from the last plain click.
    func click(_ id: UUID, command: Bool, shift: Bool) {
        if shift, let anchor, let range = range(anchor, id) {
            selection = command ? selection.union(range) : range
        } else if command {
            selection.formSymmetricDifference([id])
            anchor = id
        } else {
            selection = [id]
            anchor = id
        }
        cursor = id
    }

    private func range(_ a: UUID, _ b: UUID) -> Set<UUID>? {
        let ids = visible.map(\.id)
        guard let i = ids.firstIndex(of: a), let j = ids.firstIndex(of: b) else { return nil }
        return Set(ids[min(i, j)...max(i, j)])
    }

    /// Moves like arrow keys in a grid whose sections each start a new row.
    func move(dx: Int, dy: Int, columns: Int, extend: Bool) {
        let rows = sections.flatMap { section in
            stride(from: 0, to: section.items.count, by: max(columns, 1)).map { start in
                section.items[start..<min(start + max(columns, 1), section.items.count)].map(\.id)
            }
        }
        let flat = rows.flatMap { $0 }
        guard !flat.isEmpty else { return }
        guard let cursor, let row = rows.firstIndex(where: { $0.contains(cursor) }),
              let column = rows[row].firstIndex(of: cursor) else {
            click(flat[0], command: false, shift: false)
            return
        }
        var target = cursor
        if dx != 0, let index = flat.firstIndex(of: cursor) {
            target = flat[min(max(index + dx, 0), flat.count - 1)]
        } else if dy != 0 {
            let next = rows[min(max(row + dy, 0), rows.count - 1)]
            target = next[min(column, next.count - 1)]
        }
        click(target, command: false, shift: extend)
    }

    func selectAll() { selection = Set(visible.map(\.id)) }
    func clearSelection() { selection = []; cursor = nil; anchor = nil }

    /// Hidden items must not stay selected, or Delete would remove what is not on screen.
    private func trimSelection() {
        selection.formIntersection(visible.map(\.id))
    }

    /// The items an action on `item` applies to: the whole selection when it is part of it.
    func targets(_ item: LibraryItem) -> [LibraryItem] {
        selection.contains(item.id) ? selected : [item]
    }
}
