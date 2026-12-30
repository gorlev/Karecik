import AppKit
import Observation

@Observable
final class ScreenRecorder {
    static let shared = ScreenRecorder()
    static var snapshots: [Snapshot] { [] }
    private(set) var isRecording = false
    /// Starts with an area selection, or stops and saves the running recording.
    func toggle() {}
}
