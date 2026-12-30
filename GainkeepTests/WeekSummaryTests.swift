import Foundation
import Testing
@testable import Gainkeep

@Suite("The past week on Home")
struct WeekSummaryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    @Test("The week is the past 7 days, ending today")
    func endsToday() {
        let week = WeekSummary(workouts: [], now: date(12, 9), calendar: calendar)

        #expect(week.days.map { calendar.component(.day, from: $0.date) } == [6, 7, 8, 9, 10, 11, 12])
        #expect(week.days.map(\.isToday) == [false, false, false, false, false, false, true])
        #expect(week.workoutCount == 0)
        #expect(week.duration == nil)
    }

    @Test("Each day counts its own workouts, and older ones are left out")
    func countsPerDay() {
        let week = WeekSummary(
            workouts: [
                (date(12, 7), 1800), (date(9, 6), 3600), (date(9, 18), nil), (date(5, 23), 9000),
            ],
            now: date(12, 9),
            calendar: calendar
        )

        #expect(week.days.map(\.workoutCount) == [0, 0, 0, 2, 0, 0, 1])
        #expect(week.workoutCount == 3)
        #expect(week.duration == .seconds(5400))
    }
}
