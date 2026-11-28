# Telekin 1.5.1 tasks

Commands: `make test`, `make check`, `make app`.

- [ ] A1 Unreadable settings file never overwritten (tests: unreadable, failed move-aside, no save after)
- [ ] A2 Unknown-field check independent of array order; modifier sets written sorted (test with old file)
- [ ] A3 Reject duplicate device type and duplicate mapping ids; clamp dead zone both ends
- [ ] A4 Accept explicit defaults (`extraModifiers: []`, `family: joyCon`)
- [ ] B5 Button-up click count of its own button
- [ ] B6 Joy-Con battery clamp
- [ ] B7 Remove wasted mouse speed computation, redundant branch in Layers
- [ ] B8 Move doc line to `recordingDropsStick`
- [ ] B16 JoyConDecoder doc comment true, side verified
- [ ] C9 Private logging of mappings and front app in release
- [ ] C10 Zero Joy-Con stick on disconnect
- [ ] C11 KeyRecording deinit; JoyConHID callback unregistered before buffer freed
- [ ] C12 Clear storage error after a successful save
- [ ] C13 Test for SettingsHostingView.cursorUpdate
- [ ] D14 Bundle id `de.kbct.telekin`
- [ ] D15 Comments without name, report numbers, dates, design numbers
- [ ] D17 Neutral app names in previews and tests
- [ ] D18 Placeholders for Bluetooth addresses in one report
- [ ] E19 Signing identity variable, ad hoc fallback
- [ ] E20 README rewrite, `docs/DECISIONS.md`
- [ ] Report
