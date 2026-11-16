import Testing
@testable import TelekinCore

@Test(arguments: [(Hat.up, StickDirection.up), (.down, .down), (.left, .left), (.right, .right)])
func aCardinalHatPressesThatDirectionAndTheFreeStick(hat: Hat, direction: StickDirection) {
    let stick = simpleStick(hat: hat, previous: [])
    #expect(stick.pressed == [.stick(direction), .freeStick])
}

@Test func aNeutralHatReleasesEverything() {
    let stick = simpleStick(hat: nil, previous: [.stick(.up), .freeStick])
    #expect(stick.pressed == [])
    #expect(stick.vector == .zero)
}

@Test func aDiagonalPressesAtMostOneDirection() {
    for hat in [Hat.upRight, .upLeft, .downRight, .downLeft] {
        let directions = simpleStick(hat: hat, previous: []).pressed.filter { $0.movedStick != nil && $0.kind == .trigger }
        #expect(directions.count == 1)
    }
}

@Test func aDiagonalWithoutAHeldDirectionPicksTheVerticalOne() {
    #expect(simpleStick(hat: .upRight, previous: []).pressed == [.stick(.up), .freeStick])
    #expect(simpleStick(hat: .downLeft, previous: []).pressed == [.stick(.down), .freeStick])
}

@Test func aDiagonalKeepsAHeldNeighbourDirection() {
    #expect(simpleStick(hat: .upRight, previous: [.stick(.right), .freeStick]).pressed == [.stick(.right), .freeStick])
    #expect(simpleStick(hat: .downLeft, previous: [.stick(.left), .freeStick]).pressed == [.stick(.left), .freeStick])
}

@Test func aHeldDirectionThatIsNotANeighbourIsReplaced() {
    #expect(simpleStick(hat: .upRight, previous: [.stick(.left), .freeStick]).pressed == [.stick(.up), .freeStick])
}

@Test func theFreeStickIsPressedForAllEightValues() {
    for hat in [Hat.up, .upRight, .right, .downRight, .down, .downLeft, .left, .upLeft] {
        #expect(simpleStick(hat: hat, previous: []).pressed.contains(.freeStick))
    }
}

@Test func theVectorHasAFixedLengthInTheHatsDirection() {
    #expect(simpleStick(hat: .up, previous: []).vector == StickVector(x: 0, y: SimpleStick.deflection))
    #expect(simpleStick(hat: .left, previous: []).vector == StickVector(x: -SimpleStick.deflection, y: 0))
    let diagonal = simpleStick(hat: .upRight, previous: []).vector
    #expect(abs((diagonal.x * diagonal.x + diagonal.y * diagonal.y).squareRoot() - SimpleStick.deflection) < 1e-9)
    #expect(diagonal.x > 0 && diagonal.y > 0)
}
