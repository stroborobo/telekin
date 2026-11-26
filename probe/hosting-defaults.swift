import AppKit
import SwiftUI
func main() {
    _ = NSApplication.shared
    MainActor.assumeIsolated {
        let c = NSHostingController(rootView: Text("x"))
        let v = NSHostingView(rootView: Text("x"))
        print("controller view class:", type(of: c.view), "superclass:", String(describing: c.view.superclass))
        print("controller sizing:", c.sizingOptions.rawValue, "bridging:", c.sceneBridgingOptions.rawValue)
        print("view sizing:", v.sizingOptions.rawValue, "bridging:", v.sceneBridgingOptions.rawValue)
        if let hv = c.view as? NSHostingView<Text> { print("controller's view sizing:", hv.sizingOptions.rawValue, "bridging:", hv.sceneBridgingOptions.rawValue) }
        print("all:", NSHostingSceneBridgingOptions.all.rawValue, "title:", NSHostingSceneBridgingOptions.title.rawValue, "toolbars:", NSHostingSceneBridgingOptions.toolbars.rawValue)
        print("sizing: min", NSHostingSizingOptions.minSize.rawValue, "intrinsic", NSHostingSizingOptions.intrinsicContentSize.rawValue, "max", NSHostingSizingOptions.maxSize.rawValue, "preferred", NSHostingSizingOptions.preferredContentSize.rawValue)
    }
}
main()
