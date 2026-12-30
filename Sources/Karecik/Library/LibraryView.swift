import QuickLook
import SwiftUI

/// What the library window can do with items, supplied by its controller.
struct LibraryActions {
    var open: ([LibraryItem]) -> Void = { _ in }
    var copy: ([LibraryItem]) -> Void = { _ in }
    var copyText: ([LibraryItem]) -> Void = { _ in }
    var saveAs: (LibraryItem) -> Void = { _ in }
    var pinToScreen: ([LibraryItem]) -> Void = { _ in }
    var setStarred: (Bool, [LibraryItem]) -> Void = { _, _ in }
    var reveal: ([LibraryItem]) -> Void = { _ in }
    var delete: ([LibraryItem]) -> Void = { _ in }
    var deleteAll: () -> Void = {}
    var quickLook: ([LibraryItem]) -> [URL] = { _ in [] }
    var file: (LibraryItem) -> URL? = { _ in nil }
    var thumbnail: (LibraryItem) async -> NSImage? = { _ in nil }
    var capture: () -> Void = {}
}

struct LibraryView: View {
    @Bindable var model: LibraryModel
    let actions: LibraryActions
    var captureShortcut = "⌥⇧4"

    @FocusState private var focus: Focus?
    @State private var columns = 1
    private enum Focus { case search, grid }

    private let gap = Theme.s4, edge = Theme.s6

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.all.isEmpty {
                LibraryEmptyView(shortcut: captureShortcut, capture: actions.capture)
            } else if model.visible.isEmpty {
                noResults
            } else {
                grid
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea()
        .quickLookPreview($model.preview, in: model.previews)
        .tint(Theme.ember)
    }

