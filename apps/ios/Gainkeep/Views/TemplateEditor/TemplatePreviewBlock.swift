import SwiftUI
import SyncCore

/// Renders the template being edited with a recent workout, or sample data for
/// types the user hasn't recorded, using the same renderer and clock as sync.
struct TemplatePreviewBlock: View {
    var template: EventTemplate

    @Environment(SyncCoordinator.self) private var coordinator
    @State private var choices = TemplatePreview.choices(recent: [], now: SystemClock().now)
    @State private var selectedID: TemplatePreview.Choice.ID?
    private let clock = SystemClock()

    private var choice: TemplatePreview.Choice? {
        choices.first { $0.id == selectedID } ?? choices.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let workout = choice?.workout {
                let rendered = TemplateRenderer(locale: clock.locale, calendar: clock.calendar).render(template, for: workout)
                EventBlock(title: rendered.title, start: workout.start, end: workout.end, color: coordinator.destinationColor) { EmptyView() }
                if !rendered.notes.isEmpty {
                    EventNotes(notes: rendered.notes)
                }
                if coordinator.settings.footerEnabled {
                    // The line Gainkeep adds to recognise its own events.
                    Text(verbatim: Footer.line(for: workout.id))
                        .font(.footnote)
                        .foregroundStyle(Color(.inkTertiary))
                        .padding(.leading, 17)
                        .accessibilityHint(Text("Added by Gainkeep. It isn't part of your template."))
                }
            }
            Picker("Workout", selection: $selectedID) {
                ForEach(choices) { choice in
                    label(for: choice).tag(Optional(choice.id))
                }
            }
            .pickerStyle(.menu)
            .font(.subheadline)
            .tint(Color(.inkSecondary))
            // Past the menu's own padding, so it lines up with the notes.
            .padding(.leading, 5)
        }
        .task { await loadRecentWorkouts() }
    }

    private func label(for choice: TemplatePreview.Choice) -> Text {
        let type = choice.workout.activityType
        let name = type.displayName
        if choice.isSample {
            return Text("\(name) · Sample")
        }
        return Text(verbatim: "\(name) · \(choice.workout.start.formatted(.dateTime.day().month().hour().minute()))")
    }

    private func loadRecentWorkouts() async {
        // Without Health access there are no recent workouts, so the preview uses samples.
        let recent = (try? await coordinator.health.recentWorkouts(limit: 20)) ?? []
        choices = TemplatePreview.choices(recent: recent, now: clock.now)
        if selectedID == nil || !choices.contains(where: { $0.id == selectedID }) {
            selectedID = choices.first?.id
        }
    }
}
