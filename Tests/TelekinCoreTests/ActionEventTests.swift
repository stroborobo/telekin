import Foundation
import Testing
@testable import TelekinCore

// From an Output to the events Telekin would post: nothing is posted, the system is replaced by values.

private final class Pointer {
    var location = Point(x: 100, y: 100)
}

private func environment(at now: Date = t0, pointer: Pointer = Pointer(),
                         character: @escaping (Int, KeyLayer) -> String? = { _, _ in nil }) -> ActionEnvironment {
    ActionEnvironment(now: now, cursor: { pointer.location }, doubleClickInterval: 0.5, character: character)
}

private func row(_ effect: Effect, keys: KeyCombo? = nil) -> Mapping {
    mapping([], .button("A"), Action(effect: effect, keys: keys))
}

private func events(_ state: inout ActionEventState, _ output: Output, env: ActionEnvironment = environment()) -> [SystemEvent] {
    state.perform(output, env: env).events
}

// MARK: keys

private let combo = KeyCombo(modifiers: [.command, .shift], key: "F5")

@Test func aKeyComboIsHeldAndReleasedLikeAKeyboardDoes() {
    var state = ActionEventState()
    let rowF5 = row(.keyCombo, keys: combo)
    let fn: Set<KeyModifier> = [.shift, .command, .function]  // F5 carries fn by itself
    #expect(events(&state, .actionStarted(rowF5)) == [
        .key(KeyEvent(keyCode: 56, down: true, isModifier: true, flags: [.shift])),
        .key(KeyEvent(keyCode: 55, down: true, isModifier: true, flags: [.shift, .command])),
        .key(KeyEvent(keyCode: 96, down: true, isModifier: false, flags: fn)),
    ])
    #expect(events(&state, .actionEnded(rowF5)) == [
        .key(KeyEvent(keyCode: 96, down: false, isModifier: false, flags: fn)),
        .key(KeyEvent(keyCode: 55, down: false, isModifier: true, flags: [.shift])),
        .key(KeyEvent(keyCode: 56, down: false, isModifier: true, flags: [])),
    ])
}

@Test func aTapIsDownThenUpAtOnceWithTheModifiersAroundTheKey() {
    var state = ActionEventState()
    let fn: Set<KeyModifier> = [.shift, .command, .function]
    #expect(events(&state, .actionTapped(row(.keyCombo, keys: combo))) == [
        .key(KeyEvent(keyCode: 56, down: true, isModifier: true, flags: [.shift])),
        .key(KeyEvent(keyCode: 55, down: true, isModifier: true, flags: [.shift, .command])),
        .key(KeyEvent(keyCode: 96, down: true, isModifier: false, flags: fn)),
        .key(KeyEvent(keyCode: 96, down: false, isModifier: false, flags: fn)),
        .key(KeyEvent(keyCode: 55, down: false, isModifier: true, flags: [.shift])),
        .key(KeyEvent(keyCode: 56, down: false, isModifier: true, flags: [])),
    ])
}

@Test func aTapOfAPlainKeyIsItsDownAndUpEvent() {
    var state = ActionEventState()
    // Esc is key code 53 and carries no fn.
    #expect(events(&state, .actionTapped(row(.keyCombo, keys: KeyCombo(modifiers: [], key: "Esc")))) == [
        .key(KeyEvent(keyCode: 53, down: true, isModifier: false, flags: [])),
        .key(KeyEvent(keyCode: 53, down: false, isModifier: false, flags: [])),
    ])
}

@Test func aTapOfAMouseButtonIsAPressAndARelease() {
    var state = ActionEventState()
    let at = Point(x: 100, y: 100)
    #expect(events(&state, .actionTapped(row(.rightClick))) == [
        .mouseButton(.right, down: true, clickCount: 1, at: at),
        .mouseButton(.right, down: false, clickCount: 1, at: at),
    ])
}

@Test func aCharacterIsFoundOnTheCurrentLayout() {
    var state = ActionEventState()
    // On this layout key code 6 types "Z" on the base layer.
    let result = events(&state, .actionStarted(row(.keyCombo, keys: KeyCombo(modifiers: [.command], key: "Z"))),
                        env: environment(character: { code, layer in code == 6 && layer == .base ? "z" : nil }))
    #expect(result.last == .key(KeyEvent(keyCode: 6, down: true, isModifier: false, flags: [.command])))
}

