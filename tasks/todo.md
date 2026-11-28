# Telekin 1.5.1 tasks

Commands: `make test`, `make check`, `make app`.

- [x] A1 Unreadable settings file never overwritten (tests: unreadable, failed move-aside, no save after)
- [x] A2 Unknown-field check independent of array order; modifier sets written sorted (test with old file)
- [x] A3 Reject duplicate device type and duplicate mapping ids; clamp dead zone both ends
- [x] A4 Accept explicit defaults (`extraModifiers: []`, `family: joyCon`)
- [x] B5 Button-up click count of its own button
- [x] B6 Joy-Con battery clamp
- [x] B7 Remove wasted mouse speed computation, redundant branch in Layers
- [x] B8 Move doc line to `recordingDropsStick`
- [x] B16 JoyConDecoder doc comment true, side verified
- [x] C9 Private logging of mappings and front app in release
- [x] C10 Zero Joy-Con stick on disconnect
- [x] C11 KeyRecording deinit; JoyConHID callback unregistered before buffer freed
- [x] C12 Clear storage error after a successful save
- [x] C13 Test for SettingsHostingView.cursorUpdate
- [x] D14 Bundle id `de.kbct.telekin`
- [x] D15 Comments without name, report numbers, dates, design numbers
- [x] D17 Neutral app names in previews and tests
- [x] D18 Placeholders for Bluetooth addresses in one report
- [x] E19 Signing identity variable, ad hoc fallback
- [x] E20 README rewrite, `docs/DECISIONS.md`
- [x] Report
