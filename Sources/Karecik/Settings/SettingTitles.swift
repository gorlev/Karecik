import Foundation

extension AppSettings.AfterCapture {
    var title: String {
        switch self {
        case .preview: String(localized: "Show a small preview")
        case .editor: String(localized: "Open the editor")
        case .nothing: String(localized: "Do nothing more")
        }
    }
}
