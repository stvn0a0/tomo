import AppKit
import SwiftUI

/// A borderless window that floats above other apps and never takes the keyboard away from them.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    static func make(level: NSWindow.Level) -> FloatingPanel {
        let panel = FloatingPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = level
        // Every desktop, and on top of full-screen apps too.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // Panels hide themselves when their app is not in front. Tomo is never in front.
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        return panel
    }
}

/// A hosting view for Tomo's floating windows. They are never the active window, so this makes the
/// first click count, tracks the mouse while another app is in front, and offers a right-click menu.
final class TomoHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?
    var menuProvider: (() -> NSMenu?)?
    private var hoverArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = hoverArea {
            removeTrackingArea(area)
        }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea {
            onHover?(true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea {
            onHover?(false)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = menuProvider?() {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        } else {
            super.rightMouseDown(with: event)
        }
    }
}

/// Owns the floating timer window: where it sits, dragging it, showing and hiding it.
final class WidgetController: NSObject {
    let panel: FloatingPanel
    let hover = HoverState()
    /// Builds the menu for a right-click on the timer.
    var menuProvider: (() -> NSMenu?)?

    private let model: AppModel
    private let defaults: UserDefaults
    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var isDragging = false

    init(model: AppModel, defaults: UserDefaults) {
        self.model = model
        self.defaults = defaults
        panel = FloatingPanel.make(level: .floating)
        super.init()

        let size = NSSize(
            width: WidgetView.pillSize.width + WidgetView.margin * 2,
            height: WidgetView.pillSize.height + WidgetView.margin * 2)
        let view = WidgetView(
            model: model,
            hover: hover,
            dragChanged: { [weak self] in self?.dragChanged() },
            dragEnded: { [weak self] in self?.dragEnded() })
        let hosting = TomoHostingView(rootView: view)
        hosting.onHover = { [weak self] inside in self?.hover.isHovering = inside }
        hosting.menuProvider = { [weak self] in self?.menuProvider?() }
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.setContentSize(size)
        panel.setFrameOrigin(savedOrigin() ?? defaultOrigin())
        keepOnScreen()

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func setVisible(_ visible: Bool) {
        if visible {
            keepOnScreen()
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
            hover.isHovering = false
        }
    }

    // MARK: Dragging

    // The view reports a press as a drag of zero length. A press that never moves more than a few
    // points is a click, and a click starts or pauses the timer.

    private func dragChanged() {
        let mouse = NSEvent.mouseLocation
        guard let startMouse = dragStartMouse, let startOrigin = dragStartOrigin else {
            dragStartMouse = mouse
            dragStartOrigin = panel.frame.origin
            isDragging = false
            return
        }
        let dx = mouse.x - startMouse.x
        let dy = mouse.y - startMouse.y
        if !isDragging && (dx * dx + dy * dy) > 9 {
            isDragging = true
        }
        if isDragging {
            panel.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
        }
    }

    private func dragEnded() {
        let wasDragging = isDragging
        dragStartMouse = nil
        dragStartOrigin = nil
        isDragging = false
        if wasDragging {
            keepOnScreen()
            defaults.set(Double(panel.frame.origin.x), forKey: Keys.widgetX)
            defaults.set(Double(panel.frame.origin.y), forKey: Keys.widgetY)
        } else {
            model.toggle()
        }
    }

    // MARK: Position

    private func savedOrigin() -> NSPoint? {
        guard defaults.object(forKey: Keys.widgetX) != nil, defaults.object(forKey: Keys.widgetY) != nil else {
            return nil
        }
        return NSPoint(x: defaults.double(forKey: Keys.widgetX), y: defaults.double(forKey: Keys.widgetY))
    }

    /// The right edge of the screen, a little above the middle.
    private func defaultOrigin() -> NSPoint {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return .zero }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        return NSPoint(
            x: visible.maxX - size.width + WidgetView.margin - 10,
            y: visible.minY + visible.height * 0.58 - size.height / 2)
    }

    /// Pulls the timer back if it is off the edge of the screen, for example after a monitor is unplugged.
    private func keepOnScreen() {
        let frame = panel.frame
        let center = NSPoint(x: frame.midX, y: frame.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) })
            ?? panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        // The clear margin may hang off the edge. The pill itself stays 4 pt inside.
        let slack = WidgetView.margin - 4
        var origin = frame.origin
        origin.x = min(max(origin.x, visible.minX - slack), visible.maxX - frame.width + slack)
        origin.y = min(max(origin.y, visible.minY - slack), visible.maxY - frame.height + slack)
        if origin != frame.origin {
            panel.setFrameOrigin(origin)
        }
    }

    @objc private func screensChanged() {
        keepOnScreen()
    }
}
