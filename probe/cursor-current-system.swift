import AppKit
func fp(_ c: NSCursor?) -> String {
    guard let c else { return "nil" }
    let img = c.image
    let data = img.tiffRepresentation ?? Data()
    var h = 5381; for b in data.prefix(200000) { h = (h &* 33) ^ Int(b) }
    return "hot=\(c.hotSpot) size=\(img.size) reps=\(img.representations.map { "\($0.pixelsWide)x\($0.pixelsHigh)" }) hash=\(h)"
}
func main() {
    _ = NSApplication.shared
    MainActor.assumeIsolated {
        print("currentSystem:", fp(NSCursor.currentSystem))
        print("arrow:        ", fp(NSCursor.arrow))
        print("iBeam:        ", fp(NSCursor.iBeam))
        print("same object as arrow:", NSCursor.currentSystem === NSCursor.arrow)
        print("seed:", CGSCurrentCursorSeedProxy())
    }
}
@_silgen_name("CGSCurrentCursorSeed") func CGSCurrentCursorSeed() -> Int32
func CGSCurrentCursorSeedProxy() -> Int32 { CGSCurrentCursorSeed() }
main()
