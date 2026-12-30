import AppKit

/// The last captured area of each display, kept across launches.
struct LastAreas {
    var store = UserDefaults.standard
    private let key = "lastAreas", recentKey = "lastAreaDisplay"

    func remember(_ area: ScreenArea) {
        guard let uuid = Display.with(id: area.displayID)?.uuid else { return }
        var all = store.dictionary(forKey: key) ?? [:]
        all[uuid] = [area.rect.minX, area.rect.minY, area.rect.width, area.rect.height].map(Double.init)
        store.set(all, forKey: key)
        store.set(uuid, forKey: recentKey)
    }

    /// The area on the display under the cursor, else the most recent one still connected.
    /// nil if a changed resolution cut it off.
    func recall(at cursor: CGPoint) -> ScreenArea? {
        let displays = Display.all
        let here = Display.under(cursor)
        let recent = displays.first { $0.uuid == store.string(forKey: recentKey) }
        for display in [here, recent].compactMap({ $0 }) {
            guard let uuid = display.uuid, let v = store.dictionary(forKey: key)?[uuid] as? [Double], v.count == 4 else { continue }
            let rect = CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
            if display.geometry.bounds.contains(rect), rect.width > 0, rect.height > 0 { return display.area(rect) }
        }
        return nil
    }
}
