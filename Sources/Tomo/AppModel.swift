import AppKit
import Combine
import TomoCore

/// Everything the windows and menus show, plus the saved settings. Used on the main thread only.
final class AppModel: ObservableObject {
    @Published private(set) var timer: FocusTimer
    /// Whole seconds left in the current part, as shown on screen.
    @Published private(set) var secondsLeft: Int
    @Published private(set) var stats: DayStats
    @Published private(set) var customRhythm: Rhythm
    /// Goes up by one whenever Tomo should do a little bounce.
    @Published private(set) var bounces = 0

    @Published var showsWidget: Bool {
        didSet { defaults.set(showsWidget, forKey: Keys.showsWidget) }
    }
    @Published var showsMenuBarTime: Bool {
        didSet { defaults.set(showsMenuBarTime, forKey: Keys.showsMenuBarTime) }
    }
    @Published var soundsOn: Bool {
        didSet { defaults.set(soundsOn, forKey: Keys.soundsOn) }
    }
    @Published var autoStartsFocus: Bool {
        didSet {
            defaults.set(autoStartsFocus, forKey: Keys.autoStartsFocus)
            timer.autoStartsFocus = autoStartsFocus
        }
    }

    /// Called when a part runs out by itself (not when it is skipped).
    var onEvent: ((FocusTimer.Event) -> Void)?

    private let defaults: UserDefaults
    /// What the countdown runs on.
    private let clock: () -> Date
    /// The Mac's own date and time, for everything that belongs to a day.
    private let calendarClock: () -> Date
    private var ticker: Timer?
    private var activity: NSObjectProtocol?

    init(
        defaults: UserDefaults = .standard,
        secondsPerMinute: Double = 60,
        clock: @escaping () -> Date = AppModel.steadyClock(),
        calendarClock: @escaping () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.clock = clock
        self.calendarClock = calendarClock
        defaults.register(defaults: [
            Keys.showsWidget: true,
            Keys.showsMenuBarTime: true,
            Keys.soundsOn: true,
            Keys.autoStartsFocus: true,
            Keys.customFocus: 30,
            Keys.customRest: 5,
            Keys.customLongRest: 20,
            Keys.customRounds: 4,
        ])

        let custom = Rhythm.custom(
            focusMinutes: defaults.integer(forKey: Keys.customFocus),
            restMinutes: defaults.integer(forKey: Keys.customRest),
            longRestMinutes: defaults.integer(forKey: Keys.customLongRest),
            roundsPerSet: defaults.integer(forKey: Keys.customRounds))
        let savedID = defaults.string(forKey: Keys.rhythmID) ?? Rhythm.classic.id
        var rhythm = Rhythm.classic
        if savedID == Rhythm.customID {
            rhythm = custom
        } else if let preset = Rhythm.presets.first(where: { $0.id == savedID }) {
            rhythm = preset
        }
        var timer = FocusTimer(rhythm: rhythm, secondsPerMinute: secondsPerMinute)
        timer.autoStartsFocus = defaults.bool(forKey: Keys.autoStartsFocus)
        let now = clock()
        if let saved = Self.loadRound(from: defaults) {
            timer.restore(saved, on: calendarClock())
        }

        self.timer = timer
        self.secondsLeft = Self.shownSeconds(of: timer, at: now)
        self.stats = Self.loadStats(from: defaults)
        self.customRhythm = custom
        self.showsWidget = defaults.bool(forKey: Keys.showsWidget)
        self.showsMenuBarTime = defaults.bool(forKey: Keys.showsMenuBarTime)
        self.soundsOn = defaults.bool(forKey: Keys.soundsOn)
        self.autoStartsFocus = timer.autoStartsFocus
    }

    deinit {
        ticker?.invalidate()
    }

    /// A clock that starts at the current time and then only counts real time passing, sleep included.
    /// Setting the Mac's clock, or macOS correcting it, does not move this one.
    static func steadyClock() -> () -> Date {
        let startDate = Date()
        let start = ContinuousClock.now
        return { startDate.addingTimeInterval((ContinuousClock.now - start) / .seconds(1)) }
    }

    // MARK: What the views read

    var clockText: String {
        TimeText.clock(secondsLeft)
    }

