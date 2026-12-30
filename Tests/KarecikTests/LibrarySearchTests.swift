import Foundation
import Testing
@testable import Karecik

private func item(_ app: String, _ title: String, _ text: String, daysAgo: Double = 0, pinned: Bool = false) -> LibraryItem {
    var item = LibraryItem(date: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86400), appName: app, windowTitle: title)
    item.text = text
    item.pinned = pinned
    return item
}

@Test func searchNeedsEveryWordAndSaysWhereItMatched() {
    let safari = item("Safari", "Pricing", "Kullanıcı başına ücret")
    #expect(LibrarySearch.hit(safari, terms: ["ucret", "safari"])?.source == .text)
    #expect(LibrarySearch.hit(safari, terms: ["PRICING"])?.source == .title)
    #expect(LibrarySearch.hit(safari, terms: ["ucret", "zebra"]) == nil)
    #expect(LibrarySearch.filter([safari], query: "  ", app: nil).count == 1)
    #expect(LibrarySearch.filter([safari], query: "", app: "Notes").isEmpty)
}

@Test func starredComeFirstThenDays() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let sections = LibrarySearch.sections([item("A", "", ""), item("B", "", "", daysAgo: 1),
                                           item("C", "", "", daysAgo: 40, pinned: true)], now: now, calendar: calendar)
    #expect(sections.map(\.title) == ["Starred", "Today", "Yesterday"])
}

@MainActor @Test func selectionFollowsClicksArrowsAndSearch() {
    let items = (0..<5).map { item("App\($0)", "", "") }
    let model = LibraryModel(source: { items })
    model.click(items[1].id, command: false, shift: false)
    model.click(items[3].id, command: false, shift: true)
    #expect(model.selection == Set(items[1...3].map(\.id)))
    model.click(items[2].id, command: true, shift: false)
    #expect(model.selection == [items[1].id, items[3].id])
    model.click(items[0].id, command: false, shift: false)
    model.move(dx: 0, dy: 1, columns: 3, extend: false)
    #expect(model.selection == [items[3].id])
    model.query = "App0"
    #expect(model.selection.isEmpty)
}
