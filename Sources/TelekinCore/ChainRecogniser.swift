import Foundation

/// Names one input recording: the n-th since the app started. What a recording's timeout reports back, so a
/// report for an earlier recording of the same row changes nothing.
public struct RecordingID: Equatable, Sendable {
    public let number: Int
}

/// A running input recording: fills one mapping's chain from the device.
public struct InputRecording: Equatable, Sendable {
    public var id: RecordingID
    public var mappingID: UUID
    public var deviceType: DeviceType
    public var startedAt: Date
    /// "+" started it: cancelling it takes the new, empty row with it, and "Set Manually" is offered.
    public var startedFromAdd: Bool
}

public enum CancelReason: Equatable, Sendable { case escape, button, timeout, deviceDisconnected }

/// How the last input recording ended, for the UI (e.g. to follow a new row
/// only after a completed one).
public struct RecordingEnd: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable { case completed, cancelled(CancelReason) }
    public var mappingID: UUID
    public var outcome: Outcome
}

/// Turns the inputs pressed during input recording into a chain: inputs pressed in
/// order until all are released; earlier ones become modifiers, the last one
/// the input. A stick moved in one direction gives that direction, moved in
/// several the free stick; a stick input before the last one is left out.
struct ChainRecogniser: Equatable, Sendable {
    /// A button, or a stick (by its id: nil on a Joy-Con) that appears once however it moved.
    private enum Slot: Equatable, Sendable {
        case button(Input)
        case stick(Stick)
    }

    /// In order of first press.
    private var order: [Slot] = []
    private var directions: [Stick: Set<StickDirection>] = [:]
    private var held: Set<Input> = []

    /// Feeds one press; nothing is decided yet.
    mutating func pressed(_ input: Input) {
        held.insert(input)
        let slot: Slot
        if let stick = input.movedStick {
            slot = .stick(stick)
            if case let .direction(direction, _) = input { directions[stick, default: []].insert(direction) }
        } else {
            slot = .button(input)
        }
        if !order.contains(slot) { order.append(slot) }
    }

    /// The stick as its direction when it moved in one, otherwise as the free stick.
    private func input(of slot: Slot) -> Input {
        switch slot {
        case let .button(input): return input
        case let .stick(stick):
            let moved = directions[stick] ?? []
            if moved.count == 1, let direction = moved.first { return .direction(direction, stick) }
            return .free(stick)
        }
    }

    /// Feeds one release; returns the chain once everything is released.
    mutating func released(_ input: Input) -> (modifiers: Set<Modifier>, input: Input)? {
        guard held.remove(input) != nil, held.isEmpty, !order.isEmpty else { return nil }
        let chain = chainSoFar
        // A stick input is never a modifier: left out when it isn't last.
        return (Set(chain.dropLast().filter { !$0.isStickInput }.compactMap(\.asModifier)), chain.last!)
    }

    /// What has been pressed so far, in order.
    var chainSoFar: [Input] { order.map(input(of:)) }

    /// A stick input was pressed and something after it: it will be left out of the chain, and the overlay warns.
    var dropsStick: Bool {
        chainSoFar.dropLast().contains(where: \.isStickInput)
    }
}
