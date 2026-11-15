import Foundation

/// What the app shell has to send to the Joy-Con.
public enum ModeCommand: Equatable, Sendable { case requestFull, requestSimple }

/// Where the stick comes from while a report is handled.
public enum StickSource: Equatable, Sendable {
    /// The full report's analog stick.
    case analog
    /// The simple report's 8-way hat.
    case hat
    /// Not used yet: the full mode is not confirmed after a wake-up.
    case ignored
    /// Simple stick mode, held in the full mode while a game runs: the analog
    /// stick, reduced to the 8 directions of the hat.
    case analogAsHat
}

/// The report mode of one Joy-Con. In precise stick mode it holds the full
/// report mode while the Joy-Con is used and for `Config.fullModeLinger`
/// after the last input, then goes to simple mode so macOS can count it as
/// idle; the next report in simple mode wakes it (its buttons count at once, the
/// stick only once a full report confirms the mode). In simple stick mode it
/// never goes to full mode, except for the connect battery read.
/// While a game runs, both stick modes hold the full mode (a game reading the
/// Joy-Con itself re-adds it every few seconds in the simple mode); afterwards
/// the usual rules apply again from that moment.
public struct ModeMachine: Equatable, Sendable {
    public private(set) var stickMode: StickMode
    private var lastActivity: Date
    private var lastRequest = Date.distantPast
    /// Sent to simple mode because nobody used it.
    private var asleep = false
    /// Woken by a simple report, waiting for the first full one.
    private var awaitingFull = false
    /// Simple stick mode: full mode is held after connect until one battery read.
    private var batteryPending: Bool
    private var fullReports = 0
    private var gameRunning = false
    /// Simple stick mode during a game: a full report arrived since the last request.
    private var heldFull = false
    private let linger: TimeInterval
    private static let retry: TimeInterval = 1

    public init(stickMode: StickMode, now: Date, config: Config = .standard) {
        self.stickMode = stickMode
        lastActivity = now
        batteryPending = stickMode == .simple
        // The shell asks for full mode on connect in that case.
        if batteryPending { lastRequest = now }
        linger = config.fullModeLinger
    }

    /// A press, a release or the stick moving.
    public mutating func activity(now: Date) { lastActivity = now }

    public mutating func receivedFull(now: Date) -> (source: StickSource, commands: [ModeCommand]) {
        switch stickMode {
        case .precise:
            awaitingFull = false
            asleep = false
            return (.analog, [])
        case .simple:
            if gameRunning {
                heldFull = true
                return (.analogAsHat, [])
            }
            return (.ignored, batteryPending ? [] : request(.requestSimple, now: now))
        }
    }

    /// Whether the battery level of the full report just received counts: not the
    /// first one after a connect, which still carries the level from before.
    public mutating func readsBattery() -> Bool {
        fullReports += 1
        return fullReports > 1
    }

    /// A level was read. In simple stick mode the pending read is done: back to simple mode.
    public mutating func batteryRead(now: Date) -> [ModeCommand] {
        guard batteryPending else { return [] }
        batteryPending = false
        if gameRunning { return [] }
        // Counts as the request, so a full report in the same handler doesn't send a second one.
        lastRequest = now
        return [.requestSimple]
    }

    public mutating func receivedSimple(now: Date) -> (source: StickSource, commands: [ModeCommand]) {
        switch stickMode {
        case .simple:
            // The hold is lost: ask for the full mode again, the hat still works meanwhile.
            if gameRunning { heldFull = false }
            return (.hat, gameRunning ? request(.requestFull, now: now) : [])
        case .precise:
            let first = !awaitingFull
            awaitingFull = true
            asleep = false
            if first { lastActivity = now }
            return (.ignored, request(.requestFull, now: now, force: first))
        }
    }

    /// Called every few seconds.
    public mutating func tick(now: Date, holdingInput: Bool) -> [ModeCommand] {
        if batteryPending { return request(.requestFull, now: now) }
        // A request for the full mode can get lost, and a Joy-Con in simple mode
        // sends no report until something is pressed: repeat without waiting for one.
        if stickMode == .precise, awaitingFull { return request(.requestFull, now: now) }
        if stickMode == .simple, gameRunning, !heldFull { return request(.requestFull, now: now) }
        guard stickMode == .precise, !gameRunning, !asleep, !awaitingFull, !holdingInput,
              now.timeIntervalSince(lastActivity) >= linger else { return [] }
        asleep = true
        lastRequest = now
        return [.requestSimple]
    }

    /// A game started or the last one quit.
    public mutating func gameChanged(_ running: Bool, now: Date) -> [ModeCommand] {
        guard running != gameRunning else { return [] }
        gameRunning = running
        if running {
            // Held in the full mode from now on; the stick of a precise Joy-Con
            // that was asleep is ignored until a full report confirms it.
            awaitingFull = stickMode == .precise && (asleep || awaitingFull)
            asleep = false
            heldFull = false
            return request(.requestFull, now: now, force: true)
        }
        // The linger starts now, not at the last input.
        lastActivity = now
        switch stickMode {
        case .precise: return []
        case .simple:
            // A pending battery read still goes first; its read sends the way back.
            return batteryPending ? [] : request(.requestSimple, now: now, force: true)
        }
    }

    public mutating func stickModeChanged(to mode: StickMode, now: Date) -> [ModeCommand] {
        guard mode != stickMode else { return [] }
        stickMode = mode
        batteryPending = false
        asleep = false
        lastActivity = now
        lastRequest = now
        switch mode {
        case .simple:
            awaitingFull = false
            // A game holds the full mode in both stick modes.
            if gameRunning {
                heldFull = false
                return [.requestFull]
            }
            return [.requestSimple]
        case .precise:
            awaitingFull = true
            return [.requestFull]
        }
    }

    private mutating func request(_ command: ModeCommand, now: Date, force: Bool = false) -> [ModeCommand] {
        guard force || now.timeIntervalSince(lastRequest) > Self.retry else { return [] }
        lastRequest = now
        return [command]
    }
}
