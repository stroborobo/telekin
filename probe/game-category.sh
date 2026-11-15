#!/bin/bash
# Launches a stub app that declares a games category and checks that its
# category is readable from a running-application list, the way GameWatcher
# reads it. Does not touch Telekin's settings.
set -eu
dir=$(mktemp -d)
app="$dir/StubGame.app"
mkdir -p "$app/Contents/MacOS"
printf '#!/bin/bash\nexec sleep 60\n' > "$app/Contents/MacOS/StubGame"
chmod +x "$app/Contents/MacOS/StubGame"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>test.stubgame</string>
<key>CFBundleExecutable</key><string>StubGame</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSApplicationCategoryType</key><string>public.app-category.role-playing-games</string>
</dict></plist>
PLIST
cat > "$dir/check.swift" <<'SWIFT'
import AppKit
func main() {
    let found = NSWorkspace.shared.runningApplications.compactMap { app -> String? in
        guard app.bundleIdentifier == "test.stubgame", let url = app.bundleURL else { return nil }
        return Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
    }
    print(found.first ?? "NOT FOUND")
}
main()
SWIFT
open -g -a "$app"
sleep 3
swiftc -o "$dir/check" "$dir/check.swift" 2>/dev/null
"$dir/check"
pkill -f StubGame || true
