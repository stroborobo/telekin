import Foundation

private let clock: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter
}()

/// One line to stdout; `make run` sends it to build/app.log.
func log(_ message: String) {
    print("\(clock.string(from: Date()))  \(message)")
}
