# swift, codesign and ditto come from the system toolchain (Xcode), never from Nix.

APP := build/Telekin.app
BIN := .build/release/Telekin
SOURCES := Package.swift $(shell find Sources -name '*.swift')
LOG := $(CURDIR)/build/app.log
# The signing identity: a certificate name as `security find-identity -v -p codesigning` lists it (a part of the
# name is enough). Without it the bundle is signed ad hoc, which still runs; macOS then ties the Accessibility grant
# to the build itself, so it has to be granted again after every rebuild.
SIGN_IDENTITY ?= Apple Development
SIGN_ID = $(shell security find-identity -v -p codesigning 2>/dev/null | grep -qF '$(SIGN_IDENTITY)' && echo '$(SIGN_IDENTITY)' || echo -)
define SIGN_NOTE
@if [ "$(SIGN_ID)" = "-" ]; then echo "make: no '$(SIGN_IDENTITY)' certificate found, signed ad hoc: the Accessibility grant has to be renewed after each rebuild"; fi
endef
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

.PHONY: test check app run install stop clean probe battery-probe probe-ui probe-app live-check

test:
	swift test

# Opt-in UI harness (see CLAUDE.md, "UI performance"): the debug build in a small bundle of its own, so it has a
# real run loop and can become the active app, started with --pointer-probe. It opens a visible, key window and
# drives the pointer in-process. A throwaway home folder keeps it off the user's real files. Passes when its output
# says RESULT PASS. PROFILE=1 also records a Time Profiler trace of the sweep (tools/probe-profile.sh, hard time
# limits, the probe always quits) into build/probe-ui.trace; PROBE_ARGS="--driver=hid" adds launch arguments.
PROBE_APP := build/TelekinProbe.app
PROBE_LOG := $(CURDIR)/build/probe-ui.log
# FOCUS=1: the opt-in setup that takes focus (regular app, started in the foreground, window made key).
ifdef FOCUS
override PROBE_ARGS += --focus
PROBE_OPEN := open
PROBE_UIELEMENT := NO
else
PROBE_OPEN := open -g
PROBE_UIELEMENT := YES
endif

# probe-app: builds and signs the probe bundle without starting it (e.g. to check the Accessibility grant first).
probe-app: $(SOURCES) Info.plist
	swift build --product Telekin
	rm -rf $(PROBE_APP) build/probe-home
	mkdir -p $(PROBE_APP)/Contents/MacOS build/probe-home
	cp .build/debug/Telekin $(PROBE_APP)/Contents/MacOS/Telekin
	cp Info.plist $(PROBE_APP)/Contents/Info.plist
	plutil -replace CFBundleIdentifier -string de.kbct.telekin.probe $(PROBE_APP)/Contents/Info.plist
	# No Bluetooth purpose string: the probe must never use Bluetooth. A missed access then ends the process with a
	# crash report naming the caller (~/Library/Logs/DiagnosticReports/Telekin-*.ips) instead of a permission
	# prompt that keeps the app from becoming active.
	plutil -replace LSUIElement -bool $(PROBE_UIELEMENT) $(PROBE_APP)/Contents/Info.plist
	plutil -remove NSBluetoothAlwaysUsageDescription $(PROBE_APP)/Contents/Info.plist
	# Signed like the app: with a certificate the designated requirement is bundle ID + certificate, so an
	# Accessibility grant for TelekinProbe (needed by --driver=hid to post events) survives rebuilds; ad hoc it does not.
	codesign --force --sign "$(SIGN_ID)" --entitlements tools/probe.entitlements $(PROBE_APP)
	$(SIGN_NOTE)

# NOBUILD=1: starts the bundle as it is (built before with `make probe-app`, same FOCUS), so a run the user waits for
# starts at once and keeps the CDHash whose Accessibility grant was checked.
probe-ui: $(if $(NOBUILD),,probe-app)
	@test -d $(PROBE_APP) || { echo "probe-ui: no $(PROBE_APP); run make probe-app first"; exit 1; }
	@test "$$(plutil -extract LSUIElement raw $(PROBE_APP)/Contents/Info.plist)" = "$(if $(filter YES,$(PROBE_UIELEMENT)),true,false)" || { echo "probe-ui: $(PROBE_APP) was built with another FOCUS setting; run make probe-app with the same FOCUS"; exit 1; }
	rm -f $(PROBE_LOG)
ifdef PROFILE
	PROBE_OPEN="$(PROBE_OPEN)" tools/probe-profile.sh $(PROBE_APP) $(PROBE_LOG) $(CURDIR)/build/probe-ui.trace --sweeps=5 $(if $(findstring --driver=,$(PROBE_ARGS)),,--driver=send) $(PROBE_ARGS)
else
	$(PROBE_OPEN) -W -n --env CFFIXED_USER_HOME=$(CURDIR)/build/probe-home --stdout $(PROBE_LOG) --stderr $(PROBE_LOG) $(PROBE_APP) --args --pointer-probe $(PROBE_ARGS)
	cat $(PROBE_LOG)
	grep -q "RESULT PASS" $(PROBE_LOG) || { echo "probe-ui: no RESULT PASS; a crash report in ~/Library/Logs/DiagnosticReports/ may say why"; exit 1; }
endif

# The architecture rules from the spec snapshot (spec/files/Telekin - Architecture.json).
check:
	swift tools/check.swift

$(BIN): $(SOURCES)
	swift build -c release --product Telekin

# live-check: a manual check of the Settings window's cursor, automated, against the INSTALLED Telekin (LiveCheck.swift, run from
# the probe bundle without FOCUS; takes focus, opens Settings and moves the real cursor for ~40 s: only on the user's go).
# INSTALL=1: check, make install, check again. DRY=1: only what needs no focus, window or cursor move.
live-check: $(if $(NOBUILD),,probe-app)
	@test -d $(PROBE_APP) || { echo "live-check: no $(PROBE_APP); run make probe-app first"; exit 1; }
	@test "$$(plutil -extract LSUIElement raw $(PROBE_APP)/Contents/Info.plist)" = true || { echo "live-check: $(PROBE_APP) was built with FOCUS=1; run make probe-app without it"; exit 1; }
	$(if $(INSTALL),INSTALL=1) tools/live-check.sh $(PROBE_APP) $(CURDIR)/build $(if $(DRY),--dry) $(LIVE_ARGS)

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

# Signed with SIGN_IDENTITY (an Apple Development certificate, free with a Personal Team in Xcode, renewed yearly):
# the designated requirement is bundle ID + certificate instead of a code hash, so the Accessibility grant survives
# rebuilds.
$(APP)/Contents/_CodeSignature/CodeResources: $(APP)/Contents/MacOS/Telekin $(APP)/Contents/Info.plist \
		$(APP)/Contents/Resources/AppIcon.icns $(APP)/Contents/Resources/MenuBarIcon.svg \
		$(APP)/Contents/Resources/JoyConLeft.svg $(APP)/Contents/Resources/JoyConRight.svg \
		$(APP)/Contents/Resources/Gamepad.svg
	codesign --force --sign "$(SIGN_ID)" $(APP)
	$(SIGN_NOTE)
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
