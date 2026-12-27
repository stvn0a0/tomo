import XCTest
@testable import TomoCore

final class FocusTimerTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func at(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    /// Runs the current part to its end and returns what the timer reported.
    @discardableResult
    private func finishPart(_ timer: inout FocusTimer, clock: inout Date) -> FocusTimer.Event? {
        if !timer.isRunning {
            timer.start(at: clock)
        }
        clock = clock.addingTimeInterval(timer.remaining(at: clock))
        return timer.tick(at: clock)
    }

    func testStartsStoppedWithAFullFocusRound() {
        let timer = FocusTimer()
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 1)
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(timer.isFresh)
        XCTAssertEqual(timer.remaining(at: start), 25 * 60, accuracy: 0.001)
        XCTAssertEqual(timer.finishedRoundsInSet, 0)
    }

    func testCountsDownWhileRunning() {
        var timer = FocusTimer()
        timer.start(at: start)
        XCTAssertTrue(timer.isRunning)
        XCTAssertFalse(timer.isFresh)
        XCTAssertEqual(timer.remaining(at: at(61)), 25 * 60 - 61, accuracy: 0.001)
        XCTAssertNil(timer.tick(at: at(61)))
    }

    func testPauseKeepsTheTimeLeftAndResumeCarriesOn() {
        var timer = FocusTimer()
        timer.start(at: start)
        timer.pause(at: at(600))
        XCTAssertFalse(timer.isRunning)
        XCTAssertFalse(timer.isFresh)
        XCTAssertEqual(timer.remaining(at: at(5000)), 15 * 60, accuracy: 0.001)
        XCTAssertNil(timer.tick(at: at(5000)))

        timer.toggle(at: at(5000))
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: at(5060)), 14 * 60, accuracy: 0.001)
    }

    func testFocusEndsIntoARestThatStartsByItself() {
        var timer = FocusTimer()
        timer.start(at: start)
        XCTAssertNil(timer.tick(at: at(25 * 60 - 1)))
        XCTAssertEqual(timer.tick(at: at(25 * 60)), FocusTimer.Event.focusFinished(next: .rest))
        XCTAssertEqual(timer.phase, .rest)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: at(25 * 60)), 5 * 60, accuracy: 0.001)
        XCTAssertEqual(timer.round, 1)
        XCTAssertEqual(timer.finishedRoundsInSet, 1)
    }

    func testRestEndsIntoTheNextRound() {
        var timer = FocusTimer()
        var clock = start
        finishPart(&timer, clock: &clock)
        XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.restFinished)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 2)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: clock), 25 * 60, accuracy: 0.001)
    }

    func testNextFocusWaitsWhenAutoStartIsOff() {
        var timer = FocusTimer()
        timer.autoStartsFocus = false
        var clock = start
        finishPart(&timer, clock: &clock)
        XCTAssertTrue(timer.isRunning, "the rest still starts by itself")
        XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.restFinished)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(timer.isFresh)
    }

    func testLongRestComesAfterTheLastRoundAndStartsANewSet() {
        var timer = FocusTimer()
        var clock = start
        for round in 1...3 {
            XCTAssertEqual(timer.round, round)
            XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.focusFinished(next: .rest))
            XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.restFinished)
        }
        XCTAssertEqual(timer.round, 4)
        XCTAssertEqual(timer.nextPhase, .longRest)
        XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.focusFinished(next: .longRest))
        XCTAssertEqual(timer.phase, .longRest)
        XCTAssertEqual(timer.remaining(at: clock), 20 * 60, accuracy: 0.001)
        XCTAssertEqual(timer.finishedRoundsInSet, 4)

        XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.restFinished)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 1)
        XCTAssertEqual(timer.finishedRoundsInSet, 0)
    }

    func testRhythmWithoutALongRestJustKeepsCountingRounds() {
        var timer = FocusTimer(rhythm: .longFocus)
        var clock = start
        for round in 1...6 {
            XCTAssertEqual(timer.round, round)
            XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.focusFinished(next: .rest))
            XCTAssertEqual(timer.remaining(at: clock), 17 * 60, accuracy: 0.001)
            XCTAssertEqual(finishPart(&timer, clock: &clock), FocusTimer.Event.restFinished)
        }
        XCTAssertEqual(timer.round, 7)
    }

    func testSkipMovesOnAndStartsRightAway() {
        var timer = FocusTimer()
        timer.skip(at: start)
        XCTAssertEqual(timer.phase, .rest)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: start), 5 * 60, accuracy: 0.001)

        timer.skip(at: at(10))
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 2)
        XCTAssertTrue(timer.isRunning)
    }

    func testRestartPutsTheFullTimeBackAndStops() {
        var timer = FocusTimer()
        var clock = start
        finishPart(&timer, clock: &clock)
        finishPart(&timer, clock: &clock)
        clock = clock.addingTimeInterval(300)
        timer.restartPhase()
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 2)
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(timer.isFresh)
        XCTAssertEqual(timer.remaining(at: clock), 25 * 60, accuracy: 0.001)
    }

    func testStartOverGoesBackToRoundOne() {
        var timer = FocusTimer()
        var clock = start
        finishPart(&timer, clock: &clock)
        finishPart(&timer, clock: &clock)
        finishPart(&timer, clock: &clock)
        XCTAssertEqual(timer.phase, .rest)
        timer.startOver()
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 1)
        XCTAssertTrue(timer.isFresh)
    }

    func testChangingTheRhythmStartsOverWithTheNewTimes() {
        var timer = FocusTimer()
        var clock = start
        finishPart(&timer, clock: &clock)
        timer.setRhythm(.deepWork)
        XCTAssertEqual(timer.rhythm, .deepWork)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 1)
        XCTAssertFalse(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: clock), 90 * 60, accuracy: 0.001)
    }

    func testFindingOutLateDoesNotStartTheNextPart() {
        var timer = FocusTimer()
        timer.start(at: start)
        // Nobody ticked for an hour: the Mac was asleep and the sleep notice never arrived.
        XCTAssertEqual(timer.tick(at: at(3600)), FocusTimer.Event.focusFinished(next: .rest))
        XCTAssertEqual(timer.phase, .rest)
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(timer.isFresh)
    }

    func testSleepPausesFocusAndAShortSleepCarriesOn() {
        var timer = FocusTimer()
        timer.start(at: start)
        timer.systemWillSleep(at: at(600))
        XCTAssertFalse(timer.isRunning)
        timer.systemDidWake(at: at(660))
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: at(660)), 15 * 60, accuracy: 0.001)
    }

    func testALongSleepLeavesFocusPaused() {
        var timer = FocusTimer()
        timer.start(at: start)
        timer.systemWillSleep(at: at(600))
        timer.systemDidWake(at: at(600 + 3600))
        XCTAssertFalse(timer.isRunning)
        XCTAssertNil(timer.tick(at: at(600 + 3600)))
        XCTAssertEqual(timer.remaining(at: at(600 + 3600)), 15 * 60, accuracy: 0.001)
    }

    func testAPauseYouMadeYourselfIsNotUndoneByWaking() {
        var timer = FocusTimer()
        timer.start(at: start)
        timer.pause(at: at(100))
        timer.systemWillSleep(at: at(110))
        timer.systemDidWake(at: at(130))
        XCTAssertFalse(timer.isRunning)
    }

    func testRestKeepsCountingThroughSleepThenWaitsForYou() {
        var timer = FocusTimer()
        var clock = start
        finishPart(&timer, clock: &clock)
        timer.systemWillSleep(at: clock.addingTimeInterval(60))
        XCTAssertTrue(timer.isRunning)

        let wake = clock.addingTimeInterval(40 * 60)
        timer.systemDidWake(at: wake)
        XCTAssertEqual(timer.tick(at: wake), FocusTimer.Event.restFinished)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 2)
        XCTAssertFalse(timer.isRunning)
        XCTAssertTrue(timer.isFresh)
    }

    func testAFasterClockScalesEveryPart() {
        var timer = FocusTimer(secondsPerMinute: 1)
        timer.start(at: start)
        XCTAssertEqual(timer.remaining(at: start), 25, accuracy: 0.001)
        XCTAssertEqual(timer.tick(at: at(25)), FocusTimer.Event.focusFinished(next: .rest))
        XCTAssertEqual(timer.remaining(at: at(25)), 5, accuracy: 0.001)
    }

    func testPreviewBuildsTheStateAskedFor() {
        let timer = FocusTimer.preview(phase: .rest, round: 3, secondsLeft: 200, isRunning: true, at: start)
        XCTAssertEqual(timer.phase, .rest)
        XCTAssertEqual(timer.round, 3)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: at(50)), 150, accuracy: 0.001)
    }
}

