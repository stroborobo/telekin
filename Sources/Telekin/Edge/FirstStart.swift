import Foundation

/// Whether this is the first start ever: a flag in the app's `UserDefaults`.
enum FirstStart {
    /// True once, on the first call of the first start; the flag is set at once.
    static func consume() -> Bool {
        let firstStart = !UserDefaults.standard.bool(forKey: "launchedBefore")
        UserDefaults.standard.set(true, forKey: "launchedBefore")
        return firstStart
    }
}
