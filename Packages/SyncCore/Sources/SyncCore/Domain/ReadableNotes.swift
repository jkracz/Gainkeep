import Foundation

extension EventContent {
    /// The notes without the lines the app uses to recognise its own events: the footer
    /// and the workout section's markers. For showing an event inside the app, where they say
    /// nothing new. The event itself keeps them.
    public var readableNotes: String {
        (notes ?? "").components(separatedBy: "\n")
            .filter { !Footer.isAnyPresent(in: $0) && !WorkoutSection.isMarker($0) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
