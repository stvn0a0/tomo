import AppKit
import QuartzCore
import SwiftUI
import TomoCore

/// What a banner says. Banners are Tomo's own notices, so they show even in Do Not Disturb.
struct BannerContent: Equatable {
    var title: String
    var message: String
    var mood: Mood
    var palette: Palette
}

extension BannerContent {
    static let welcome = BannerContent(
        title: "Hi, I'm Tomo",
        message: "Click me to start focusing. Drag me anywhere. Right-click for more.",
        mood: .idle, palette: .focus)

    static let hereIAm = BannerContent(
        title: "I'm right here",
        message: "Tomo also lives in the menu bar, at the top right.",
        mood: .idle, palette: .focus)

    static let restOver = BannerContent(
        title: "Rest is over",
        message: "Click Tomo when you're ready for the next round.",
        mood: .idle, palette: .focus)

    /// Things worth doing with a rest: move, and give your eyes something far away.
    static let restIdeas = [
        "Stand up and walk around for a few minutes.",
        "Look at something far away to rest your eyes.",
        "Stretch your neck and shoulders.",
        "Go get some water.",
        "Step away from the screen for a bit.",
    ]

    static func rest(_ rhythm: Rhythm, idea: Int) -> BannerContent {
        BannerContent(
            title: "Rest time · \(rhythm.restMinutes) min",
            message: restIdeas[abs(idea) % restIdeas.count],
            mood: .resting, palette: .rest)
    }

    static func longRest(_ rhythm: Rhythm) -> BannerContent {
        BannerContent(
            title: "Long rest · \(rhythm.longRestMinutes) min",
            message: "That was round \(rhythm.roundsPerSet) of \(rhythm.roundsPerSet). Get up and switch off for a while.",
            mood: .resting, palette: .longRest)
    }

    static func backToFocus(_ rhythm: Rhythm, round: Int) -> BannerContent {
        BannerContent(
            title: "Back to focus · \(rhythm.focusMinutes) min",
            message: rhythm.hasLongRest
                ? "Round \(round) of \(rhythm.roundsPerSet). One thing at a time."
                : "Round \(round). One thing at a time.",
            mood: .focused, palette: .focus)
    }
}

struct BannerView: View {
    static let margin: CGFloat = 14

    let content: BannerContent
    var dismiss: () -> Void = {}

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(spacing: 12) {
            TomoFace(mood: content.mood, palette: content.palette)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(content.message)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(Color.white.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 236, alignment: .leading)
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .padding(.vertical, 12)
        .background {
            shape.fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
        }
        .overlay { shape.strokeBorder(content.palette.base.opacity(0.65), lineWidth: 1.5) }
        .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
        .contentShape(shape)
        .onTapGesture(perform: dismiss)
        .padding(Self.margin)
        .fixedSize()
    }
}

/// Slides a banner down from under the menu bar, then takes it away again.
final class BannerController {
    private(set) var isVisible = false
    private(set) var lastTitle = ""
    /// Called whenever a banner appears or goes away.
    var onChange: (() -> Void)?

    private var panel: FloatingPanel?
    private var hideTimer: Timer?

    func show(_ content: BannerContent, on preferredScreen: NSScreen?, for seconds: TimeInterval = 8) {
        guard let screen = preferredScreen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let panel = self.panel ?? FloatingPanel.make(level: .statusBar)
        self.panel = panel

        let view = BannerView(content: content, dismiss: { [weak self] in self?.hide() })
        let hosting = TomoHostingView(rootView: view)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting

        // Top middle of the screen, the pill 8 pt below the menu bar.
        let visible = screen.visibleFrame
        let shown = NSRect(
            x: visible.midX - size.width / 2,
            y: visible.maxY - size.height + BannerView.margin - 8,
            width: size.width, height: size.height)
        var tucked = shown
        tucked.origin.y += 22
        panel.setFrame(tucked, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(shown, display: true)
        }

        isVisible = true
        lastTitle = content.title
        onChange?()

        hideTimer?.invalidate()
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.hide() }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        guard isVisible, let panel = panel else { return }
        isVisible = false
        onChange?()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // A new banner may have arrived while this one was fading out.
            if self?.isVisible == false {
                panel.orderOut(nil)
            }
        })
    }
}
