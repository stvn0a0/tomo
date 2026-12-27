import Foundation

/// Where the timer was, kept on disk so that quitting in the middle of a round does not lose it.
public struct SavedRound: Codable, Equatable, Sendable {
    /// The day it was saved, like "2026-11-17".
    public let day: String
    public let rhythm: Rhythm
    public let phase: Phase
    public let round: Int
    /// In real seconds, even when the timer that saved it was sped up.
    public let secondsLeft: Double
}