@Test func aCharacterNoKeyTypesSendsNothing() {
    var state = ActionEventState()
    let unknown = KeyCombo(modifiers: [], key: "Ž")
    #expect(events(&state, .actionStarted(row(.keyCombo, keys: unknown))) == [.keyNotTypable(unknown)])
}

@Test func aRowWithoutActionOrKeysSendsNothing() {
    var state = ActionEventState()
    #expect(events(&state, .actionStarted(mapping([], .button("A"), nil))) == [])
    #expect(events(&state, .actionStarted(row(.keyCombo))) == [])
    #expect(events(&state, .openSettings(permissionPrompt: false)) == [])
}

@Test func missionControlIsOpenedOnStartOnly() {
    var state = ActionEventState()
    #expect(events(&state, .actionStarted(row(.missionControl))) == [.openMissionControl])
    #expect(events(&state, .actionEnded(row(.missionControl))) == [])
}

// MARK: mouse buttons

@Test func aClickIsAPressAndARelease() {
    var state = ActionEventState()
    let click = row(.leftClick)
    let at = Point(x: 100, y: 100)
    #expect(events(&state, .actionStarted(click)) == [.mouseButton(.left, down: true, clickCount: 1, at: at)])
    #expect(events(&state, .actionEnded(click)) == [.mouseButton(.left, down: false, clickCount: 1, at: at)])
}

@Test func theOtherButtonsHaveTheirOwnEvents() {
    var state = ActionEventState()
    #expect(events(&state, .actionStarted(row(.rightClick))).first == .mouseButton(.right, down: true, clickCount: 1, at: Point(x: 100, y: 100)))
    #expect(events(&state, .actionStarted(row(.middleClick))).first == .mouseButton(.middle, down: true, clickCount: 1, at: Point(x: 100, y: 100)))
}

@Test func pressesCloseTogetherOnTheSameSpotCountUp() {
    var state = ActionEventState()
    let click = row(.leftClick)
    func count(at time: Double, _ pointer: Pointer = Pointer()) -> Int {
        let started = events(&state, .actionStarted(click), env: environment(at: t0 + time, pointer: pointer))
        _ = events(&state, .actionEnded(click), env: environment(at: t0 + time + 0.05, pointer: pointer))
        guard case let .mouseButton(_, _, clickCount, _) = started[0] else { return -1 }
        return clickCount
    }
    #expect(count(at: 0) == 1)
    #expect(count(at: 0.2) == 2, "a double click")
    #expect(count(at: 0.4) == 3)
    #expect(count(at: 1.5) == 1, "too late")
    let elsewhere = Pointer()
    elsewhere.location = Point(x: 300, y: 100)
    #expect(count(at: 1.6, elsewhere) == 1, "another spot")
    let nearby = Pointer()
    nearby.location = Point(x: 302, y: 102)
    #expect(count(at: 1.7, nearby) == 2, "within 4 points")
}

@Test func aReleaseKeepsTheCountOfItsPress() {
    var state = ActionEventState()
    let click = row(.leftClick)
    _ = events(&state, .actionStarted(click))
    _ = events(&state, .actionEnded(click))
    _ = events(&state, .actionStarted(click), env: environment(at: t0 + 0.2))
    #expect(events(&state, .actionEnded(click), env: environment(at: t0 + 0.25)).first
            == .mouseButton(.left, down: false, clickCount: 2, at: Point(x: 100, y: 100)))
}

@Test func theDoubleClickDistanceIsLessThanFourPointsOnEachAxis() {
    func second(_ dx: Double, _ dy: Double) -> Int {
        var state = ActionEventState()
        let click = row(.leftClick)
        _ = events(&state, .actionStarted(click))
        _ = events(&state, .actionEnded(click))
        let pointer = Pointer()
        pointer.location = Point(x: 100 + dx, y: 100 + dy)
        guard case let .mouseButton(_, _, count, _) = events(&state, .actionStarted(click), env: environment(at: t0 + 0.2, pointer: pointer))[0]
        else { return -1 }
        return count
    }
    #expect(second(3, 0) == 2)
    #expect(second(4, 0) == 1)
    #expect(second(-3, 0) == 2)
    #expect(second(-4, 0) == 1)
    #expect(second(0, 3) == 2)
    #expect(second(0, 4) == 1)
    #expect(second(0, -3) == 2)
    #expect(second(0, -4) == 1)
}

