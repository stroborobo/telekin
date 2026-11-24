# swift, codesign and ditto come from the system toolchain (Xcode), never from Nix.

APP := build/Telekin.app
BIN := .build/release/Telekin
SOURCES := Package.swift $(shell find Sources -name '*.swift')
LOG := $(CURDIR)/build/app.log
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

.PHONY: test check app run install stop clean probe battery-probe probe-ui

test:
	swift test

# Opt-in UI harness: opens a visible, key window and drives the pointer in-process (see CLAUDE.md, "UI performance").
probe-ui:
	TELEKIN_UI_PROBE=1 swift test --filter PointerHarness

# The architecture rules from the spec snapshot (spec/files/Telekin - Architecture.json).
check:
	swift tools/check.swift

$(BIN): $(SOURCES)
	swift build -c release --product Telekin

$(APP)/Contents/MacOS/Telekin: $(BIN)
	mkdir -p $(@D)
	cp $(BIN) $@

# The build number is the commit count, written into the bundle's copy only, so
# the source Info.plist stays stable. The stamp changes only with the count, so
# an unchanged tree is not signed again.
.PHONY: FORCE
FORCE:

build/build-number: FORCE
	mkdir -p $(@D)
	echo "$$(git rev-list --count HEAD)" | cmp -s - $@ || git rev-list --count HEAD > $@

$(APP)/Contents/Info.plist: Info.plist build/build-number
	mkdir -p $(@D)
	cp Info.plist $@
	plutil -replace CFBundleVersion -string "$$(cat build/build-number)" $@

build/AppIcon.icns: Resources/telekin-icon-fullbleed.svg tools/makeicon.swift
	rm -rf build/AppIcon.iconset
	swift tools/makeicon.swift Resources/telekin-icon-fullbleed.svg build/AppIcon.iconset
	iconutil -c icns -o $@ build/AppIcon.iconset

$(APP)/Contents/Resources/AppIcon.icns: build/AppIcon.icns
	mkdir -p $(@D)
	cp $< $@

$(APP)/Contents/Resources/MenuBarIcon.svg: Resources/telekin-menubar.svg
	mkdir -p $(@D)
	cp $< $@

# The overlay's device pictures, straight from the spec snapshot (the only source).
$(APP)/Contents/Resources/JoyConLeft.svg: spec/files/Telekin\ -\ Joy-Con\ left.svg
	mkdir -p $(@D)
	cp "spec/files/Telekin - Joy-Con left.svg" $@

$(APP)/Contents/Resources/JoyConRight.svg: spec/files/Telekin\ -\ Joy-Con\ right.svg
	mkdir -p $(@D)
	cp "spec/files/Telekin - Joy-Con right.svg" $@

$(APP)/Contents/Resources/Gamepad.svg: spec/files/Telekin\ -\ Gamepad.svg
	mkdir -p $(@D)
	cp "spec/files/Telekin - Gamepad.svg" $@

# Signed with Bo's Apple Development certificate (free Personal Team, renewed
# yearly in Xcode): the designated requirement is bundle ID + certificate
# instead of a code hash, so the Accessibility grant survives rebuilds.
$(APP)/Contents/_CodeSignature/CodeResources: $(APP)/Contents/MacOS/Telekin $(APP)/Contents/Info.plist \
		$(APP)/Contents/Resources/AppIcon.icns $(APP)/Contents/Resources/MenuBarIcon.svg \
		$(APP)/Contents/Resources/JoyConLeft.svg $(APP)/Contents/Resources/JoyConRight.svg \
		$(APP)/Contents/Resources/Gamepad.svg
	codesign --force --sign "Apple Development" $(APP)
	touch $@

app: $(APP)/Contents/_CodeSignature/CodeResources

# Launched through LaunchServices so the app gets its own permission entry;
# its output goes to build/app.log.
run: app stop
	open -W --stdout $(LOG) --stderr $(LOG) $(APP)

install: app stop
	rm -rf /Applications/Telekin.app
	ditto $(APP) /Applications/Telekin.app
	# A fresh date and registration, or Finder and the About panel keep a cached icon.
	touch /Applications/Telekin.app
	$(LSREGISTER) -f /Applications/Telekin.app
	open /Applications/Telekin.app

stop:
	pkill -x Telekin || true

build/hidprobe: tools/hidprobe.swift
	mkdir -p $(@D)
	swiftc -O -o $@ $<

# Logs the Joy-Con's raw input reports. Reads without exclusive access, so it
# runs beside Telekin and sees whichever report mode Telekin has set.
probe: build/hidprobe
	$<

build/batteryprobe: tools/batteryprobe.swift
	mkdir -p $(@D)
	swiftc -O -o $@ $<

# Logs the battery level of connected Joy-Cons for DURATION seconds (default 15).
battery-probe: build/batteryprobe
	$< $(DURATION)

clean:
	rm -rf build .build
