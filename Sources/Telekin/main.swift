import AppKit

func main() {
    setvbuf(stdout, nil, _IOLBF, 0)
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // The pointer probe (make probe-ui) needs a regular app that can become active and key; set before the run loop
    // starts, not switched afterwards.
    app.setActivationPolicy(CommandLine.arguments.contains("--pointer-probe") ? .regular : .accessory)
    app.run()
}

main()
