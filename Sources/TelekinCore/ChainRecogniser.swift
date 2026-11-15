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
    /// A button, or a stick (by its id: nil on a Joy-Con) that appears once however it moved.
    private enum Slot: Equatable, Sendable {
        case button(Input)
        case stick(String?)
    }

    /// In order of first press.
    private var order: [Slot] = []
    private var directions: [String?: Set<StickDirection>] = [:]
    private var held: Set<Input> = []

    /// Feeds one press; nothing is decided yet.
    mutating func pressed(_ input: Input) {
        held.insert(input)
        let slot: Slot
        if input.stick == .none {
            slot = .button(input)
        } else {
            slot = .stick(input.stickID)
            if input.stick == .direction, let direction = Self.direction(of: input) {
                directions[input.stickID, default: []].insert(direction)
            }
        }
        if !order.contains(slot) { order.append(slot) }
    }

    private static func direction(of input: Input) -> StickDirection? {
        StickDirection.allCases.first { direction in
            input.stickID.map { GamepadLayout.stickInput($0, direction) == input } ?? (.stick(direction) == input)
        }
    }

    /// The stick as its direction when it moved in one, otherwise as the free stick.
    private func input(of slot: Slot) -> Input {
        switch slot {
        case let .button(input): return input
        case let .stick(id):
            let moved = directions[id] ?? []
            if moved.count == 1, let direction = moved.first {
                return id.map { GamepadLayout.stickInput($0, direction) } ?? .stick(direction)
            }
            return id.map(GamepadLayout.freeStick) ?? .freeStick
        }
    }

    /// Feeds one release; returns the chain once everything is released.
    mutating func released(_ input: Input) -> (modifiers: Set<Input>, input: Input)? {
        guard held.remove(input) != nil, held.isEmpty, !order.isEmpty else { return nil }
        let chain = chainSoFar
        // The free stick is never a modifier: left out when it isn't last.
        return (Set(chain.dropLast().filter { $0.stick != .free }), chain.last!)
    }

    /// What has been pressed so far, in order.
    var chainSoFar: [Input] { order.map(input(of:)) }

    /// A stick moved in several directions and something was pressed after
    /// it: it will be left out of the chain, and the overlay warns.
    var dropsFreeStick: Bool {
        chainSoFar.dropLast().contains { $0.stick == .free }
    }
}
