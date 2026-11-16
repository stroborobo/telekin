import AppKit
import CoreGraphics

/// The "send events" permission (Privacy & Security > Accessibility).
enum Permission {
    /// Probes the real capability: an active event tap can only be created
    /// with the Accessibility grant. `CGPreflightPostEventAccess` alone can
    /// answer stale.
    static func granted() -> Bool {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
                                          userInfo: nil)
        else { return false }
        CFMachPortInvalidate(tap)
        return true
    }

    /// Puts Telekin into the Accessibility list (so it only needs switching
    /// on) and opens that pane.
    static func openSystemSettings() {
        _ = CGRequestPostEventAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// Checks the grant at short intervals: it can change any time in System Settings.
    static func watch(onCheck: @escaping (Bool) -> Void) {
        let permissionTimer = Timer(timeInterval: 2, repeats: true) { _ in onCheck(granted()) }
        RunLoop.main.add(permissionTimer, forMode: .common)
    }
}
