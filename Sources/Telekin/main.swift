import AppKit

func main() {
    setvbuf(stdout, nil, _IOLBF, 0)
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    #if DEBUG
    // `--pointer-probe --focus` needs a regular app to become active and key; never in a release build.
    let probeFocus = CommandLine.arguments.contains("--pointer-probe") && CommandLine.arguments.contains("--focus")
    app.setActivationPolicy(probeFocus ? .regular : .accessory)
    #else
    app.setActivationPolicy(.accessory)
    #endif
    app.run()
}

main()
