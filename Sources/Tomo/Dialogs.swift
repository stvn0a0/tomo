import AppKit
import TomoCore

/// Explains where the focus and rest lengths come from. The README has the links.
enum WhyDialog {
    static let text = """
        Research has not found one best number, and the studies disagree on whether fixed or \
        self-chosen breaks work better. Short breaks do tend to lift energy and cut fatigue, so the \
        best rhythm is one you will keep.

        CLASSIC · 25 focus, 5 rest, and a 20 minute rest after 4 rounds
        The Pomodoro rhythm. In a 2023 study of 87 university students, those with fixed breaks \
        (24 minutes on and 6 off, or 12 on and 3 off) reported better concentration and motivation \
        and less fatigue than those who chose their own breaks, and got about as much done in less \
        time. Studies in 2025 and 2026 did not find that advantage, so treat it as a good default, \
        not a law.

        LONG FOCUS · 52 focus, 17 rest
        What DeskTime saw in 2014 in the most productive 10% of its users. It is one company's \
        data, not a peer-reviewed study. Good for work that takes a while to get into.

        DEEP WORK · 90 focus, 20 rest
        Popular with coaches for hard creative work. The evidence for exactly 90 minutes is thin.

        MAKE THE REST COUNT
        Stand up and move: in a Columbia University lab study of 11 adults, a 5 minute walk every \
        half hour was the only schedule that significantly lowered blood sugar. Look at something \
        far away to rest your eyes. A review of 22 study samples found that breaks of up to 10 \
        minutes give a small lift in energy and a small drop in fatigue, and its authors suggest \
        that hard mental work may need longer ones.
        """

    static func show() {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = true
        let width: CGFloat = 430
        let height = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height ?? 320
        label.frame = NSRect(x: 0, y: 0, width: width, height: ceil(height))

        let alert = NSAlert()
        alert.messageText = "Why these times?"
        alert.accessoryView = label
        alert.addButton(withTitle: "Got It")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

/// A small form for your own focus and rest lengths.
enum CustomTimesDialog {
    static func run(starting rhythm: Rhythm) -> Rhythm? {
        let focus = NumberRow(title: "Focus", value: rhythm.focusMinutes, range: Rhythm.focusRange, unit: "min")
        let rest = NumberRow(title: "Rest", value: rhythm.restMinutes, range: Rhythm.restRange, unit: "min")
        let longRest = NumberRow(
            title: "Long rest", value: rhythm.longRestMinutes, range: Rhythm.longRestRange, unit: "min (0 for none)")
        let rounds = NumberRow(
            title: "Rounds before a long rest", value: rhythm.roundsPerSet, range: Rhythm.roundsRange, unit: "")
        let rows = [focus, rest, longRest, rounds]

        let cells = rows.map { row -> [NSView] in [row.label, row.field, row.stepper, row.unitLabel] }
        let grid = NSGridView(views: cells)
        grid.rowSpacing = 8
        grid.columnSpacing = 6
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.frame = NSRect(origin: .zero, size: grid.fittingSize)

        let alert = NSAlert()
        alert.messageText = "Custom times"
        alert.informativeText = "Set your own rhythm. The timer starts over at round 1."
        alert.accessoryView = grid
        alert.addButton(withTitle: "Use These Times")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }

        return Rhythm.custom(
            focusMinutes: focus.value,
            restMinutes: rest.value,
            longRestMinutes: longRest.value,
            roundsPerSet: rounds.value)
    }
}

/// One line of the form: a name, a number you can type, and a stepper that moves it by one.
private final class NumberRow: NSObject {
    let label: NSTextField
    let field = NSTextField()
    let stepper = NSStepper()
    let unitLabel: NSTextField
    private let range: ClosedRange<Int>

    init(title: String, value: Int, range: ClosedRange<Int>, unit: String) {
        self.range = range
        label = NSTextField(labelWithString: title)
        unitLabel = NSTextField(labelWithString: unit)
        super.init()

        unitLabel.textColor = .secondaryLabelColor
        field.alignment = .right
        field.integerValue = value
        field.target = self
        field.action = #selector(fieldChanged)
        field.widthAnchor.constraint(equalToConstant: 48).isActive = true

        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.increment = 1
        stepper.valueWraps = false
        stepper.integerValue = value
        stepper.target = self
        stepper.action = #selector(stepperChanged)
    }

    /// What the field says right now, pulled into the allowed range.
    var value: Int {
        min(max(field.integerValue, range.lowerBound), range.upperBound)
    }

    @objc private func fieldChanged() {
        let current = value
        field.integerValue = current
        stepper.integerValue = current
    }

    @objc private func stepperChanged() {
        field.integerValue = stepper.integerValue
    }
}
