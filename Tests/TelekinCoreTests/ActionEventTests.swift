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

@Test func aTapIsDownThenUpAtOnce() {
    var state = ActionEventState()
    let tapped = events(&state, .actionTapped(row(.keyCombo, keys: KeyCombo(modifiers: [], key: "Esc"))))
    #expect(tapped.count == 2)
    guard case let .key(down) = tapped[0], case let .key(up) = tapped[1] else {
        Issue.record("no key events")
        return
    }
    #expect(down.down && !up.down && down.keyCode == up.keyCode)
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
    let result = state.tick(seconds: 1.0 / 60, stick: stick(0, 1))
    #expect(result.count == 2)
    #expect(result.contains(.pointerMove(step: Point(x: 0, y: -26), mode: .moved)))
    #expect(result.contains(.scroll(vertical: 40, horizontal: 0)))
}
