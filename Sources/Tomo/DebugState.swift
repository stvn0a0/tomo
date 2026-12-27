import AppKit
import Combine
import TomoCore

/// Keeps a small JSON file up to date with what the app is doing and where its windows are, so a
/// build machine can drive the real app and check the result. Only on with `--debug-state`.
final class DebugStateWriter {
    private let path: String
    private let model: AppModel
    private weak var widget: WidgetController?
    private weak var statusItem: StatusItemController?
    private weak var banner: BannerController?
    private var subscriptions = Set<AnyCancellable>()

    init(path: String, model: AppModel, widget: WidgetController, statusItem: StatusItemController, banner: BannerController) {
        self.path = path
        self.model = model
        self.widget = widget
        self.statusItem = statusItem
        self.banner = banner

        model.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.write() }
            .store(in: &subscriptions)
        widget.hover.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.write() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.didMoveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.write() }
            .store(in: &subscriptions)
        banner.onChange = { [weak self] in self?.write() }

        // Once more after launch has settled, when the menu bar item has its place.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.write() }
        write()
    }

    func write() {
        // Screen positions with the origin at the top left, the way screenshots and mouse events count.
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        func box(_ rect: NSRect) -> [String: Double] {
            [
                "x": Double(rect.minX),
                "y": Double(top - rect.maxY),
                "width": Double(rect.width),
                "height": Double(rect.height),
            ]
        }

        let timer = model.timer
        var state: [String: Any] = [
            "phase": timer.phase.rawValue,
            "running": timer.isRunning,
            "round": timer.round,
            "secondsLeft": model.secondsLeft,
            "rhythm": timer.rhythm.id,
            "roundsToday": model.todayStats.rounds,
            "hovering": widget?.hover.isHovering ?? false,
            "widgetVisible": widget?.panel.isVisible ?? false,
            "bannerVisible": banner?.isVisible ?? false,
            "bannerTitle": banner?.lastTitle ?? "",
        ]
        if let frame = widget?.panel.frame {
            state["widget"] = box(frame)
        }
        if let frame = statusItem?.item.button?.window?.frame {
            state["statusItem"] = box(frame)
        }
        if let screen = NSScreen.screens.first {
            state["screen"] = ["width": Double(screen.frame.width), "height": Double(screen.frame.height)]
        }
        if let dialog = NSApp.modalWindow {
            state["dialog"] = box(dialog.frame)
        }

        guard let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys]) else {
            return
        }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
