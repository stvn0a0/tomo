import AppKit
import Combine
import TomoCore

enum StatusIcons {
    /// A small clock-style pie for the menu bar. The filled part is the time still to go.
    static func pie(remaining fraction: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let ringRect = rect.insetBy(dx: 1.25, dy: 1.25)
            let ring = NSBezierPath(ovalIn: ringRect)
            ring.lineWidth = 1.5
            NSColor.black.setStroke()
            ring.stroke()

            let left = min(max(fraction, 0), 1)
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = ringRect.width / 2 - 2
            NSColor.black.setFill()
            if left >= 0.999 {
                let disc = NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                NSBezierPath(ovalIn: disc).fill()
            } else if left > 0.001 {
                // Time used up is swept away clockwise from 12 o'clock. What is left ends back at 12.
                let wedge = NSBezierPath()
                wedge.move(to: center)
                wedge.appendArc(
                    withCenter: center, radius: radius,
                    startAngle: 90 - 360 * (1 - left), endAngle: -270, clockwise: true)
                wedge.close()
                wedge.fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Tomo's face, for when the timer is ready and has not started.
    static func tomato() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            let face = NSBezierPath(ovalIn: NSRect(x: 1.25, y: 0.75, width: 13.5, height: 11.5))
            // Two holes for eyes.
            face.appendOval(in: NSRect(x: 4.7, y: 5.0, width: 2.0, height: 2.8))
            face.appendOval(in: NSRect(x: 9.3, y: 5.0, width: 2.0, height: 2.8))
            face.windingRule = .evenOdd
            face.fill()

            // Leaves: a squashed five-point star whose top three points stick out above the face.
            let leaves = NSBezierPath()
            let center = NSPoint(x: 8, y: 12.2)
            for index in 0..<10 {
                let radius: CGFloat = index % 2 == 0 ? 4.4 : 1.7
                let angle = CGFloat(index) / 10 * 2 * CGFloat.pi + CGFloat.pi / 2
                let point = NSPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * 0.62)
                if index == 0 {
                    leaves.move(to: point)
                } else {
                    leaves.line(to: point)
                }
            }
            leaves.close()
            leaves.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func symbol(_ name: String, description: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }
}

/// Tomo in the menu bar: a small icon, the time left, and the menu.
final class StatusItemController: NSObject, NSMenuDelegate {
    let item: NSStatusItem

    private let model: AppModel
    private let menus: Menus
    private var subscriptions = Set<AnyCancellable>()
    private var iconKey = ""

    init(model: AppModel, menus: Menus) {
        self.model = model
        self.menus = menus
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        item.autosaveName = "dev.stvn0a0.tomo.status"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        if let button = item.button {
            // Digits of equal width, so the item does not wobble as the seconds change.
            let size = NSFont.menuBarFont(ofSize: 0).pointSize
            button.font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        }

        // The main queue (not the run loop) so updates keep arriving while the menu is open.
        model.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &subscriptions)
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menus.populate(menu)
    }

    private func refresh() {
        guard let button = item.button else { return }
        let timer = model.timer

        // Tomo's face when ready, a pause mark when stopped part way, a cup while resting, and a
        // pie that empties while focusing.
        let key: String
        if timer.isRunning {
            key = timer.phase.isRest ? "rest" : "focus-\(Int(((1 - model.elapsedFraction) * 48).rounded(.up)))"
        } else {
            key = timer.isFresh ? "ready" : "paused"
        }
        if key != iconKey {
            iconKey = key
            switch key {
            case "ready":
                button.image = StatusIcons.tomato()
            case "paused":
                button.image = StatusIcons.symbol("pause.circle", description: "Paused")
            case "rest":
                button.image = StatusIcons.symbol("cup.and.saucer.fill", description: "Resting")
            default:
                button.image = StatusIcons.pie(remaining: CGFloat(1 - model.elapsedFraction))
            }
        }

        let title = model.showsMenuBarTime ? " " + model.clockText : ""
        if button.title != title {
            button.title = title
        }
        let position: NSControl.ImagePosition = model.showsMenuBarTime ? .imageLeading : .imageOnly
        if button.imagePosition != position {
            button.imagePosition = position
        }
        button.toolTip = menus.headline

        if let menu = item.menu {
            menus.refreshLiveItems(in: menu)
        }
    }
}
