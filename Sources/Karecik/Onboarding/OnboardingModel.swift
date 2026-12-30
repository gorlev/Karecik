import Observation
import SwiftUI

@Observable
final class OnboardingModel {
    enum Step: Int, CaseIterable { case welcome, permission, tryIt, keys }
    static let resumeKey = "onboardingStep"

    let steps: [Step]
    private(set) var step: Step
    var granted: Bool
    /// A fixed moment of every animation, for snapshots.
    let frozen: Double?
    let showsDemoCapture: Bool
    var didPractise = false
    let keys: KeyWatcher
    @ObservationIgnored var close: () -> Void = {}

    init(steps: [Step], step: Step, granted: Bool = false, frozen: Double? = nil, showsDemoCapture: Bool = false, keys: KeyWatcher = KeyWatcher()) {
        self.steps = steps; self.step = step; self.granted = granted
        self.keys = keys
        self.frozen = frozen; self.showsDemoCapture = showsDemoCapture
    }

    var isAlone: Bool { steps.count == 1 }
    var isLast: Bool { step == steps.last }
    var canGoBack: Bool { step != steps.first }

    func advance() {
        guard let i = steps.firstIndex(of: step) else { return }
        if i + 1 < steps.count { go(to: steps[i + 1]) } else { finish() }
    }
    func back() {
        guard let i = steps.firstIndex(of: step), i > 0 else { return }
        go(to: steps[i - 1])
    }

    private func go(to next: Step) {
        withAnimation(Theme.gentle) { step = next }
        UserDefaults.standard.set(next.rawValue, forKey: Self.resumeKey)
    }

    private func finish() {
        if !isAlone {
            AppSettings.shared.didOnboard = true
            UserDefaults.standard.removeObject(forKey: Self.resumeKey)
        }
        close()
    }

    /// Runs while the permission step is visible.
    func pollPermission() async {
        guard frozen == nil else { return }
        while !Task.isCancelled {
            let now = Permissions.screenRecording
            if now != granted { withAnimation(Theme.snap) { granted = now } }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