final class SavedRoundTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    /// What a newly opened app shows: a new timer, handed what the last one saved.
    private func reopened(
        _ saved: SavedRound, at now: Date, rhythm: Rhythm = .classic, secondsPerMinute: Double = 60
    ) -> FocusTimer {
        var timer = FocusTimer(rhythm: rhythm, secondsPerMinute: secondsPerMinute)
        timer.restore(saved, on: now, calendar: calendar)
        return timer
    }

    func testARunningRoundComesBackPausedWithTheSameTimeLeft() {
        let quit = date(23, 10, 0)
        let running = FocusTimer.preview(phase: .focus, round: 3, secondsLeft: 754.4, isRunning: true, at: quit)
        let saved = running.savedRound(at: quit.addingTimeInterval(10), on: quit, calendar: calendar)

        let later = date(23, 15, 30)
        var timer = reopened(saved, at: later)
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.round, 3)
        XCTAssertFalse(timer.isRunning)
        XCTAssertFalse(timer.isFresh)
        XCTAssertEqual(timer.remaining(at: later), 744.4, accuracy: 0.001)

        timer.start(at: later)
        XCTAssertEqual(timer.remaining(at: later.addingTimeInterval(60)), 684.4, accuracy: 0.001)
    }

    func testAPausedRoundComesBackAsItWas() {
        let quit = date(23, 10, 0)
        let paused = FocusTimer.preview(phase: .focus, round: 2, secondsLeft: 600, isRunning: false, at: quit)
        let timer = reopened(paused.savedRound(at: quit, on: quit, calendar: calendar), at: date(23, 11, 0))
        XCTAssertEqual(timer, paused)
    }

    func testARestComesBackAsARest() {
        let quit = date(23, 10, 0)
        for phase in [Phase.rest, .longRest] {
            let resting = FocusTimer.preview(phase: phase, round: 4, secondsLeft: 90, isRunning: true, at: quit)
            let timer = reopened(resting.savedRound(at: quit, on: quit, calendar: calendar), at: date(23, 10, 5))
            XCTAssertEqual(timer.phase, phase)
            XCTAssertEqual(timer.round, 4)
            XCTAssertFalse(timer.isRunning)
            XCTAssertEqual(timer.remaining(at: date(23, 10, 5)), 90, accuracy: 0.001)
        }
    }

    func testAnotherDayStartsFresh() {
        let quit = date(23, 23, 58)
        let running = FocusTimer.preview(phase: .focus, round: 3, secondsLeft: 754, isRunning: true, at: quit)
        let saved = running.savedRound(at: quit, on: quit, calendar: calendar)
        XCTAssertEqual(reopened(saved, at: date(23, 23, 59)).round, 3)
        XCTAssertEqual(reopened(saved, at: date(24, 0, 1)), FocusTimer())
    }

    func testARoundFromAnotherRhythmIsNotUsed() {
        let quit = date(23, 10, 0)
        let running = FocusTimer.preview(phase: .focus, round: 3, secondsLeft: 754, isRunning: true, at: quit)
        let saved = running.savedRound(at: quit, on: quit, calendar: calendar)
        XCTAssertEqual(reopened(saved, at: quit, rhythm: .deepWork), FocusTimer(rhythm: .deepWork))
    }

    func testASpedUpTimerSavesRealSeconds() {
        let quit = date(23, 10, 0)
        let fast = FocusTimer.preview(
            phase: .focus, round: 2, secondsLeft: 10, isRunning: true, at: quit, secondsPerMinute: 1)
        let saved = fast.savedRound(at: quit, on: quit, calendar: calendar)
        XCTAssertEqual(saved.secondsLeft, 600, accuracy: 0.001)
        XCTAssertEqual(reopened(saved, at: quit).remaining(at: quit), 600, accuracy: 0.001)
        XCTAssertEqual(reopened(saved, at: quit, secondsPerMinute: 1).remaining(at: quit), 10, accuracy: 0.001)
    }

    func testSurvivesSavingAndLoading() throws {
        let quit = date(23, 10, 0)
        let running = FocusTimer.preview(phase: .rest, round: 2, secondsLeft: 123.4, isRunning: true, at: quit)
        let saved = running.savedRound(at: quit, on: quit, calendar: calendar)
        XCTAssertEqual(saved.day, "2026-12-23")
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(SavedRound.self, from: data), saved)
    }
}

