import Foundation
import ServiceManagement

/// "Open at Login": the app as a login item of macOS.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// A failure is logged; the caller reads `isEnabled` afterwards for what holds.
    static func set(enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log("open at login: \(error.localizedDescription)")
        }
    }
}
