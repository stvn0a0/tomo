import AppKit
import XCTest
@testable import Tomo

/// A menu can stay open while one part ends and the next begins. What it says has to follow.
final class OpenMenuTests: XCTestCase {
    private let suite = "dev.stvn0a0.tomo.tests.menu"
    private var now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func makeModel() throws -> AppModel {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return AppModel(defaults: defaults, clock: { [unowned self] in self.now })
    }

    /// Moves the clock and gives the model's ticker and the main queue a moment to notice.
    private func wait(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
    }

    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map(\.title)
    }

    private func check(_ menu: NSMenu, says expected: [String], line: UInt = #line) {
        for title in expected {
            XCTAssertTrue(titles(menu).contains(title), "no \"\(title)\" in \(titles(menu))", line: line)
        }
    }

    /// Opens a menu a minute before focus ends and keeps it through the rest and into the next round.
    private func followPhases(
        autoStartsFocus: Bool, open: (Menus) -> NSMenu, refresh: (Menus, NSMenu) -> Void
    ) throws {
        let model = try makeModel()
        model.autoStartsFocus = autoStartsFocus
        let menus = Menus(model: model)
        model.toggle()
        wait(24 * 60)

        let menu = open(menus)
        check(menu, says: ["Focus · 1:00 left", "Pause", "Skip to Rest", "Today: no rounds finished yet"])

        wait(60)
        refresh(menus, menu)
        check(menu, says: ["Rest · 5:00 left", "Pause", "Skip Rest", "Today: 1 round · 25 min focused"])

        wait(5 * 60)
        refresh(menus, menu)
        check(menu, says: autoStartsFocus
            ? ["Focus · 25:00 left", "Round 2 of 4", "Pause", "Skip to Rest"]
            : ["Ready · focus for 25 min", "Round 2 of 4", "Start Focusing", "Skip to Rest"])
    }

    func testTheMenuBarMenuFollowsThePhases() throws {
        for autoStartsFocus in [true, false] {
            // The menu bar item fills its menu when it opens and refreshes it on every change.
            try followPhases(
                autoStartsFocus: autoStartsFocus,
                open: { menus in
                    let menu = NSMenu()
                    menus.populate(menu)
                    return menu
                },
                refresh: { menus, menu in menus.refreshLiveItems(in: menu) })
        }
    }

    func testTheFloatingTimersMenuFollowsThePhasesByItself() throws {
        for autoStartsFocus in [true, false] {
            try followPhases(
                autoStartsFocus: autoStartsFocus, open: { $0.contextMenu() }, refresh: { _, _ in })
        }
    }
}
