import Foundation
import SwiftUI

enum Mood: Equatable {
    /// Waiting for you: eyes open, small smile.
    case idle
    /// Concentrating: brows drawn in, mouth set.
    case focused
    /// Resting: happy closed eyes, open smile.
    case resting
}

/// Tomo, a small tomato. Drawn in a 100 x 100 space and scaled to whatever frame it is given.
struct TomoFace: View {
    var mood: Mood
    var palette: Palette
    var eyesShut = false

    var body: some View {
        Canvas { context, size in
            var canvas = context
            canvas.scaleBy(x: size.width / 100, y: size.height / 100)
            Self.drawBody(&canvas, palette)
            Self.drawLeaves(&canvas, palette)
            Self.drawFace(&canvas, mood, eyesShut)
        }
        .accessibilityHidden(true)
    }

    private static let ink = Color(hex: 0x2B1712)

    private static func drawBody(_ canvas: inout GraphicsContext, _ palette: Palette) {
        let body = Path(ellipseIn: CGRect(x: 6, y: 18, width: 88, height: 78))
        canvas.fill(
            body,
            with: .linearGradient(
                Gradient(colors: [palette.light, palette.base, palette.dark]),
                startPoint: CGPoint(x: 50, y: 18),
                endPoint: CGPoint(x: 50, y: 96)))

        // A soft shine, top left.
        let tilt = CGAffineTransform(rotationAngle: -0.5).concatenating(CGAffineTransform(translationX: 29, y: 38))
        let shine = Path(ellipseIn: CGRect(x: -11, y: -5, width: 22, height: 10)).applying(tilt)
        canvas.fill(shine, with: .color(Color.white.opacity(0.28)))
    }

    private static func drawLeaves(_ canvas: inout GraphicsContext, _ palette: Palette) {
        // Five leaves around the stem, squashed so they lie on top of the body.
        var leaves = Path()
        let center = CGPoint(x: 50, y: 21)
        let tips = 5
        for index in 0..<(tips * 2) {
            let radius: CGFloat = index.isMultiple(of: 2) ? 22 : 8
            let angle = CGFloat(index) / CGFloat(tips * 2) * 2 * CGFloat.pi + CGFloat.pi / 2
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * 0.5)
            if index == 0 {
                leaves.move(to: point)
            } else {
                leaves.addLine(to: point)
            }
        }
        leaves.closeSubpath()
        canvas.fill(leaves, with: .color(palette.leaf))
        canvas.stroke(leaves, with: .color(palette.leaf), style: StrokeStyle(lineWidth: 3, lineJoin: .round))

        let stem = Path(roundedRect: CGRect(x: 46.5, y: 5, width: 7, height: 15), cornerRadius: 3.5)
        canvas.fill(stem, with: .color(palette.stem))
    }

    private static func drawFace(_ canvas: inout GraphicsContext, _ mood: Mood, _ eyesShut: Bool) {
        let eyeY: CGFloat = 58
        let eyeXs: [CGFloat] = [35, 65]
        let line = StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)

        if mood == .resting {
            for x in eyeXs {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 6, y: eyeY + 2))
                lid.addQuadCurve(to: CGPoint(x: x + 6, y: eyeY + 2), control: CGPoint(x: x, y: eyeY - 7))
                canvas.stroke(lid, with: .color(ink), style: line)
            }
            let cheekXs: [CGFloat] = [21, 79]
            for x in cheekXs {
                let cheek = Path(ellipseIn: CGRect(x: x - 6, y: 65, width: 12, height: 8))
                canvas.fill(cheek, with: .color(Color(hex: 0xFF5C8A, opacity: 0.45)))
            }
            var mouth = Path()
            mouth.move(to: CGPoint(x: 41, y: 70))
            mouth.addLine(to: CGPoint(x: 59, y: 70))
            mouth.addQuadCurve(to: CGPoint(x: 41, y: 70), control: CGPoint(x: 50, y: 88))
            mouth.closeSubpath()
            canvas.fill(mouth, with: .color(ink))
            canvas.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            return
        }

        for x in eyeXs {
            if eyesShut {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 5, y: eyeY))
                lid.addLine(to: CGPoint(x: x + 5, y: eyeY))
                canvas.stroke(lid, with: .color(ink), style: line)
            } else {
                let eye = Path(ellipseIn: CGRect(x: x - 5, y: eyeY - 6.5, width: 10, height: 13))
                canvas.fill(eye, with: .color(ink))
                let glint = Path(ellipseIn: CGRect(x: x + 0.2, y: eyeY - 4.6, width: 3.6, height: 3.6))
                canvas.fill(glint, with: .color(Color.white.opacity(0.95)))
            }
        }

        var mouth = Path()
        if mood == .focused {
            let slants: [(x: CGFloat, direction: CGFloat)] = [(eyeXs[0], 1), (eyeXs[1], -1)]
            for slant in slants {
                var brow = Path()
                brow.move(to: CGPoint(x: slant.x - 7 * slant.direction, y: eyeY - 14))
                brow.addLine(to: CGPoint(x: slant.x + 6 * slant.direction, y: eyeY - 10.5))
                canvas.stroke(brow, with: .color(ink.opacity(0.9)), style: line)
            }
            mouth.move(to: CGPoint(x: 44, y: 76))
            mouth.addQuadCurve(to: CGPoint(x: 56, y: 76), control: CGPoint(x: 50, y: 78.5))
        } else {
            mouth.move(to: CGPoint(x: 41, y: 73))
            mouth.addQuadCurve(to: CGPoint(x: 59, y: 73), control: CGPoint(x: 50, y: 83))
        }
        canvas.stroke(mouth, with: .color(ink), style: line)
    }
}

/// Tomo with eyes that blink now and then.
struct BlinkingTomo: View {
    var mood: Mood
    var palette: Palette
    @StateObject private var blinker = Blinker()

    init(mood: Mood, palette: Palette) {
        self.mood = mood
        self.palette = palette
    }

    var body: some View {
        TomoFace(mood: mood, palette: palette, eyesShut: blinker.eyesShut)
    }
}

final class Blinker: ObservableObject {
    @Published private(set) var eyesShut = false
    private var timer: Timer?

    init() {
        let timer = Timer(timeInterval: 3.8, repeats: true) { [weak self] _ in self?.blink() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
    }

    private func blink() {
        eyesShut = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.eyesShut = false
        }
    }
}

/// The app icon: Tomo inside a timer ring on a dark tile, in the shape macOS icons use.
struct AppIconView: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            // Apple's icon grid: an 824 pt tile inside a 1024 pt canvas.
            let tile = side * 824 / 1024
            let ring = tile * 0.70
            let stroke = tile * 0.068
            let shape = RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
            ZStack {
                shape
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x383C50), Color(hex: 0x15161D)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color.black.opacity(0.3), radius: side * 0.012, x: 0, y: side * 0.012)
                shape.strokeBorder(Color.white.opacity(0.09), lineWidth: max(0.5, tile * 0.006))
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: stroke)
                    .frame(width: ring, height: ring)
                Circle()
                    .trim(from: 0.3, to: 1)
                    .stroke(Palette.focus.base, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: ring, height: ring)
                TomoFace(mood: .idle, palette: .focus)
                    .frame(width: tile * 0.47, height: tile * 0.47)
            }
            .frame(width: tile, height: tile)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