final class RhythmTests: XCTestCase {
    func testClassicIsTwentyFiveAndFive() {
        XCTAssertEqual(Rhythm.classic.focusMinutes, 25)
        XCTAssertEqual(Rhythm.classic.restMinutes, 5)
        XCTAssertEqual(Rhythm.classic.longRestMinutes, 20)
        XCTAssertEqual(Rhythm.classic.roundsPerSet, 4)
        XCTAssertTrue(Rhythm.classic.hasLongRest)
        XCTAssertFalse(Rhythm.longFocus.hasLongRest)
        XCTAssertEqual(Rhythm.presets.first, Rhythm.classic)
    }

    func testPresetIDsAreUnique() {
        let ids = Rhythm.presets.map(\.id) + [Rhythm.customID]
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testCustomNumbersArePulledIntoRange() {
        let wild = Rhythm.custom(focusMinutes: 0, restMinutes: 999, longRestMinutes: -5, roundsPerSet: 1)
        XCTAssertEqual(wild.focusMinutes, 1)
        XCTAssertEqual(wild.restMinutes, 60)
        XCTAssertEqual(wild.longRestMinutes, 0)
        XCTAssertEqual(wild.roundsPerSet, 2)
        XCTAssertFalse(wild.hasLongRest)

        let sane = Rhythm.custom(focusMinutes: 30, restMinutes: 5, longRestMinutes: 20, roundsPerSet: 4)
        XCTAssertEqual(sane.id, Rhythm.customID)
        XCTAssertEqual(sane.minutes(for: .focus), 30)
        XCTAssertEqual(sane.minutes(for: .rest), 5)
        XCTAssertEqual(sane.minutes(for: .longRest), 20)
        XCTAssertTrue(sane.hasLongRest)
    }
}

final class DayStatsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func testCountsRoundsAndStartsAgainAfterMidnight() {
        let evening = date(17, 23, 50)
        let afterMidnight = date(18, 0, 10)
        var stats = DayStats()
        stats.recordFocus(seconds: 1500, at: evening, calendar: calendar)
        stats.recordFocus(seconds: 1500, at: evening, calendar: calendar)
        XCTAssertEqual(stats.day, "2026-11-17")
        XCTAssertEqual(stats.today(at: evening, calendar: calendar).rounds, 2)
        XCTAssertEqual(stats.today(at: evening, calendar: calendar).focusSeconds, 3000)
        XCTAssertEqual(stats.today(at: afterMidnight, calendar: calendar).rounds, 0)

