import SwiftUI
import SyncCore

/// What matching does, shown before the user turns it on: a planned event before and after
/// a workout updates it, with Volt on what the workout filled in.
struct MatchingExplanation: View {
    @Environment(SyncCoordinator.self) private var coordinator

    var body: some View {
        let example = Example(settings: coordinator.settings)
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(Text("Before"))
            PlanBlock(content: example.planned, color: coordinator.destinationColor)
            SectionLabel(Text("After your run"))
                .padding(.top, 14)
            PlanBlock(content: example.planned, color: coordinator.destinationColor, times: example.updated, stats: example.addedNotes)
            VStack(alignment: .leading, spacing: 16) {
                Check(text: "Your title and notes stay")
                Check(text: "Moves to when you actually trained")
                Check(text: "Asks you if it isn't sure")
            }
            .padding(.top, 20)
        }
    }

    /// A planned run today, and the same event after a run that started a little late.
    private struct Example {
        let planned: EventContent
        let updated: EventContent
        /// The lines the workout added to the notes.
        let addedNotes: String

        init(settings: Settings) {
            let clock = SystemClock()
            let start = clock.calendar.date(bySettingHour: 7, minute: 0, second: 0, of: clock.now) ?? clock.now
            let notes = String(localized: "Easy pace by the river")
            planned = EventContent(
                title: String(localized: "Run with Sam"),
                start: start,
                end: start.addingTimeInterval(45 * 60),
                notes: notes
            )
            // The sample run lasts 28 minutes, so it starts at 7:12.
            let workout = Workout.sample(.running, endingAt: start.addingTimeInterval(40 * 60))
            updated = MatchingExample.updating(planned, with: workout, settings: settings, clock: clock)
            addedNotes = updated.readableNotes.replacing(notes, with: "", maxReplacements: 1)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

private struct Check: View {
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: "checkmark")
                .font(.subheadline.bold())
                .foregroundStyle(Color(.accent))
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Color(.ink))
        }
    }
}

/// A planned event in its calendar, with anything a workout changed marked in Volt.
private struct PlanBlock: View {
    let content: EventContent
    let color: Color
    /// The event after the workout moved it, or nil before.
    var times: EventContent?
    var stats = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: content.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color(.ink))
                Spacer(minLength: 8)
                let shown = times ?? content
                Text(shown.start..<max(shown.start, shown.end), format: .interval.hour().minute())
                    .font(.subheadline.weight(times == nil ? .regular : .bold))
                    .foregroundStyle(times == nil ? Color(.ink) : Color(.onVolt))
                    .filledIn(times != nil)
            }
            Text(verbatim: content.notes ?? "")
                .font(.subheadline)
                .foregroundStyle(Color(.inkSecondary))
            if !stats.isEmpty {
                Text(verbatim: stats)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color(.onVolt))
                    .filledIn(true)
                    .padding(.top, 4)
            }
        }
        .eventBlock(color: color)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    /// A Volt patch behind something the workout filled in. It hangs outside the text, so
    /// the text stays where it was.
    func filledIn(_ isFilledIn: Bool) -> some View {
        background {
            if isFilledIn {
                Color(.volt)
                    .clipShape(.rect(cornerRadius: 6))
                    .padding(.horizontal, -7)
                    .padding(.vertical, -3)
            }
        }
    }
}

/// Asks before turning matching on: the explanation, then Turn On or Not Now.
private struct MatchingExplanationSheet: View {
    @Environment(\.dismiss) private var dismiss
    let turnOn: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        Text("Update planned events")
                            .font(.title.bold())
                            .foregroundStyle(Color(.ink))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        CloseButton()
                    }
                    Text("Planned a run? When you do it, Gainkeep fills in that event instead of adding a copy.")
                        .foregroundStyle(Color(.inkSecondary))
                }
                MatchingExplanation()
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 32)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.sheet))
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Turn on") {
                    MatchingExplanation.hasTurnedOnMatching = true
                    turnOn()
                    dismiss()
                }
                .buttonStyle(.primary)
                Button("Not now") { dismiss() }
                    .buttonStyle(.plainBold)
            }
            .padding(.horizontal, Theme.gutter)
        }
    }
}

extension MatchingExplanation {
    private static let turnedOnKey = "hasTurnedOnMatching"

    /// Whether the user has turned matching on after seeing the explanation, on this device.
    static var hasTurnedOnMatching: Bool {
        get { UserDefaults.standard.bool(forKey: turnedOnKey) }
        set { UserDefaults.standard.set(newValue, forKey: turnedOnKey) }
    }
}

extension View {
    /// Shows the matching explanation in a sheet. "Turn on" calls `turnOn`; "Not now" only closes it.
    func matchingExplanationSheet(isPresented: Binding<Bool>, turnOn: @escaping () -> Void) -> some View {
        sheet(isPresented: isPresented) {
            MatchingExplanationSheet(turnOn: turnOn)
        }
    }
}

/// The switch for matching, for Settings. Turning it on the first time shows the
/// explanation, and matching only turns on if the user agrees there.
struct MatchingToggle<Label: View>: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @State private var isExplaining = false
    @ViewBuilder let label: Label

    var body: some View {
        Toggle(isOn: Binding(
            get: { coordinator.settings.matchingEnabled },
            set: { isOn in
                if isOn, !MatchingExplanation.hasTurnedOnMatching {
                    isExplaining = true
                } else {
                    coordinator.updateSettings { $0.matchingEnabled = isOn }
                }
            }
        )) {
            label
        }
        .matchingExplanationSheet(isPresented: $isExplaining) {
            coordinator.updateSettings { $0.turnOnMatching() }
        }
    }
}
