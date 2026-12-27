import TomoCore
import XCTest
@testable import Tomo

/// The Mac's clock can be set by hand or corrected by macOS while a timer runs. That moves the
/// calendar, never the countdown.
final class ClockChangeTests: XCTestCase {
    private let suite = "dev.stvn0a0.tomo.tests.clock"
    /// Real time passing, which nobody can set.
    private var elapsed = Date(timeIntervalSinceReferenceDate: 800_000_000)
    /// What the Mac's clock says.
    private var calendarTime = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var events: [FocusTimer.Event] = []

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func makeModel() throws -> AppModel {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        events = []
        let model = AppModel(
            defaults: defaults, clock: { [unowned self] in self.elapsed },
            calendarClock: { [unowned self] in self.calendarTime })
        model.onEvent = { [unowned self] event in self.events.append(event) }
        return model
    }

    private func wait(_ seconds: TimeInterval) {
        elapsed = elapsed.addingTimeInterval(seconds)
        calendarTime = calendarTime.addingTimeInterval(seconds)
    }

    /// Lets the model's own ticker run for a moment.
    private func letItTick() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    }

    func testSettingTheClockLeavesTheCountdownAlone() throws {
        for change in [3600.0, -3600.0] {
            let model = try makeModel()
            model.toggle()
            wait(10)
            calendarTime = calendarTime.addingTimeInterval(change)
            wait(1)
            letItTick()
            XCTAssertEqual(model.secondsLeft, 25 * 60 - 11, "clock moved by \(change) seconds")
            XCTAssertEqual(model.timer.phase, .focus)
            XCTAssertTrue(model.timer.isRunning)
            XCTAssertEqual(events, [])
            XCTAssertEqual(model.todayStats.rounds, 0)
        }
    }

    func testAFinishedRoundCountsForTheDayTheCalendarSays() throws {
        let model = try makeModel()
        model.toggle()
        calendarTime = calendarTime.addingTimeInterval(3 * 24 * 3600)
        wait(25 * 60)
        letItTick()
        XCTAssertEqual(events, [.focusFinished(next: .rest)])
        XCTAssertEqual(model.stats.day, DayStats.dayKey(for: calendarTime))
        XCTAssertEqual(model.todayStats.rounds, 1)
    }

    func testReopeningAfterAClockChangeUsesTheCalendarsDay() throws {
        let model = try makeModel()
        model.toggle()
        calendarTime = calendarTime.addingTimeInterval(3 * 24 * 3600)
        wait(60)
        model.toggle()

        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let reopened = AppModel(
            defaults: defaults, clock: { [unowned self] in self.elapsed },
            calendarClock: { [unowned self] in self.calendarTime })
        XCTAssertEqual(reopened.secondsLeft, 24 * 60)
    }

    func testAShortSleepCarriesOnEvenIfTheClockIsCorrectedOnWaking() throws {
        let model = try makeModel()
        model.toggle()
        wait(600)
        model.systemWillSleep()
        XCTAssertFalse(model.timer.isRunning)
        wait(60)
        calendarTime = calendarTime.addingTimeInterval(3600)
        model.systemDidWake()
        XCTAssertTrue(model.timer.isRunning)
        XCTAssertEqual(model.secondsLeft, 15 * 60)
    }

    func testALongSleepLeavesFocusPausedEvenIfTheClockIsSetBack() throws {
        let model = try makeModel()
        model.toggle()
        wait(600)
        model.systemWillSleep()
        wait(3600)
        calendarTime = calendarTime.addingTimeInterval(-3600)
        model.systemDidWake()
        XCTAssertFalse(model.timer.isRunning)
        XCTAssertEqual(model.secondsLeft, 15 * 60)
    }

    func testARestCountsTheRealTimeAsleep() throws {
        let model = try makeModel()
        model.skip()
        XCTAssertEqual(model.timer.phase, .rest)
        model.systemWillSleep()
        wait(120)
        calendarTime = calendarTime.addingTimeInterval(3600)
        model.systemDidWake()
        XCTAssertEqual(model.timer.phase, .rest)
        XCTAssertEqual(model.secondsLeft, 3 * 60)
    }

    func testTheSteadyClockCountsRealSeconds() {
        let clock = AppModel.steadyClock()
        let first = clock()
        XCTAssertEqual(first.timeIntervalSinceNow, 0, accuracy: 5)
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertEqual(clock().timeIntervalSince(first), 0.2, accuracy: 0.19)
    }
}