    /// How much of the current part is used up, from 0 to 1.
    var elapsedFraction: Double {
        let total = Double(timer.rhythm.minutes(for: timer.phase) * 60)
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - Double(secondsLeft) / total))
    }

    var todayStats: DayStats {
        stats.today(at: calendarClock())
    }

    // MARK: Controls

    func toggle() {
        let wasRunning = timer.isRunning
        change { timer, now in
            // If a part just ran out and left the next one stopped, a click on Pause must not start it.
            if timer.isRunning == wasRunning {
                timer.toggle(at: now)
            }
        }
    }

    func skip() {
        let phase = timer.phase
        change { timer, now in
            // If the part just ran out, the timer has already moved on by itself.
            if timer.phase == phase {
                timer.skip(at: now)
            }
        }
        bounces += 1
    }

    func restartPhase() {
        change { timer, _ in timer.restartPhase() }
    }

    func startOver() {
        change { timer, _ in timer.startOver() }
    }

    func select(_ rhythm: Rhythm) {
        defaults.set(rhythm.id, forKey: Keys.rhythmID)
        guard rhythm != timer.rhythm else { return }
        change { timer, _ in timer.setRhythm(rhythm) }
    }

    func setCustom(_ rhythm: Rhythm) {
        customRhythm = rhythm
        defaults.set(rhythm.focusMinutes, forKey: Keys.customFocus)
        defaults.set(rhythm.restMinutes, forKey: Keys.customRest)
        defaults.set(rhythm.longRestMinutes, forKey: Keys.customLongRest)
        defaults.set(rhythm.roundsPerSet, forKey: Keys.customRounds)
        select(rhythm)
    }

    /// Makes Tomo bounce once, to show where it is.
    func nudge() {
        bounces += 1
    }

    func systemWillSleep() {
        change { timer, now in timer.systemWillSleep(at: now) }
    }

    func systemDidWake() {
        change { timer, now in timer.systemDidWake(at: now) }
        tick()
    }

    /// Writes down where the timer is, so opening Tomo again today carries on from here.
    func saveRound() {
        if let data = try? JSONEncoder().encode(timer.savedRound(at: clock(), on: calendarClock())) {
            defaults.set(data, forKey: Keys.savedRound)
        }
    }

    /// Replaces the timer outright. Only the snapshot pictures use this.
    func load(_ newTimer: FocusTimer) {
        change { timer, _ in timer = newTimer }
    }

    // MARK: Inside

    private func change(_ body: (inout FocusTimer, Date) -> Void) {
        let now = clock()
        // A part that ran out since the last tick ends first. Otherwise a pause or a sleep would
        // stop it at 0:00, and a finished focus round would not be counted.
        tick(at: now)
        var copy = timer
        body(&copy, now)
        if copy != timer {
            timer = copy
        }
        syncTicker()
        refreshClock(at: now)
        saveRound()
    }

    private func tick() {
        tick(at: clock())
    }

    private func tick(at now: Date) {
        var copy = timer
        if let event = copy.tick(at: now) {
            timer = copy
            if case .focusFinished = event {
                stats.recordFocus(seconds: copy.rhythm.focusMinutes * 60, at: calendarClock())
                saveStats()
            }
            bounces += 1
            syncTicker()
            refreshClock(at: now)
            saveRound()
            onEvent?(event)
        } else if refreshClock(at: now) {
            // Once a second, because a force quit or a crash gives no warning.
            saveRound()
        }
    }

    /// Returns whether the time on screen changed.
    @discardableResult
    private func refreshClock(at now: Date) -> Bool {
        let seconds = Self.shownSeconds(of: timer, at: now)
        guard seconds != secondsLeft else { return false }
        secondsLeft = seconds
        return true
    }

    private static func shownSeconds(of timer: FocusTimer, at now: Date) -> Int {
        // The screen always shows real minutes and seconds, even when a debug run speeds time up.
        let shown = timer.remaining(at: now) * 60 / timer.secondsPerMinute
        return max(0, Int(shown.rounded(.up)))
    }

    private func syncTicker() {
        if timer.isRunning {
            if ticker == nil {
                let newTicker = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
                newTicker.tolerance = 0.05
                // Common modes, so the countdown keeps moving while a menu is open.
                RunLoop.main.add(newTicker, forMode: .common)
                ticker = newTicker
            }
            if activity == nil {
                // Without this, macOS may slow the timer down while Tomo has no window on screen.
                activity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep, reason: "Counting down a focus timer")
            }
        } else {
            ticker?.invalidate()
            ticker = nil
            if let current = activity {
                ProcessInfo.processInfo.endActivity(current)
                activity = nil
            }
        }
    }

    private func saveStats() {
        if let data = try? JSONEncoder().encode(stats) {
            defaults.set(data, forKey: Keys.stats)
        }
    }

    private static func loadStats(from defaults: UserDefaults) -> DayStats {
        guard let data = defaults.data(forKey: Keys.stats),
              let saved = try? JSONDecoder().decode(DayStats.self, from: data)
        else { return DayStats() }
        return saved
    }

    private static func loadRound(from defaults: UserDefaults) -> SavedRound? {
        guard let data = defaults.data(forKey: Keys.savedRound) else { return nil }
        return try? JSONDecoder().decode(SavedRound.self, from: data)
    }
}

extension AppModel {
    /// A model frozen at one moment, for drawing pictures of each state.
    static func preview(_ timer: FocusTimer, at date: Date) -> AppModel {
        let suite = "dev.stvn0a0.tomo.preview"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let model = AppModel(defaults: defaults, secondsPerMinute: timer.secondsPerMinute, clock: { date })
        model.load(timer)
        // Loading a timer also saves it. Pictures should leave nothing behind.
        defaults.removePersistentDomain(forName: suite)
        return model
    }
}
