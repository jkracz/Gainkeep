import SwiftUI
import SyncCore

/// Settings summaries and links to their editors.
struct SettingsView: View {
    @Environment(SyncCoordinator.self) private var coordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsRow(title: "Calendar", systemImage: "calendar") {
                    HStack(spacing: 6) {
                        Circle().fill(coordinator.destinationColor).frame(width: 8, height: 8)
                        Text(verbatim: coordinator.settings.destinationCalendar?.displayTitle ?? "")
                    }
                }
                SettingsLink(title: "Access", systemImage: "lock", value: Text(accessName)) {
                    CalendarAccessView()
                }

                SectionLabel(Text("What syncs")).padding(.top, 24)
                SettingsLink(title: "Workout types", systemImage: "bolt", value: Text(typesSummary)) {
                    WorkoutTypesView()
                }
                SettingsLink(title: "Apps", systemImage: "square.grid.2x2", value: Text(sourcesSummary)) {
                    SourcesView()
                }
                SettingsRow(title: "Shortest workout", systemImage: "clock") {
                    Picker("Shortest workout", selection: minimumDuration) {
                        ForEach(durationChoices, id: \.self) { seconds in
                            Text(Self.label(forMinimum: seconds)).tag(seconds)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(Color(.inkSecondary))
                    // Lines the value up with the other rows', past the menu's own padding.
                    .padding(.trailing, -12)
                }

                SectionLabel(Text("How it looks")).padding(.top, 24)
                SettingsLink(title: "Event template", systemImage: "textformat", value: Text(templateSummary)) {
                    TemplateEditorView()
                }
                SettingsLink(title: "Planned events", systemImage: "checkmark", value: Text(matchingSummary)) {
                    MatchingSettingsView()
                }

                Hairline().padding(.vertical, 16)
                SettingsLink(title: "Add past workouts", systemImage: "plus", value: nil) {
                    BackfillView()
                }
                SettingsLink(title: "Privacy & about", systemImage: "info.circle", value: nil) {
                    AboutView()
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 32)
        }
        .background(Color(.canvas))
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
    }

    private var accessName: LocalizedStringResource {
        switch coordinator.calendarAccess {
        case .full: "Full"
        case .addOnly: "Add only"
        case .none: "None"
        }
    }

    private var typesSummary: LocalizedStringResource {
        let count = coordinator.settings.enabledTypes.count
        return count == 0 ? "None" : "\(count) on"
    }

    private var sourcesSummary: LocalizedStringResource {
        guard let allowlist = coordinator.settings.sourceAllowlist else { return "All" }
        return allowlist.isEmpty ? "None" : "\(allowlist.count) on"
    }

    private var templateSummary: LocalizedStringResource {
        guard let starter = StarterTemplate.allCases.first(where: { $0.template == coordinator.settings.template }) else {
            return coordinator.settings.template == .default ? "Default" : "Custom"
        }
        return starter.displayName
    }

    private var matchingSummary: LocalizedStringResource {
        guard coordinator.hasFullCalendarAccess, coordinator.settings.matchingEnabled else { return "Off" }
        switch coordinator.settings.matchMode {
        case .updatePlannedEvent: return "Update"
        case .createSeparateEvent: return "Separate"
        }
    }

    private var minimumDuration: Binding<TimeInterval> {
        Binding {
            coordinator.settings.minimumDuration
        } set: { seconds in
            coordinator.updateSettings { $0.minimumDuration = seconds }
        }
    }

    /// The offered minimums, keeping a restored value that isn't one of them.
    private var durationChoices: [TimeInterval] {
        let minutes: [TimeInterval] = [0, 5, 10, 15, 20, 30, 45, 60]
        return Set(minutes.map { $0 * 60 } + [coordinator.settings.minimumDuration]).sorted()
    }

    private static func label(forMinimum seconds: TimeInterval) -> String {
        guard seconds > 0 else { return String(localized: "No minimum") }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

/// A setting: a plain icon, its name and its value.
private struct SettingsRow<Trailing: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            RowIcon(systemImage: systemImage)
            Text(title)
                .foregroundStyle(Color(.ink))
            Spacer()
            trailing
                .foregroundStyle(Color(.inkSecondary))
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

/// A setting that opens its own screen.
private struct SettingsLink<Destination: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let value: Text?
    @ViewBuilder let destination: Destination

    var body: some View {
        NavigationLink {
            destination
        } label: {
            SettingsRow(title: title, systemImage: systemImage) {
                HStack(spacing: 10) {
                    value
                    RowChevron()
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// How much calendar access Gainkeep has, and what it allows.
private struct CalendarAccessView: View {
    var body: some View {
        List {
            CalendarAccessSection()
                .quietRow()
        }
        .quietList()
        .navigationTitle("Calendar access")
    }
}

/// Privacy details, source code and app version.
private struct AboutView: View {
    var body: some View {
        List {
            Section {
                fact("Reads your workouts from Health, and never writes to it.", systemImage: "heart")
                fact("Adds one event per workout to the calendar you chose, and only changes events it added or you matched.", systemImage: "calendar")
                fact("No server, no account and no analytics. Your workouts are read and written on this iPhone.", systemImage: "lock")
                fact("Your settings, and the list of events it added, are backed up to your own iCloud.", systemImage: "icloud")
            }
            .quietRow()

            Section {
                Link("Source code", destination: URL(string: "https://github.com/jkracz/Gainkeep")!)
                    .foregroundStyle(Color(.accent))
                LabeledContent("Version") { QuietValue(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") }
            } footer: {
                Text("Gainkeep is open source, so you can check this for yourself.").quietFootnote()
            }
            .quietRow()
        }
        .quietList()
        .navigationTitle("Privacy & about")
    }

    private func fact(_ text: LocalizedStringKey, systemImage: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            RowIcon(systemImage: systemImage)
            Text(text)
        }
        .padding(.vertical, 4)
    }
}
