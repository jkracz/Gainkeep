import Foundation
import SyncCore

/// How much the user trained over the past 7 days, today included.
nonisolated struct WeekSummary: Equatable {
    struct Day: Equatable, Identifiable {
        var date: Date
        var workoutCount: Int
        var isToday: Bool

        var id: Date { date }
    }

    /// Oldest first, ending today.
    let days: [Day]
    /// The time trained, or nil when no workout's length is known.
    let duration: Duration?

    var workoutCount: Int { days.reduce(0) { $0 + $1.workoutCount } }

    /// `workouts` are the workouts in the calendar: when each started and, if known, how long it took.
    init(workouts: [(start: Date, duration: TimeInterval?)], now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let dates = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        days = dates.map { date in
            Day(
                date: date,
                workoutCount: workouts.count { calendar.isDate($0.start, inSameDayAs: date) },
                isToday: date == today
            )
        }
        let seconds = workouts
            .filter { workout in dates.contains { calendar.isDate(workout.start, inSameDayAs: $0) } }
            .compactMap(\.duration)
            .reduce(0, +)
        duration = seconds > 0 ? .seconds(seconds) : nil
    }
}