        stats.recordFocus(seconds: 1500, at: afterMidnight, calendar: calendar)
        XCTAssertEqual(stats.day, "2026-11-18")
        XCTAssertEqual(stats.rounds, 1)
        XCTAssertEqual(stats.focusSeconds, 1500)
    }

    func testSurvivesSavingAndLoading() throws {
        var stats = DayStats()
        stats.recordFocus(seconds: 1500, at: date(17, 9, 0), calendar: calendar)
        let data = try JSONEncoder().encode(stats)
        XCTAssertEqual(try JSONDecoder().decode(DayStats.self, from: data), stats)
    }
}

final class TimeTextTests: XCTestCase {
    func testClock() {
        XCTAssertEqual(TimeText.clock(1500), "25:00")
        XCTAssertEqual(TimeText.clock(1499), "24:59")
        XCTAssertEqual(TimeText.clock(61), "1:01")
        XCTAssertEqual(TimeText.clock(9), "0:09")
        XCTAssertEqual(TimeText.clock(0), "0:00")
        XCTAssertEqual(TimeText.clock(-4), "0:00")
        XCTAssertEqual(TimeText.clock(5400), "90:00")
    }

    func testDuration() {
        XCTAssertEqual(TimeText.duration(seconds: 0), "0 min")
        XCTAssertEqual(TimeText.duration(seconds: 1500), "25 min")
        XCTAssertEqual(TimeText.duration(seconds: 4500), "1 h 15 min")
        XCTAssertEqual(TimeText.duration(seconds: 7200), "2 h")
    }
}
