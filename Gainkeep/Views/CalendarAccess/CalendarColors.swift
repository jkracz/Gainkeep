import SwiftUI
import SyncCore

extension SyncCoordinator {
    /// The colour of the calendar workouts go to, or a stand-in when the app can't see it.
    var destinationColor: Color { color(ofCalendar: settings.destinationCalendar?.id) }

    /// A calendar's own colour. Workout types don't have colours of their own.
    func color(ofCalendar id: String?) -> Color {
        id.flatMap { calendarColors[$0] }.map { Color($0) } ?? Color(.exampleCalendar)
    }
}
