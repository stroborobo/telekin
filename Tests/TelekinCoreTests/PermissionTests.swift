import Testing
@testable import TelekinCore

@Test func theFirstStartOpensSettingsWithoutPromptWhenGranted() {
    let (state, outputs) = reduce(AppState(), .appStarted(firstStart: true, granted: true), now: t0)
    #expect(state.permissionGranted)
    #expect(outputs == [.openSettings(permissionPrompt: false)])
}

@Test func aStartWithoutPermissionOpensSettingsWithThePrompt() {
    let (state, outputs) = reduce(AppState(), .appStarted(firstStart: false, granted: false), now: t0)
    #expect(!state.permissionGranted)
    #expect(outputs == [.openSettings(permissionPrompt: true)])
}

@Test func aLaterStartWithPermissionStaysInTheMenuBar() {
    let (_, outputs) = reduce(AppState(), .appStarted(firstStart: false, granted: true), now: t0)
    #expect(outputs == [])
}

@Test func aPermissionCheckUpdatesTheState() {
    let (granted, _) = reduce(AppState(), .permissionChecked(granted: true), now: t0)
    #expect(granted.permissionGranted)
    let (revoked, _) = reduce(granted, .permissionChecked(granted: false), now: t0)
    #expect(!revoked.permissionGranted)
}
