import Foundation
import os

private let clock: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter
}()

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Telekin", category: "app")

/// One line to stdout (`make run` sends it to build/app.log) and to the system
/// log, so the installed app can be read too:
/// `log show --last 30m --predicate 'process == "Telekin" AND category == "app"'`.
///
/// `detail` is what the user mapped or which app is in front: it goes to stdout, but into the system log only as a
/// private value, which the system log persists redacted, so a log file never says what someone pressed or used.
func log(_ message: String, private detail: String? = nil) {
    print("\(clock.string(from: Date()))  \(message)\(detail.map { " \($0)" } ?? "")")
    if let detail {
        logger.notice("\(message, privacy: .public) \(detail, privacy: .private)")
    } else {
        logger.notice("\(message, privacy: .public)")
    }
}
