import Foundation

/// Filtering and grouping of library items.
nonisolated enum LibrarySearch {
    /// Why an item matched, shown under its thumbnail.
    struct Hit: Equatable, Sendable {
        enum Source: Sendable { case app, title, text }
        var source: Source
        var snippet: String
    }

    private static let folding: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    static func terms(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// nil when some word of the query is found nowhere. The hint prefers what the item
    /// does not already show, so text found inside the picture comes first.
    static func hit(_ item: LibraryItem, terms: [String]) -> Hit? {
        let fields: [(Hit.Source, String)] = [(.text, item.text ?? ""), (.title, item.windowTitle ?? ""), (.app, item.appName ?? "")]
        var best: Hit?
        for term in terms {
            guard let (source, value) = fields.first(where: { $0.1.range(of: term, options: folding) != nil }),
                  let range = value.range(of: term, options: folding) else { return nil }
            if best == nil { best = Hit(source: source, snippet: snippet(value, around: range)) }
        }
        return best
    }

    static func snippet(_ value: String, around range: Range<String.Index>, lead: Int = 14, tail: Int = 30) -> String {
        let start = value.index(range.lowerBound, offsetBy: -lead, limitedBy: value.startIndex) ?? value.startIndex
        let end = value.index(range.upperBound, offsetBy: tail, limitedBy: value.endIndex) ?? value.endIndex
        let middle = value[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (start > value.startIndex ? "…" : "") + middle + (end < value.endIndex ? "…" : "")
    }

    static func filter(_ items: [LibraryItem], query: String, app: String?) -> [LibraryItem] {
        let terms = terms(query)
        return items.filter { item in
            (app == nil || item.appName == app) && (terms.isEmpty || hit(item, terms: terms) != nil)
        }
    }

    /// App names by how many captures they have.
    static func apps(_ items: [LibraryItem]) -> [String] {
        Dictionary(grouping: items.compactMap(\.appName), by: { $0 })
            .sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }
            .map(\.key)
    }

    struct Section: Identifiable, Equatable, Sendable {
        var id: String
        var title: String
        var items: [LibraryItem]
    }

    /// Starred first, then one section per day. `items` are newest first.
    static func sections(_ items: [LibraryItem], now: Date = Date(), calendar: Calendar = .current) -> [Section] {
        var sections: [Section] = []
        let starred = items.filter(\.pinned)
        if !starred.isEmpty { sections.append(Section(id: "starred", title: String(localized: "Starred"), items: starred)) }
        for item in items where !item.pinned {
            let day = calendar.startOfDay(for: item.date)
            let id = String(Int(day.timeIntervalSinceReferenceDate))
            if sections.last?.id == id {
                sections[sections.count - 1].items.append(item)
            } else {
                sections.append(Section(id: id, title: title(day, now: now, calendar: calendar), items: [item]))
            }
        }
        return sections
    }

    static func title(_ day: Date, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        let age = calendar.dateComponents([.day], from: day, to: today).day ?? 0
        if age == 0 { return String(localized: "Today") }
        if age == 1 { return String(localized: "Yesterday") }
        var style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        if age < 7 { return day.formatted(style.weekday(.wide)) }
        style = style.day().month(.wide)
        if !calendar.isDate(day, equalTo: now, toGranularity: .year) { style = style.year() }
        return day.formatted(style)
    }
}
