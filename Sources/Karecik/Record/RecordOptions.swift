import Foundation

/// Choices of the recording bar. They live in the app settings, so the bar remembers them.
@Observable
final class RecordOptions {
    private let settings: AppSettings
    private let store: UserDefaults
    private static let cursorKey = "recordCursor"

    /// The pointer belongs in most recordings, unlike in most screenshots.
    var showsCursor: Bool { didSet { store.set(showsCursor, forKey: Self.cursorKey) } }

    init(settings: AppSettings = .shared, store: UserDefaults = .standard) {
        self.settings = settings
        self.store = store
        showsCursor = store.object(forKey: Self.cursorKey) as? Bool ?? true
    }

    var format: AppSettings.RecordFormat {
        get { settings.recordFormat }
        set { settings.recordFormat = newValue }
    }
    var microphone: Bool {
        get { settings.recordMicrophone }
        set { settings.recordMicrophone = newValue }
    }
    var systemAudio: Bool {
        get { settings.recordSystemAudio }
        set { settings.recordSystemAudio = newValue }
    }
    var clicks: Bool {
        get { settings.recordClicks }
        set { settings.recordClicks = newValue }
    }

    // GIFs are silent.
    var usesMicrophone: Bool { microphone && format == .mp4 }
    var usesSystemAudio: Bool { systemAudio && format == .mp4 }
    var framesPerSecond: Int { min(60, max(10, settings.recordFPS)) }
}
