import Observation
import ServiceManagement

/// Opening at login through the system's login items.
@Observable
final class LoginItem {
    static let shared = LoginItem()
    private(set) var isOn = SMAppService.mainApp.status == .enabled
    private(set) var needsApproval = SMAppService.mainApp.status == .requiresApproval
    private(set) var error: String?

    func set(_ on: Bool) {
        error = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { self.error = error.localizedDescription }
        refresh()
    }

    /// The person can also change this in System Settings.
    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled
        needsApproval = status == .requiresApproval
    }
}