    private var header: some View {
        HStack(spacing: Theme.s3) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Library").font(.system(size: 14, weight: .bold))
                count
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.s3)
            search
            appFilter
            Picker("Thumbnail size", selection: $model.size) {
                Image(systemName: "square.grid.4x3.fill").tag(LibraryModel.Size.small).accessibilityLabel("Small")
                Image(systemName: "square.grid.3x2.fill").tag(LibraryModel.Size.medium).accessibilityLabel("Medium")
                Image(systemName: "square.grid.2x2.fill").tag(LibraryModel.Size.large).accessibilityLabel("Large")
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .help("Thumbnail size")
            Button(action: actions.deleteAll) { Image(systemName: "trash").frame(width: 20, height: 20) }
                .disabled(model.all.isEmpty)
                .help("Delete all captures").accessibilityLabel("Delete all captures")
        }
        // Leading room for the window buttons, which sit over this bar.
        .padding(.leading, 80).padding(.trailing, Theme.s4)
        .frame(height: 52)
    }

    private var count: Text {
        model.selection.count > 1
            ? Text("\(model.selection.count) selected")
            : Text("^[\(model.visible.count) capture](inflect: true)")
    }

    private var search: some View {
        HStack(spacing: Theme.s2) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search text, app, or window", text: $model.query)
                .textFieldStyle(.plain)
                .focused($focus, equals: .search)
                .onSubmit { focus = .grid }
                .onExitCommand { model.query = ""; focus = .grid }
            if !model.query.isEmpty {
                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Clear search").accessibilityLabel("Clear search")
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, Theme.s2)
        .frame(width: 244, height: 28)
        .background(Color.primary.opacity(0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(focus == .search ? Theme.ember.opacity(0.8) : .clear, lineWidth: 1.5))
        .background {
            Button("Find") { focus = .search }.keyboardShortcut("f").opacity(0).accessibilityHidden(true)
        }
    }

    private var appFilter: some View {
        Menu {
            Picker("App", selection: $model.app) {
                Text("All apps").tag(String?.none)
                ForEach(model.apps, id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(model.app ?? String(localized: "All apps"), systemImage: "line.3.horizontal.decrease")
        }
        .fixedSize()
        .help("Filter by app")
    }

    private var grid: some View {
        GeometryReader { proxy in
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top), count: columns),
                              alignment: .leading, spacing: gap, pinnedViews: .sectionHeaders) {
                        ForEach(model.sections) { section in
                            Section {
                                ForEach(section.items) { cell($0).id($0.id) }
                            } header: {
                                sectionHeader(section)
                            }
                        }
                    }
                    .padding(.horizontal, edge).padding(.bottom, edge)
                }
                .background(Color.primary.opacity(0.001).onTapGesture { model.clearSelection(); focus = .grid })
                .focusable()
                .focusEffectDisabled()
                .focused($focus, equals: .grid)
                .onKeyPress(phases: [.down, .repeat]) { key($0) }
                .onCommand(#selector(NSResponder.selectAll(_:))) { model.selectAll() }
                .onCommand(#selector(NSText.copy(_:))) { actions.copy(model.selected) }
                .onDeleteCommand { actions.delete(model.selected) }
                .onChange(of: model.cursor) { _, id in if let id { scroller.scrollTo(id) } }
            }
            .onChange(of: proxy.size.width, initial: true) { fit(proxy.size.width) }
            .onChange(of: model.size) { fit(proxy.size.width) }
        }
        .onAppear { focus = .grid }
    }

    private func fit(_ width: CGFloat) {
        columns = max(1, Int((width - edge * 2 + gap) / (model.size.cell + gap)))
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let extend = press.modifiers.contains(.shift)
        switch press.key {
        case .leftArrow: model.move(dx: -1, dy: 0, columns: columns, extend: extend)
        case .rightArrow: model.move(dx: 1, dy: 0, columns: columns, extend: extend)
        case .upArrow: model.move(dx: 0, dy: -1, columns: columns, extend: extend)
        case .downArrow: model.move(dx: 0, dy: 1, columns: columns, extend: extend)
        case .return: actions.open(model.selected)
        case .escape: model.clearSelection()
        case .space: quickLook(model.selected)
        default: return .ignored
        }
        return .handled
    }

    private func quickLook(_ items: [LibraryItem]) {
        model.previews = actions.quickLook(items)
        model.preview = model.previews.first
    }

    private func sectionHeader(_ section: LibrarySearch.Section) -> some View {
        HStack(spacing: Theme.s2) {
            if section.id == "starred" { Image(systemName: "star.fill").foregroundStyle(Theme.ember) }
            Text(section.title)
            Text("\(section.items.count)").foregroundStyle(.tertiary)
        }
        .font(.system(size: 12, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Theme.s3).padding(.bottom, Theme.s1)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityAddTraits(.isHeader)
    }

    private func cell(_ item: LibraryItem) -> some View {
        LibraryCell(item: item, selected: model.selection.contains(item.id), terms: model.hitTerms,
                    thumbnail: actions.thumbnail) { actions.setStarred(!item.pinned, [item]) }
            .simultaneousGesture(TapGesture(count: 2).onEnded { actions.open([item]) })
            .onTapGesture {
                let flags = NSEvent.modifierFlags
                model.click(item.id, command: flags.contains(.command), shift: flags.contains(.shift))
                focus = .grid
            }
            .onDrag {
                guard let url = actions.file(item) else { return NSItemProvider() }
                return NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }
            .contextMenu { menu(for: item) }
    }

    @ViewBuilder private func menu(for item: LibraryItem) -> some View {
        let items = model.targets(item)
        Button("Open") { actions.open(items) }
        Button("Quick Look") { quickLook(items) }
        Divider()
        Button("Copy") { actions.copy(items) }
        Button("Copy text") { actions.copyText(items) }
        if items.count == 1 { Button("Save as…") { actions.saveAs(item) } }
        Button("Pin to screen") { actions.pinToScreen(items) }
        Divider()
        let allStarred = items.allSatisfy(\.pinned)
        Button(allStarred ? "Unstar" : "Star") { actions.setStarred(!allStarred, items) }
        Button("Reveal in Finder") { actions.reveal(items) }
        Divider()
        Button("Delete", role: .destructive) { actions.delete(items) }
    }

    private var noResults: some View {
        VStack(spacing: Theme.s3) {
            Image(systemName: "magnifyingglass").font(.system(size: 32, weight: .light)).foregroundStyle(.tertiary)
            Text("Nothing matches").font(.system(size: 15, weight: .semibold))
            Text("Try another word, or look in all apps.").foregroundStyle(.secondary)
            Button("Clear search") { model.query = ""; model.app = nil }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