@Test func theIntervalOfTheDoubleClickIsLessThanTheSystemValue() {
    func second(after seconds: Double) -> Int {
        var state = ActionEventState()
        let click = row(.leftClick)
        _ = events(&state, .actionStarted(click))
        guard case let .mouseButton(_, _, count, _) = events(&state, .actionStarted(click), env: environment(at: t0 + seconds))[0]
        else { return -1 }
        return count
    }
    #expect(second(after: 0.4) == 2)
    #expect(second(after: 0.5) == 1, "the interval is 0.5 s: not less than it")
}

@Test func theClickCountStartsAgainWhenTheButtonChanges() {
    var state = ActionEventState()
    func press(_ effect: Effect, at time: Double) -> Int {
        guard case let .mouseButton(_, _, count, _) = events(&state, .actionStarted(row(effect)), env: environment(at: t0 + time))[0]
        else { return -1 }
        return count
    }
    #expect(press(.leftClick, at: 0) == 1)
    #expect(press(.leftClick, at: 0.1) == 2)
    #expect(press(.rightClick, at: 0.2) == 1, "another button")
    #expect(press(.rightClick, at: 0.3) == 2)
    #expect(press(.leftClick, at: 0.4) == 1, "back to the first button: the last click was the right one")
}

// MARK: streams

private func stick(_ x: Double, _ y: Double) -> (UUID) -> StickVector { { _ in StickVector(x: x, y: y) } }

@Test func aStreamStartsAndEndsWithItsRow() {
    var state = ActionEventState()
    let move = row(.mouseMove)
    let started = state.perform(.actionStarted(move), env: environment())
    #expect(started.events == [] && started.startedStream)
    #expect(state.hasStreams)
    #expect(state.perform(.actionEnded(move), env: environment()).events == [])
    #expect(!state.hasStreams)
    let tapped = state.perform(.actionTapped(move), env: environment())
    #expect(tapped.startedStream && !state.hasStreams)
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [])
}

@Test func theMouseStreamMovesWithTheSquareOfTheDeflection() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    // Full right: 1600 points a second, 26.67 per tick: 26 now, the rest carried.
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 26, y: 0), mode: .moved)])
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 27, y: 0), mode: .moved)])
    // Up on the stick is up on the screen: the y of the screen runs down.
    var up = ActionEventState()
    _ = up.perform(.actionStarted(row(.mouseMove)), env: environment())
    #expect(up.tick(seconds: 1.0 / 60, stick: stick(0, 1)) == [.pointerMove(step: Point(x: 0, y: -26), mode: .moved)])
}

@Test func aSmallDeflectionIsMuchSlowerAndMovesOnlyOnceTheRemainderAddsUp() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    // 10 %: 1 % of the speed, 16 points a second, 0.27 per tick.
    var steps: [Double] = []
    for _ in 0..<8 {
        for case let .pointerMove(step, _) in state.tick(seconds: 1.0 / 60, stick: stick(0.1, 0)) { steps.append(step.x) }
    }
    #expect(steps == [1, 1])
}

@Test func resettingTheRemainderForgetsTheCarriedMovement() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    _ = state.tick(seconds: 1.0 / 60, stick: stick(1, 0))
    state.resetRemainder()
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 26, y: 0), mode: .moved)])
}

@Test func withAButtonHeldTheMovementIsADrag() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    let hold = row(.leftClick)
    _ = state.perform(.actionStarted(hold), env: environment())
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 26, y: 0), mode: .dragged(.left))])
    _ = state.perform(.actionEnded(hold), env: environment())
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)).first == .pointerMove(step: Point(x: 27, y: 0), mode: .moved))
    for (effect, mode) in [(Effect.rightClick, PointerMode.dragged(.right)), (.middleClick, .dragged(.middle))] {
        var other = ActionEventState()
        _ = other.perform(.actionStarted(row(.mouseMove)), env: environment())
        _ = other.perform(.actionStarted(row(effect)), env: environment())
        #expect(other.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 26, y: 0), mode: mode)])
    }
}

@Test func withTwoButtonsHeldTheLeftOneDecidesTheDrag() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    _ = state.perform(.actionStarted(row(.rightClick)), env: environment())
    _ = state.perform(.actionStarted(row(.middleClick)), env: environment())
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 26, y: 0), mode: .dragged(.right))],
            "right before middle")
    _ = state.perform(.actionStarted(row(.leftClick)), env: environment())
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.pointerMove(step: Point(x: 27, y: 0), mode: .dragged(.left))],
            "left before right")
}

