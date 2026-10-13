import Foundation

/// A running input recording: fills one mapping's chain from the device.
public struct InputRecording: Equatable, Sendable {
    public var mappingID: UUID
    public var deviceType: DeviceType
    public var startedAt: Date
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
/// several the free stick.
struct ChainRecogniser: Equatable, Sendable {
    /// In order of first press; the stick appears once, as `.freeStick`.
    private var order: [Input] = []
    private var directions: Set<StickDirection> = []
    private var held: Set<Input> = []

    /// Feeds one press; nothing is decided yet.
    mutating func pressed(_ input: Input) {
        held.insert(input)
        if input.stick == .direction, let direction = StickDirection.allCases.first(where: { .stick($0) == input }) {
            directions.insert(direction)
        }
        let element = input.stick == .none ? input : .freeStick
        if !order.contains(element) { order.append(element) }
    }

    /// Feeds one release; returns the chain once everything is released.
    mutating func released(_ input: Input) -> (modifiers: Set<Input>, input: Input)? {
        guard held.remove(input) != nil, held.isEmpty, let last = order.last else { return nil }
        let stick: Input = directions.count == 1 ? .stick(directions.first!) : .freeStick
        let chain = order.map { $0 == .freeStick ? stick : $0 }
        // The free stick is never a modifier: left out when it isn't last.
        return (Set(chain.dropLast()).subtracting([.freeStick]), chain.last!)
    }

    /// What has been pressed so far, in order; the stick as its direction when
    /// it moved in one, otherwise as the free stick.
    var chainSoFar: [Input] {
        let stick: Input = directions.count == 1 ? .stick(directions.first!) : .freeStick
        return order.map { $0 == .freeStick ? stick : $0 }
    }

    /// The stick moved in several directions and something was pressed after
    /// it: it will be left out of the chain, and the overlay warns.
    var dropsFreeStick: Bool {
        directions.count > 1 && order.contains(.freeStick) && order.last != .freeStick
    }
}
