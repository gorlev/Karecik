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

extension AppSettings.ImageFormat {
    var title: String {
        switch self {
        case .auto: String(localized: "Automatic")
        case .png: "PNG"
        case .jpeg: "JPEG"
        case .heic: "HEIC"
        }
    }
}

extension AppSettings.EscapeAction {
    var title: String {
        switch self {
        case .close: String(localized: "Closes it")
        case .copyAndClose: String(localized: "Copies and closes it")
        case .saveAndClose: String(localized: "Saves and closes it")
        }
    }
}

extension AppSettings.WindowBackground {
    var title: String {
        switch self {
        case .transparentShadow: String(localized: "Shadow")
        case .transparent: String(localized: "Clear")
        case .wallpaper: String(localized: "Wallpaper")
        case .solid: String(localized: "Solid")
        }
    }
}

extension AppSettings.ColorFormat {
    var title: String {
        switch self {
        case .hex: String(localized: "Hex")
        case .hexBare: String(localized: "Hex without #")
        case .rgb: "RGB"
        case .hsl: "HSL"
        case .oklch: "OKLCH"
        case .swiftUI: "SwiftUI Color"
        case .cssRGB: "CSS rgb()"
        }
    }
}

extension AppSettings.UploadKind {
    var title: String {
        switch self {
        case .off: String(localized: "Off")
        case .s3: String(localized: "S3 storage")
        case .custom: String(localized: "My own address")
        }
    }
}

extension AppSettings.RecordFormat {
    var title: String {
        switch self {
        case .mp4: String(localized: "Video (MP4)")
        case .gif: String(localized: "GIF")
        }
    }
}
