import AppKit
import Combine
import TomoCore

@main
enum TomoApp {
    @MainActor
    static func main() {
        let options = LaunchOptions(arguments: CommandLine.arguments)
        if let directory = options.iconDirectory {
            exit(Snapshots.renderIcon(into: directory) ? 0 : 1)
        }
        if let directory = options.snapshotDirectory {
            exit(Snapshots.renderAll(into: directory) ? 0 : 1)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate(options: options)
        app.delegate = delegate
        // No Dock icon and no app menu: Tomo is the floating timer and the menu bar item.
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let options: LaunchOptions
    private let banner = BannerController()
    private var model: AppModel?
    private var menus: Menus?
    private var widget: WidgetController?
    private var statusItem: StatusItemController?
    private var debugState: DebugStateWriter?
    private var subscriptions = Set<AnyCancellable>()

    init(options: LaunchOptions) {
        self.options = options
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = options.fresh ? Self.scratchDefaults() : UserDefaults.standard
        let model = AppModel(defaults: defaults, secondsPerMinute: options.fast ? 1 : 60)
        let menus = Menus(model: model)
        let widget = WidgetController(model: model, defaults: defaults)
        let statusItem = StatusItemController(model: model, menus: menus)
        widget.menuProvider = { [weak menus] in menus?.contextMenu() }
        self.model = model
        self.menus = menus
        self.widget = widget
        self.statusItem = statusItem

        model.onEvent = { [weak self] event in self?.announce(event) }
        // Fires once right away, which is what puts the floating timer on screen at launch.
        model.$showsWidget
            .removeDuplicates()
            .sink { [weak widget] visible in widget?.setVisible(visible) }
            .store(in: &subscriptions)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(systemWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)

        if let path = options.debugStatePath {
            debugState = DebugStateWriter(
                path: path, model: model, widget: widget, statusItem: statusItem, banner: banner)
        }

        if !defaults.bool(forKey: Keys.didWelcome) {
            defaults.set(true, forKey: Keys.didWelcome)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.show(.welcome)
            }
        }

        runDebugRequests()
    }

    /// The two checks a build machine can ask for. Opening the app normally asks for neither.
    private func runDebugRequests() {
        if options.checksLoginItem {
            var lines = ["login item at start: \(LoginItem.isOn)"]
            do {
                try LoginItem.set(true)
                lines.append("turned on: \(LoginItem.isOn)")
                try LoginItem.set(false)
                lines.append("turned off again: \(!LoginItem.isOn)")
            } catch {
                lines.append("failed: \(error.localizedDescription)")
            }
            for name in ["Glass", "Hero"] {
                lines.append("sound \(name) found: \(NSSound(named: name) != nil)")
            }
            FileHandle.standardError.write(Data((lines.joined(separator: "\n") + "\n").utf8))
        }
        if let dialog = options.dialogToShow {
            // The dialog blocks until it is answered, so note its window for the test first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                self?.debugState?.write()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                if dialog == "why" {
                    self?.menus?.showWhy()
                } else if dialog == "custom" {
                    self?.menus?.editCustom()
                }
            }
        }
    }

    /// A normal quit. A force quit skips this and falls back on the last once-a-second save.
    func applicationWillTerminate(_ notification: Notification) {
        model?.saveRound()
    }

    /// Opening Tomo again while it is running: bring the floating timer back and point at it.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model?.showsWidget = true
        model?.nudge()
        show(.hereIAm)
        return false
    }

    private func announce(_ event: FocusTimer.Event) {
        guard let model = model else { return }
        let timer = model.timer
        let content: BannerContent
        switch event {
        case .focusFinished(let next):
            if model.soundsOn {
                Chime.play("Glass")
            }
            if next == .longRest {
                content = BannerContent.longRest(timer.rhythm)
            } else {
                content = BannerContent.rest(timer.rhythm, idea: model.todayStats.rounds)
            }
        case .restFinished:
            if model.soundsOn {
                Chime.play("Hero")
            }
            if timer.isRunning {
                content = BannerContent.backToFocus(timer.rhythm, round: timer.round)
            } else {
                content = BannerContent.restOver
            }
        }
        show(content)
    }

    private func show(_ content: BannerContent) {
        // On the screen the floating timer is on, if it is showing.
        let screen = widget?.panel.isVisible == true ? widget?.panel.screen : nil
        banner.show(content, on: screen)
    }

    @objc private func systemWillSleep() {
        model?.systemWillSleep()
    }

    @objc private func systemDidWake() {
        model?.systemDidWake()
    }

    /// Factory settings in a throwaway place, so a test run never touches the real saved settings.
    private static func scratchDefaults() -> UserDefaults {
        let suite = "dev.stvn0a0.tomo.debug"
        guard let defaults = UserDefaults(suiteName: suite) else { return .standard }
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
