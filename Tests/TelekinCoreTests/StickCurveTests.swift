import Testing
@testable import TelekinCore

@Test func aCentredStickDoesNotMove() {
    #expect(StickCurve.velocity(.zero, maxSpeed: 1600) == StickVector(x: 0, y: 0))
}

@Test func fullDeflectionMovesAtMaximumSpeed() {
    #expect(StickCurve.velocity(StickVector(x: 1, y: 0), maxSpeed: 1600) == StickVector(x: 1600, y: 0))
}

@Test func smallDeflectionIsMuchSlowerThanLinear() {
    // A quarter of the way gives a sixteenth of the speed: precise near the centre.
    #expect(StickCurve.velocity(StickVector(x: 0, y: 0.25), maxSpeed: 1600) == StickVector(x: 0, y: 100))
}

@Test func theDirectionIsKept() {
    let velocity = StickCurve.velocity(StickVector(x: -0.6, y: 0.8), maxSpeed: 1000)
    #expect(abs(velocity.x - -600) < 0.001)
    #expect(abs(velocity.y - 800) < 0.001)
}