@Test func theScrollStreamScrollsInPixelsAndTurnsTheHorizontalWheel() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.scroll)), env: environment())
    // 2400 pixels a second at full deflection: 40 per tick.
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(0, 1)) == [.scroll(vertical: 40, horizontal: 0)])
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(1, 0)) == [.scroll(vertical: 0, horizontal: -40)])
    #expect(state.tick(seconds: 1.0 / 60, stick: stick(0, 0)) == [])
}

@Test func twoStreamsAtOnceBothRun() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    _ = state.perform(.actionStarted(row(.scroll)), env: environment())
    // The streams are looked at in no fixed order.
    let result = state.tick(seconds: 1.0 / 60, stick: stick(0, 1))
    let expected: [SystemEvent] = [.pointerMove(step: Point(x: 0, y: -26), mode: .moved), .scroll(vertical: 40, horizontal: 0)]
    #expect(result.map { "\($0)" }.sorted() == expected.map { "\($0)" }.sorted())
}

// Exact in binary: a tick of 1/16 s with the stick at 0.25 moves 6.25 points (100 a second) and scrolls
// 9.375 pixels (150 a second), with the remainders .25 and .375 carried to the next tick.
@Test func theScrollRemainderIsCarriedAcrossTicks() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.scroll)), env: environment())
    var verticals: [Int] = []
    for _ in 0..<4 {
        guard case let .scroll(vertical, horizontal) = state.tick(seconds: 1.0 / 16, stick: stick(0, 0.25))[0], horizontal == 0
        else { Issue.record("no scroll event"); return }
        verticals.append(vertical)
    }
    // 9.375, 9.75, 10.125, 9.5 (the carried .125 is the fourth tick's)
    #expect(verticals == [9, 9, 10, 9])
}

@Test func theMouseRemainderIsCarriedAcrossTicksAndResetByTheTimerStart() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    func step() -> Double? {
        guard case let .pointerMove(step, _) = state.tick(seconds: 1.0 / 16, stick: stick(0.25, 0))[0] else { return nil }
        return step.x
    }
    #expect([step(), step(), step(), step()] == [6, 6, 6, 7], "6.25 four times: the fourth tick reaches 7")
    state.resetRemainder()
    #expect(step() == 6, "the carried .25 is gone")
}

@Test func resettingThePointerRemainderLeavesTheScrollRemainderAlone() {
    var state = ActionEventState()
    _ = state.perform(.actionStarted(row(.mouseMove)), env: environment())
    _ = state.perform(.actionStarted(row(.scroll)), env: environment())
    func tick() -> [String] {
        state.tick(seconds: 1.0 / 16, stick: stick(0.25, 0)).map { "\($0)" }.sorted()
    }
    func expected(_ mouse: Int, _ scroll: Int) -> [String] {
        [SystemEvent.pointerMove(step: Point(x: Double(mouse), y: 0), mode: .moved), .scroll(vertical: 0, horizontal: scroll)]
            .map { "\($0)" }.sorted()
    }
    // Horizontal wheel: stick right scrolls by -9.375 pixels: -9, -9, -10 as the remainder builds up.
    #expect(tick() == expected(6, -9))
    #expect(tick() == expected(6, -9))
    state.resetRemainder()
    #expect(tick() == expected(6, -10), "the scroll remainder .75 was kept: 9.375 + .75 = 10.125")
}


@Test func aReleaseCarriesTheClickCountOfItsOwnButton() {
    var state = ActionEventState()
    let left = row(.leftClick), right = row(.rightClick)
    _ = events(&state, .actionStarted(left), env: environment(at: t0))
    _ = events(&state, .actionEnded(left), env: environment(at: t0 + 0.05))
    _ = events(&state, .actionStarted(left), env: environment(at: t0 + 0.2))  // the second click of a double click
    _ = events(&state, .actionStarted(right), env: environment(at: t0 + 0.25))
    let released = events(&state, .actionEnded(left), env: environment(at: t0 + 0.3))
    #expect(released == [.mouseButton(.left, down: false, clickCount: 2, at: Point(x: 100, y: 100))])
}

@Test func ignoreSendsNothing() {
    var state = ActionEventState()
    let ignored = row(.ignore)
    #expect(events(&state, .actionStarted(ignored)).isEmpty)
    #expect(events(&state, .actionEnded(ignored)).isEmpty)
    #expect(events(&state, .actionTapped(ignored)).isEmpty)
}
