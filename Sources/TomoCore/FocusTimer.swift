import Foundation

/// The whole timer as plain data. Every method is handed the current time, so nothing in here reads
/// a clock and all of it can be tested. `now` must come from a clock that nobody can set (see
/// `AppModel.steadyClock`), or the countdown would jump with it. `today` is what the calendar says.
public struct FocusTimer: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// A focus round ran to its end. `next` is the rest that follows it.
        case focusFinished(next: Phase)
        /// A rest ran to its end. Focus is next.
        case restFinished
    }

    /// Finding out this late that a part ended means the Mac was asleep or the app was stuck.
    public static let lateGrace: TimeInterval = 30
    /// A sleep shorter than this picks the focus round back up by itself on wake.
    public static let shortSleep: TimeInterval = 120

    public private(set) var rhythm: Rhythm
    public private(set) var phase: Phase = .focus
    /// Which focus round of the set this is. During a rest, it is the round that just ended.
    public private(set) var round = 1
    public private(set) var isRunning = false
    /// When false, the timer waits for a click after each rest instead of starting the next round.
    public var autoStartsFocus = true
    /// Seconds in one "minute". 60 in real life; smaller only to speed things up in demos and tests.
    public let secondsPerMinute: Double

    private var endDate: Date?
    private var pausedRemaining: TimeInterval
    private var sleptAt: Date?

    public init(rhythm: Rhythm = .classic, secondsPerMinute: Double = 60) {
        self.rhythm = rhythm
        self.secondsPerMinute = secondsPerMinute
        self.pausedRemaining = Double(rhythm.focusMinutes) * secondsPerMinute
    }

    // MARK: Reading

    public func duration(of phase: Phase) -> TimeInterval {
        Double(rhythm.minutes(for: phase)) * secondsPerMinute
    }

    public func remaining(at now: Date) -> TimeInterval {
        if isRunning, let end = endDate {
            return max(0, end.timeIntervalSince(now))
        }
        return pausedRemaining
    }

    /// True while the current part is stopped at its full length: nothing has been counted yet.
    public var isFresh: Bool {
        !isRunning && pausedRemaining >= duration(of: phase)
    }

    /// Focus rounds already finished in this set.
    public var finishedRoundsInSet: Int {
        phase == .focus ? round - 1 : round
    }

    /// What comes after the current part.
    public var nextPhase: Phase {
        guard phase == .focus else { return .focus }
        return rhythm.hasLongRest && round >= rhythm.roundsPerSet ? .longRest : .rest
    }

    // MARK: Controls

    public mutating func start(at now: Date) {
        guard !isRunning else { return }
        endDate = now.addingTimeInterval(pausedRemaining)
        isRunning = true
        sleptAt = nil
    }

    public mutating func pause(at now: Date) {
        guard isRunning else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
        isRunning = false
    }

    public mutating func toggle(at now: Date) {
        if isRunning {
            pause(at: now)
        } else {
            start(at: now)
        }
    }

    /// Puts the current part back to its full length, stopped.
    public mutating func restartPhase() {
        stop(at: phase)
    }

    /// Back to the first focus round, stopped.
    public mutating func startOver() {
        round = 1
        stop(at: .focus)
    }

    public mutating func setRhythm(_ newRhythm: Rhythm) {
        rhythm = newRhythm
        startOver()
    }

    /// Moves on to the next part right away and starts it.
    public mutating func skip(at now: Date) {
        advance(running: true, at: now)
    }

    // MARK: Time passing

    /// Call this often while running. Returns what just ended, if anything did.
    public mutating func tick(at now: Date) -> Event? {
        guard isRunning, let end = endDate, now >= end else { return nil }
        let finished = phase
        let next = nextPhase
        // Found out late: do not start the next part on time nobody was here for.
        let late = now.timeIntervalSince(end) > Self.lateGrace
        advance(running: !late && (finished == .focus || autoStartsFocus), at: now)
        return finished == .focus ? .focusFinished(next: next) : .restFinished
    }

    /// The Mac is going to sleep. Focus time stops counting. A rest keeps counting, because resting
    /// away from the Mac is still resting.
    public mutating func systemWillSleep(at now: Date) {
        guard isRunning, phase == .focus else { return }
        pause(at: now)
        sleptAt = now
    }

    /// The Mac woke up. A focus round that sleep interrupted only for a moment carries on.
    public mutating func systemDidWake(at now: Date) {
        guard let slept = sleptAt else { return }
        sleptAt = nil
        if !isRunning, now.timeIntervalSince(slept) < Self.shortSleep {
            start(at: now)
        }
    }

    // MARK: Quitting and coming back

    /// Where the timer is now, ready to be written down.
    public func savedRound(at now: Date, on today: Date, calendar: Calendar = .current) -> SavedRound {
        SavedRound(
            day: DayStats.dayKey(for: today, calendar: calendar),
            rhythm: rhythm,
            phase: phase,
            round: round,
            secondsLeft: remaining(at: now) * 60 / secondsPerMinute)
    }

    /// Goes back to a saved round, stopped, so it only counts again when you start it. A round from
    /// another day or another rhythm is left alone.
    public mutating func restore(_ saved: SavedRound, on today: Date, calendar: Calendar = .current) {
        guard saved.day == DayStats.dayKey(for: today, calendar: calendar), saved.rhythm == rhythm else { return }
        stop(at: saved.phase)
        round = saved.round
        pausedRemaining = saved.secondsLeft * secondsPerMinute / 60
    }

    // MARK: Inside

    private mutating func stop(at newPhase: Phase) {
        phase = newPhase
        pausedRemaining = duration(of: newPhase)
        endDate = nil
        isRunning = false
        sleptAt = nil
    }

    private mutating func advance(running: Bool, at now: Date) {
        let next = nextPhase
        switch phase {
        case .focus: break
        case .rest: round += 1
        case .longRest: round = 1
        }
        stop(at: next)
        if running {
            start(at: now)
        }
    }
}

public extension FocusTimer {
    /// A timer in any state you like, for drawing previews and for tests.
    static func preview(
        rhythm: Rhythm = .classic,
        phase: Phase,
        round: Int = 1,
        secondsLeft: TimeInterval,
        isRunning: Bool,
        at now: Date,
        secondsPerMinute: Double = 60
    ) -> FocusTimer {
        var timer = FocusTimer(rhythm: rhythm, secondsPerMinute: secondsPerMinute)
        timer.phase = phase
        timer.round = round
        timer.pausedRemaining = secondsLeft
        if isRunning {
            timer.start(at: now)
        }
        return timer
    }
}
