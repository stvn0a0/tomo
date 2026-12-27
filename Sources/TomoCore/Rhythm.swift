import Foundation

/// The parts of a cycle: focus, a short rest, and (in some rhythms) a longer rest after a full set.
public enum Phase: String, Codable, Equatable, Sendable {
    case focus
    case rest
    case longRest

    public var isRest: Bool { self != .focus }
}

/// How long each part lasts, in minutes.
public struct Rhythm: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var focusMinutes: Int
    public var restMinutes: Int
    /// 0 means this rhythm has no long rest.
    public var longRestMinutes: Int
    /// Focus rounds in a set. The long rest comes after the last one.
    public var roundsPerSet: Int

    public init(
        id: String,
        name: String,
        focusMinutes: Int,
        restMinutes: Int,
        longRestMinutes: Int = 0,
        roundsPerSet: Int = 1
    ) {
        self.id = id
        self.name = name
        self.focusMinutes = focusMinutes
        self.restMinutes = restMinutes
        self.longRestMinutes = longRestMinutes
        self.roundsPerSet = roundsPerSet
    }

    public var hasLongRest: Bool { longRestMinutes > 0 && roundsPerSet > 1 }

    public func minutes(for phase: Phase) -> Int {
        switch phase {
        case .focus: return focusMinutes
        case .rest: return restMinutes
        case .longRest: return longRestMinutes
        }
    }
}

public extension Rhythm {
    /// The default. 25 minutes of focus, 5 of rest, and a 20 minute rest after every fourth round.
    static let classic = Rhythm(
        id: "classic", name: "Classic", focusMinutes: 25, restMinutes: 5, longRestMinutes: 20, roundsPerSet: 4)
    /// What DeskTime saw in its most productive users.
    static let longFocus = Rhythm(id: "long-focus", name: "Long focus", focusMinutes: 52, restMinutes: 17)
    /// One long block for hard thinking.
    static let deepWork = Rhythm(id: "deep-work", name: "Deep work", focusMinutes: 90, restMinutes: 20)

    static let presets: [Rhythm] = [classic, longFocus, deepWork]

    static let customID = "custom"
    static let focusRange = 1...180
    static let restRange = 1...60
    static let longRestRange = 0...120
    static let roundsRange = 2...8

    /// A rhythm with your own numbers. Anything out of range is pulled back into range.
    static func custom(focusMinutes: Int, restMinutes: Int, longRestMinutes: Int, roundsPerSet: Int) -> Rhythm {
        func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
            min(max(value, range.lowerBound), range.upperBound)
        }
        return Rhythm(
            id: customID,
            name: "Custom",
            focusMinutes: clamp(focusMinutes, focusRange),
            restMinutes: clamp(restMinutes, restRange),
            longRestMinutes: clamp(longRestMinutes, longRestRange),
            roundsPerSet: clamp(roundsPerSet, roundsRange))
    }
}
