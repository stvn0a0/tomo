import SwiftUI
import TomoCore

/// Whether the mouse is over the floating timer. Set by the window; see `TomoHostingView`.
final class HoverState: ObservableObject {
    @Published var isHovering: Bool

    init(isHovering: Bool = false) {
        self.isHovering = isHovering
    }
}

/// The little thing on the side of the screen: Tomo in a timer ring, the time left, and what the
/// time is for. Click it to start or pause, drag it anywhere, hover for restart and skip.
struct WidgetView: View {
    static let pillSize = CGSize(width: 80, height: 116)
    /// Clear space around the pill, inside the window, so the shadow has somewhere to go.
    static let margin: CGFloat = 14

    @ObservedObject var model: AppModel
    @ObservedObject var hover: HoverState
    var dragChanged: () -> Void
    var dragEnded: () -> Void

    @State private var bouncing = false

    init(
        model: AppModel,
        hover: HoverState,
        dragChanged: @escaping () -> Void = {},
        dragEnded: @escaping () -> Void = {}
    ) {
        self.model = model
        self.hover = hover
        self.dragChanged = dragChanged
        self.dragEnded = dragEnded
    }

    private var palette: Palette {
        Palette.of(model.timer.phase)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
    }

    private var mood: Mood {
        if model.timer.phase.isRest {
            return .resting
        }
        return model.timer.isRunning ? .focused : .idle
    }

    private var phaseLabel: String {
        switch model.timer.phase {
        case .focus: return "FOCUS"
        case .rest: return "REST"
        case .longRest: return "LONG REST"
        }
    }

    var body: some View {
        ZStack {
            pill
            contents
        }
        .frame(width: Self.pillSize.width, height: Self.pillSize.height)
        .scaleEffect(bouncing ? 1.07 : 1)
        .padding(Self.margin)
        .animation(.easeOut(duration: 0.15), value: hover.isHovering)
        .onChange(of: model.bounces) { _ in bounce() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tomo focus timer, \(phaseLabel.lowercased()), \(model.clockText) left")
    }

    /// The dark pill behind everything. It is also the handle: a click toggles the timer and a drag
    /// moves the window. The controls sit in front of it, so they get their own clicks.
    private var pill: some View {
        shape
            .fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
            .overlay { shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1) }
            .shadow(color: Color.black.opacity(0.4), radius: 7, x: 0, y: 3)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { _ in dragChanged() }
                    .onEnded { _ in dragEnded() }
            )
    }

    private var contents: some View {
        VStack(spacing: 0) {
            ring
                .frame(width: 52, height: 52)
                .allowsHitTesting(false)
            Text(model.clockText)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Color.white.opacity(model.timer.isRunning ? 1 : 0.72))
                .frame(height: 20)
                .padding(.top, 3)
                .allowsHitTesting(false)
            ZStack {
                status
                    .opacity(hover.isHovering ? 0 : 1)
                    .allowsHitTesting(false)
                controls
                    .opacity(hover.isHovering ? 1 : 0)
                    .allowsHitTesting(hover.isHovering)
            }
            .frame(height: 22)
            .padding(.top, 1)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 4)
            Circle()
                .trim(from: CGFloat(model.elapsedFraction), to: 1)
                .stroke(palette.base, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(model.timer.isRunning ? 1 : 0.5)
            BlinkingTomo(mood: mood, palette: palette)
                .frame(width: 34, height: 34)
            if !model.timer.isRunning || hover.isHovering {
                badge
                    .offset(x: 17, y: 17)
            }
        }
        .padding(2)
    }

    /// Says what a click will do: play while stopped, pause while running.
    private var badge: some View {
        Image(systemName: model.timer.isRunning ? "pause.fill" : "play.fill")
            .font(.system(size: 8, weight: .black))
            .foregroundColor(Color(white: 0.1))
            .frame(width: 18, height: 18)
            .background(Color.white, in: Circle())
            .overlay { Circle().strokeBorder(Color(white: 0.09), lineWidth: 1.5) }
    }

    private var status: some View {
        VStack(spacing: 3) {
            Text(phaseLabel)
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .tracking(0.9)
                .foregroundColor(palette.light)
            if model.timer.rhythm.hasLongRest {
                HStack(spacing: 3.5) {
                    ForEach(0..<model.timer.rhythm.roundsPerSet, id: \.self) { index in
                        Circle()
                            .fill(dotColor(index))
                            .frame(width: 4.5, height: 4.5)
                    }
                }
            } else {
                Text("round \(model.timer.round)")
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundColor(Color.white.opacity(0.45))
            }
        }
    }

    /// One dot per focus round in the set: bright when finished, dim for the one in progress.
    private func dotColor(_ index: Int) -> Color {
        let finished = model.timer.finishedRoundsInSet
        if index < finished {
            return palette.base
        }
        if index == finished && model.timer.phase == .focus {
            return palette.base.opacity(0.42)
        }
        return Color.white.opacity(0.18)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            controlButton("arrow.counterclockwise", help: "Restart this timer") {
                model.restartPhase()
            }
            controlButton("forward.end.fill", help: model.timer.phase == .focus ? "Skip to rest" : "Skip rest") {
                model.skip()
            }
        }
    }

    private func controlButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Color.white.opacity(0.92))
                .frame(width: 24, height: 22)
                .background(Color.white.opacity(0.16), in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func bounce() {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) {
            bouncing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
                bouncing = false
            }
        }
    }
}
