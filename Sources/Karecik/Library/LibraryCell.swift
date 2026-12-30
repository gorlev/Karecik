import SwiftUI

/// One capture in the grid: picture, where it came from, and why it matched a search.
struct LibraryCell: View {
    let item: LibraryItem
    let selected: Bool
    let terms: [String]
    let thumbnail: (LibraryItem) async -> NSImage?
    let togglePin: () -> Void

    @State private var image: NSImage?
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { item.appName ?? String(localized: "Screenshot") }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            picture
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Theme.s2) {
                    Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(item.date, format: .dateTime.hour().minute())
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                }
                caption.font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, Theme.s1)
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .task(id: item.edited) { image = await thumbnail(item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: item.pinned ? "Unstar" : "Star", togglePin)
    }

    private var picture: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Color.clear
            .aspectRatio(4.0 / 3, contentMode: .fit)
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable().interpolation(.high).scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                        .padding(Theme.s3)
                }
            }
            .background(Color.primary.opacity(hovered ? 0.09 : 0.05), in: shape)
            .overlay(shape.strokeBorder(selected ? Theme.ember : Color.primary.opacity(0.07), lineWidth: selected ? 2.5 : 1))
            .overlay(alignment: .topTrailing) { star }
            .scaleEffect(hovered && !reduceMotion ? 1.015 : 1)
            .animation(Theme.snap, value: hovered)
    }

    @ViewBuilder private var star: some View {
        if item.pinned || hovered {
            Button(action: togglePin) {
                Image(systemName: item.pinned ? "star.fill" : "star")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(item.pinned ? Theme.ember : .white)
                    .frame(width: 24, height: 24)
                    .background(Theme.ink.opacity(0.82), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(item.pinned ? "Unstar" : "Star, to keep it forever")
            .accessibilityLabel(item.pinned ? "Unstar" : "Star")
            .padding(Theme.s2)
        }
    }

    private var caption: Text {
        guard !terms.isEmpty, let hit = LibrarySearch.hit(item, terms: terms) else {
            return Text(item.windowTitle ?? "\(item.width) × \(item.height)")
        }
        var snippet = AttributedString(hit.snippet)
        for term in terms {
            if let range = snippet.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) {
                snippet[range].foregroundColor = Theme.ember
                snippet[range].font = .system(size: 11, weight: .semibold)
            }
        }
        let symbol = switch hit.source {
        case .text: "text.viewfinder"
        case .title: "macwindow"
        case .app: "app"
        }
        return Text("\(Image(systemName: symbol)) \(Text(snippet))")
    }
}
