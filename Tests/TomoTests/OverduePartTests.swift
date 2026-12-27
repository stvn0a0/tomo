import TomoCore
import XCTest
@testable import Tomo

/// The timer ticks five times a second, so a click or a sleep can land just after a part has run out
/// and before a tick has ended it.
final class OverduePartTests: XCTestCase {
    private let suite = "dev.stvn0a0.tomo.tests.overdue"
    private var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var events: [FocusTimer.Event] = []

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// A new app with factory settings, on a clock that only moves when a test moves it.
    private func makeModel() throws -> AppModel {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        events = []
        let model = AppModel(defaults: defaults, clock: { [unowned self] in self.now })
        model.onEvent = { [unowned self] event in self.events.append(event) }
        return model
    }

    private func wait(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }

    func testPausingAsFocusRunsOutStillFinishesTheRound() throws {
        for late in [0, 0.05] {
            let model = try makeModel()
            model.toggle()
            wait(25 * 60 + late)
            model.toggle()

            XCTAssertEqual(events, [.focusFinished(next: .rest)])
            XCTAssertEqual(model.timer.phase, .rest)
            XCTAssertFalse(model.timer.isRunning, "the click asked for a pause")
            XCTAssertEqual(model.secondsLeft, 5 * 60)
            XCTAssertEqual(model.todayStats.rounds, 1)
            XCTAssertEqual(model.todayStats.focusSeconds, 25 * 60)

            // Carrying on does not count the round a second time.
            model.toggle()
            wait(60)
            model.toggle()
            XCTAssertEqual(model.timer.phase, .rest)
            XCTAssertEqual(model.secondsLeft, 4 * 60)
            XCTAssertEqual(events.count, 1)
            XCTAssertEqual(model.todayStats.rounds, 1)
        }
    }

    func testSkippingToRestAsFocusRunsOutDoesNotSkipTheRest() throws {
        let model = try makeModel()
        model.toggle()
        wait(25 * 60 + 0.05)
        model.skip()
        XCTAssertEqual(model.timer.phase, .rest)
        XCTAssertTrue(model.timer.isRunning)
        XCTAssertEqual(model.todayStats.rounds, 1)
    }

    func testPausingAsARestRunsOutDoesNotStartFocus() throws {
        let model = try makeModel()
        model.autoStartsFocus = false
        model.skip()
        XCTAssertEqual(model.timer.phase, .rest)
        wait(5 * 60 + 0.05)
        model.toggle()
        XCTAssertEqual(events, [.restFinished])
        XCTAssertEqual(model.timer.phase, .focus)
        XCTAssertEqual(model.timer.round, 2)
        XCTAssertFalse(model.timer.isRunning)
        XCTAssertTrue(model.timer.isFresh)
    }

    func testSleepAsFocusRunsOutCountsTheRoundAndRests() throws {
        let model = try makeModel()
        model.toggle()
        wait(25 * 60 + 0.05)
        model.systemWillSleep()
        XCTAssertEqual(events, [.focusFinished(next: .rest)])
        XCTAssertEqual(model.timer.phase, .rest)
        XCTAssertTrue(model.timer.isRunning, "a rest keeps counting through sleep")
        XCTAssertEqual(model.todayStats.rounds, 1)

        wait(2 * 60)
        model.systemDidWake()
        XCTAssertEqual(model.secondsLeft, 3 * 60)
        XCTAssertEqual(model.todayStats.rounds, 1)
    }

    func testChangingTheRhythmAsFocusRunsOutCountsTheOldRound() throws {
        let model = try makeModel()
        model.toggle()
        wait(25 * 60 + 0.05)
        model.select(.longFocus)
        XCTAssertEqual(model.todayStats.rounds, 1)
        XCTAssertEqual(model.todayStats.focusSeconds, 25 * 60)
        XCTAssertEqual(model.timer.rhythm, .longFocus)
        XCTAssertEqual(model.timer.phase, .focus)
        XCTAssertTrue(model.timer.isFresh)
    }
}
