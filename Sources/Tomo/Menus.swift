import AppKit
import Combine
import TomoCore

/// Builds Tomo's menu and carries out what its items do. The same menu serves the menu bar item
/// and a right-click on the floating timer.
final class Menus: NSObject {
    private enum Tag {
        static let headline = 1
        static let round = 2
        static let primary = 3
        static let skip = 4
        static let today = 5
    }

    private let model: AppModel
    private var contextMenuUpdates: AnyCancellable?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    // MARK: Words

    /// One line that says where the timer is, like "Focus · 24:59 left".
    var headline: String {
        let timer = model.timer
        let name = Self.name(of: timer.phase)
        if timer.isRunning {
            return "\(name) · \(model.clockText) left"
        }
        if timer.isFresh {
            return "Ready · \(name.lowercased()) for \(timer.rhythm.minutes(for: timer.phase)) min"
        }
        return "\(name) paused · \(model.clockText) left"
    }

    private var roundLine: String {
        let timer = model.timer
        if timer.rhythm.hasLongRest {
            return "Round \(timer.round) of \(timer.rhythm.roundsPerSet)"
        }
        return "Round \(timer.round)"
    }

    private var primaryTitle: String {
        let timer = model.timer
        if timer.isRunning {
            return "Pause"
        }
        if timer.isFresh {
            return timer.phase == .focus ? "Start Focusing" : "Start Rest"
        }
        return "Resume"
    }

    private var skipTitle: String {
        model.timer.phase == .focus ? "Skip to Rest" : "Skip Rest"
    }

    private var todayLine: String {
        let today = model.todayStats
        if today.rounds == 0 {
            return "Today: no rounds finished yet"
        }
        let rounds = today.rounds == 1 ? "1 round" : "\(today.rounds) rounds"
        return "Today: \(rounds) · \(TimeText.duration(seconds: today.focusSeconds)) focused"
    }

    private static func name(of phase: Phase) -> String {
        switch phase {
        case .focus: return "Focus"
        case .rest: return "Rest"
        case .longRest: return "Long rest"
        }
    }

    private static func describe(_ rhythm: Rhythm) -> String {
        "\(rhythm.name) · \(rhythm.focusMinutes) min focus, \(rhythm.restMinutes) min rest"
    }

    // MARK: Building

    func contextMenu() -> NSMenu {
        let menu = NSMenu()
        populate(menu)
        // Keeps it right while it is open. The menu bar item does the same for its own menu.
        contextMenuUpdates = model.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak menu] _ in
                if let menu = menu {
                    self?.refreshLiveItems(in: menu)
                }
            }
        return menu
    }

    func populate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let timer = model.timer

        menu.addItem(info(headline, tag: Tag.headline))
        menu.addItem(info(roundLine, tag: Tag.round))
        menu.addItem(.separator())

        menu.addItem(action(primaryTitle, #selector(toggleTimer), tag: Tag.primary))
        menu.addItem(action(skipTitle, #selector(skip), tag: Tag.skip))
        menu.addItem(action("Restart This Timer", #selector(restartPhase)))
        if timer.rhythm.hasLongRest {
            menu.addItem(action("Start Over at Round 1", #selector(startOver)))
        }
        menu.addItem(.separator())

        let rhythmItem = NSMenuItem(title: "Rhythm: \(Self.describe(timer.rhythm))", action: nil, keyEquivalent: "")
        rhythmItem.submenu = rhythmMenu()
        menu.addItem(rhythmItem)
        menu.addItem(action("Floating Timer", #selector(toggleWidget), checked: model.showsWidget))
        let optionsItem = NSMenuItem(title: "Options", action: nil, keyEquivalent: "")
        optionsItem.submenu = optionsMenu()
        menu.addItem(optionsItem)
        menu.addItem(.separator())

        menu.addItem(info(todayLine, tag: Tag.today))
        menu.addItem(action("Why These Times?", #selector(showWhy)))
        menu.addItem(.separator())

        let quitItem = action("Quit Tomo", #selector(quit))
        quitItem.keyEquivalent = "q"
        menu.addItem(quitItem)
    }

    /// Keeps everything that depends on the running timer right while the menu is open.
    func refreshLiveItems(in menu: NSMenu) {
        menu.item(withTag: Tag.headline)?.title = headline
        menu.item(withTag: Tag.round)?.title = roundLine
        menu.item(withTag: Tag.primary)?.title = primaryTitle
        menu.item(withTag: Tag.skip)?.title = skipTitle
        menu.item(withTag: Tag.today)?.title = todayLine
    }

    private func rhythmMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let currentID = model.timer.rhythm.id
        for rhythm in Rhythm.presets {
            let recommended = rhythm.id == Rhythm.classic.id ? "  (recommended)" : ""
            let item = action(
                Self.describe(rhythm) + recommended, #selector(chooseRhythm(_:)), checked: rhythm.id == currentID)
            item.representedObject = rhythm.id
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let customItem = action(
            Self.describe(model.customRhythm), #selector(chooseRhythm(_:)), checked: currentID == Rhythm.customID)
        customItem.representedObject = Rhythm.customID
        menu.addItem(customItem)
        menu.addItem(action("Set Custom Times…", #selector(editCustom)))
        return menu
    }

    private func optionsMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(action("Show Time in Menu Bar", #selector(toggleMenuBarTime), checked: model.showsMenuBarTime))
        menu.addItem(action("Play Sounds", #selector(toggleSounds), checked: model.soundsOn))
        menu.addItem(action(
            "Start Next Focus Automatically", #selector(toggleAutoStart), checked: model.autoStartsFocus))
        menu.addItem(.separator())
        menu.addItem(action("Open Tomo at Login", #selector(toggleLoginItem), checked: LoginItem.isOn))
        return menu
    }

    private func info(_ title: String, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.tag = tag
        return item
    }

    private func action(_ title: String, _ selector: Selector, checked: Bool = false, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        item.tag = tag
        return item
    }

    // MARK: Doing

    @objc private func toggleTimer() {
        model.toggle()
    }

    @objc private func skip() {
        model.skip()
    }

    @objc private func restartPhase() {
        model.restartPhase()
    }

    @objc private func startOver() {
        model.startOver()
    }

    @objc private func chooseRhythm(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if id == Rhythm.customID {
            model.select(model.customRhythm)
        } else if let rhythm = Rhythm.presets.first(where: { $0.id == id }) {
            model.select(rhythm)
        }
    }

    @objc func editCustom() {
        if let rhythm = CustomTimesDialog.run(starting: model.customRhythm) {
            model.setCustom(rhythm)
        }
    }

    @objc private func toggleWidget() {
        model.showsWidget.toggle()
    }

    @objc private func toggleMenuBarTime() {
        model.showsMenuBarTime.toggle()
    }

    @objc private func toggleSounds() {
        model.soundsOn.toggle()
    }

    @objc private func toggleAutoStart() {
        model.autoStartsFocus.toggle()
    }

    @objc private func toggleLoginItem() {
        do {
            try LoginItem.set(!LoginItem.isOn)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Tomo could not change the login setting"
            alert.informativeText = error.localizedDescription
                + "\n\nYou can add Tomo yourself in System Settings, under General, Login Items."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc func showWhy() {
        WhyDialog.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
