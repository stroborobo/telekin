// Read-only probe for spec 1.3.0 (FrontAppChanges): what NSWorkspace names as frontmost and which running apps
// have a Dock icon (activationPolicy .regular). Prints bundle identifiers only; activates nothing.
// Run: swift probe/front-app.swift [seconds]   (listens for didActivateApplicationNotification that long)
import AppKit

func main() {
    let seconds = Double(CommandLine.arguments.dropFirst().first ?? "0") ?? 0
    print("frontmost:", NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")
    let regular = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
    print("regular apps:", regular.count, "without bundle id:", regular.filter { $0.bundleIdentifier == nil }.count)
    let observer = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        print("activated:", app?.bundleIdentifier ?? "nil")
    }
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    NSWorkspace.shared.notificationCenter.removeObserver(observer)
}

main()
