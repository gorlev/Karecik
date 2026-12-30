import AppKit
import KarecikKit

/// Scrolls the chosen area and stitches one tall picture.
final class ScrollCapture {
    static let shared = ScrollCapture()
    static var snapshots: [Snapshot] { ScrollSnapshots.all }

    func run() async throws -> Capture? {
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        guard let area = try await CaptureService.shared.selectArea(prompt: String(localized: "Select the part that scrolls")) else { return nil }
        guard let image = try await ScrollSession(area: area).run() else { return nil }
        return Capture(image: image, scale: area.scale, appName: app, screenRect: area.appKitRect)
    }
}
