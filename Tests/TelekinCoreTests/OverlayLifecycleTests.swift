import Testing
@testable import TelekinCore

@Test func theLatestShowIsTheCurrentOne() {
    var life = OverlayLifecycle()
    let first = life.show()
    #expect(life.isCurrent(first))
    let second = life.show()
    #expect(!life.isCurrent(first), "a close or fade-out of the replaced overlay must do nothing")
    #expect(life.isCurrent(second))
}
