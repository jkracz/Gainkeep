import SwiftUI
import SyncCore

/// Workout filters, backfill and matching choices before syncing starts.
struct ReadyStep: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(SetupModel.self) private var model
    @State private var isExplainingMatching = false

    var body: some View {
        @Bindable var model = model
        SetupScreen(
            step: .ready,
            title: "Ready to sync",
            subtitle: subtitle,
            buttonTitle: "Start syncing",
            buttonDisabled: model.selectedCalendar == nil || coordinator.settings.enabledTypes.isEmpty || model.isStarting,
            action: { await model.startSyncing(coordinator) }
        ) {
            WorkoutTypeChips()

            VStack(spacing: 0) {
                Toggle(isOn: $model.addsPastWeek) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add the past 7 days")
                            .font(.headline.bold())
                            .foregroundStyle(Color(.ink))
                        Text(pastWeekDetail)
                            .font(.subheadline)
                            .foregroundStyle(Color(.inkSecondary))
                    }
                }
                .padding(.vertical, 12)
                // Matching reads the user's events, which add-only access can't.
                if !model.isAddOnly {
                    Hairline()
                    Toggle(isOn: matching) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Update planned events")
                                .font(.headline.bold())
                                .foregroundStyle(Color(.ink))
                            Text("Fills in the run you planned instead of adding a copy.")
                                .font(.subheadline)
                                .foregroundStyle(Color(.inkSecondary))
                            Button("See how") { isExplainingMatching = true }
                                .font(.subheadline.bold())
                                .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
        }
        .task(id: coordinator.settings.enabledTypes) { await model.countPastWeek(coordinator) }
        .matchingExplanationSheet(isPresented: $isExplainingMatching) {
            model.enablesMatching = true
        }
    }

    private var subtitle: Text {
        let calendar = model.selectedCalendar?.title ?? ""
        return Text("Choose what goes in \(calendar).")
    }

    private var pastWeekDetail: LocalizedStringKey {
        if let restored = coordinator.settings.syncStartDate {
            "Workouts since \(restored.formatted(.dateTime.day().month().year())) are added, as before"
        } else if !model.addsPastWeek {
            "Only workouts you start from now on"
        } else if let count = model.pastWeekCount, count > 0 {
            "\(count) workouts found"
        } else {
            "So your calendar isn't empty"
        }
    }

    private var matching: Binding<Bool> {
        Binding {
            model.showsMatchingOn(coordinator.settings)
        } set: { isOn in
            if isOn, !MatchingExplanation.hasTurnedOnMatching {
                isExplainingMatching = true
            } else {
                model.enablesMatching = isOn
            }
        }
    }
}

/// Toggleable workout-type chips.
struct WorkoutTypeChips: View {
    @Environment(SyncCoordinator.self) private var coordinator

    private var enabled: Set<WorkoutActivityType> { coordinator.settings.enabledTypes }

    var body: some View {
        let types = WorkoutActivityType.listed(enabled: enabled)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel(Text("\(enabled.count) types on"))
                Spacer()
                Button("Select all") {
                    coordinator.updateSettings { $0.enabledTypes.formUnion(types) }
                }
                .font(.subheadline.bold())
                .disabled(Set(types).isSubset(of: enabled))
            }
            FlowLayout(spacing: 8) {
                ForEach(types, id: \.self) { type in
                    TypeChip(type: type, isOn: enabled.contains(type)) {
                        coordinator.updateSettings { settings in
                            if settings.enabledTypes.contains(type) {
                                settings.enabledTypes.remove(type)
                            } else {
                                settings.enabledTypes.insert(type)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct TypeChip: View {
    let type: WorkoutActivityType
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: type.displayName)
                .font(.subheadline.weight(isOn ? .bold : .regular))
                .foregroundStyle(isOn ? Color(.ink) : Color(.inkSecondary))
                .padding(.horizontal, 16)
                .frame(minHeight: 38)
                .background(isOn ? Color(.fill) : Color.clear, in: .capsule)
                .overlay {
                    if !isOn { Capsule().strokeBorder(Color(.outline), lineWidth: 1) }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
