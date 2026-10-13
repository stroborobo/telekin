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
func log(_ message: String) {
    print("\(clock.string(from: Date()))  \(message)")
    logger.notice("\(message, privacy: .public)")
}
