import Foundation

/// How much focusing got done on one calendar day.
public struct DayStats: Codable, Equatable, Sendable {
    /// The day these numbers belong to, like "2026-11-17".
    public private(set) var day: String
    public private(set) var rounds: Int
    public private(set) var focusSeconds: Int

    public init(day: String = "", rounds: Int = 0, focusSeconds: Int = 0) {
        self.day = day
        self.rounds = rounds
        self.focusSeconds = focusSeconds
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The numbers for the day `date` falls on: these, or zeros if these are from another day.
    public func today(at date: Date, calendar: Calendar = .current) -> DayStats {
        let key = Self.dayKey(for: date, calendar: calendar)
        return day == key ? self : DayStats(day: key)
    }

    /// Counts one finished focus round. Starts from zero again when the day has changed.
    public mutating func recordFocus(seconds: Int, at date: Date, calendar: Calendar = .current) {
        self = today(at: date, calendar: calendar)
        rounds += 1
        focusSeconds += seconds
    }
}
