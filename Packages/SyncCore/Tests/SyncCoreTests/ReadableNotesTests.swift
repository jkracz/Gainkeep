import Foundation
import SyncCore
import Testing

@Suite("Showing events and workouts in the app")
struct ReadableNotesTests {
    private let workoutID = UUID()

    private func content(notes: String?) -> EventContent {
        EventContent(title: "Run", start: .now, end: .now, notes: notes)
    }

    @Test("An added event's notes read without the footer")
    func dropsFooter() {
        let notes = Footer.appending(to: "Pace: 5:10 /km", workoutID: workoutID)

        #expect(content(notes: notes).readableNotes == "Pace: 5:10 /km")
    }

    @Test("A matched event keeps the user's notes and the workout's lines, without the markers")
    func dropsSectionMarkers() {
        let notes = WorkoutSection.replacing(in: "Easy pace by the river", with: "Pace: 5:10 /km", workoutID: workoutID)

        #expect(content(notes: notes).readableNotes == "Easy pace by the river\n\nPace: 5:10 /km")
    }

    @Test("An event without notes has nothing to read")
    func emptyNotes() {
        #expect(content(notes: nil).readableNotes.isEmpty)
        #expect(content(notes: Footer.line(for: workoutID)).readableNotes.isEmpty)
    }
}

@Suite("Counting the workouts setup would add")
struct EligibleWorkoutCountTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func workout(_ type: WorkoutActivityType = .running, hoursIn: Double, minutes: Double = 40, source: String = "com.apple.health") -> Workout {
        let begin = start.addingTimeInterval(hoursIn * 3600)
        return Workout(
            activityType: type, start: begin, end: begin.addingTimeInterval(minutes * 60),
            source: WorkoutSourceApp(bundleIdentifier: source, name: source)
        )
    }

    @Test("Only workouts the filters let in count")
    func countsEligible() {
        let settings = Settings(enabledTypes: [.running], minimumDuration: 600)
        let workouts = [
            workout(hoursIn: 1),
            workout(hoursIn: -1),
            workout(hoursIn: 5, minutes: 4),
            workout(.yoga, hoursIn: 8),
        ]

        #expect(settings.eligibleWorkoutCount(in: workouts, since: start) == 1)
    }

    @Test("Copies of a workout from two apps count once")
    func countsCopiesOnce() {
        let settings = Settings(enabledTypes: [.running])
        let workouts = [workout(hoursIn: 1), workout(hoursIn: 1, source: "com.strava")]

        #expect(settings.eligibleWorkoutCount(in: workouts, since: start) == 1)
    }
}

@Suite("Turning matching on")
struct TurnOnMatchingTests {
    @Test("Turning matching on asks about unclear matches")
    func asksWhenUnclear() {
        var settings = Settings()

        settings.turnOnMatching()

        #expect(settings.matchingEnabled)
        #expect(settings.holdUnclearMatchesForReview)
    }

    @Test("When matching is already on, the unclear-match choice stays as it was")
    func keepsExistingChoice() {
        var settings = Settings(matchingEnabled: true, holdUnclearMatchesForReview: false)

        settings.turnOnMatching()

        #expect(settings.holdUnclearMatchesForReview == false)
    }
}
