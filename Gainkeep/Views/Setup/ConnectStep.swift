import SwiftUI
import SyncCore
import UIKit

/// Health and calendar permissions with a destination calendar picker.
struct ConnectStep: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(SetupModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        SetupScreen(
            step: .connect,
            title: "Connect",
            subtitle: Text("Allow both, then pick a calendar."),
            buttonTitle: "Continue",
            buttonDisabled: !model.healthRequested || model.selectedCalendar == nil,
            action: { model.showStep(after: .connect) }
        ) {
            VStack(spacing: 0) {
                HealthPermission()
                Hairline(inset: PermissionLayout.titleInset)
                CalendarPermission()
            }
            CalendarPicker()
        }
        .task {
            // Reinstalls can retain calendar permission.
            if model.calendars == nil, await coordinator.calendar.accessMode() == .full {
                await model.refreshCalendars(coordinator)
            }
        }
    }
}

private enum PermissionLayout {
    /// Where a permission's title starts, past its icon.
    static let titleInset: CGFloat = 38
}

/// A permission: what it's for, any note about it, and whether it's allowed.
private struct PermissionRow<Trailing: View, Note: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 20))
                    .foregroundStyle(Color(.ink))
                    .frame(width: PermissionLayout.titleInset - 14)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.bold())
                        .foregroundStyle(Color(.ink))
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color(.inkSecondary))
                }
                Spacer(minLength: 8)
                trailing
            }
            note
                .font(.footnote)
                .foregroundStyle(Color(.inkSecondary))
                .padding(.leading, PermissionLayout.titleInset)
        }
        .padding(.vertical, 14)
    }
}

private struct HealthPermission: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(SetupModel.self) private var model

    var body: some View {
        PermissionRow(title: "Apple Health", detail: "Reads your workouts", systemImage: "heart.fill") {
            if !coordinator.health.isHealthDataAvailable {
                EmptyView()
            } else if model.healthRequested {
                AccentTick().accessibilityLabel(Text("Allowed"))
            } else {
                Button("Allow") {
                    Task { _ = await model.requestHealthAccess(coordinator) }
                }
                .buttonStyle(.allow)
            }
        } note: {
            if !coordinator.health.isHealthDataAvailable {
                Text("Health isn't available on this device, so Gainkeep can't read your workouts.")
                    .foregroundStyle(Color(.danger))
            }
        }
    }
}

private struct CalendarPermission: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(SetupModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        PermissionRow(title: "Calendar", detail: "Adds one event per workout", systemImage: "calendar") {
            if model.calendars != nil {
                AccentTick().accessibilityLabel(Text("Allowed"))
            } else {
                Button("Allow") {
                    Task { await model.requestCalendarAccess(coordinator) }
                }
                .buttonStyle(.allow)
            }
        } note: {
            if model.calendars == nil {
                if model.calendarAccessDenied {
                    Button("Turn on in Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.subheadline.bold())
                } else {
                    Button("Add events only, without full access") {
                        Task { await model.requestAddOnlyAccess(coordinator) }
                    }
                }
            }
        }
    }
}

/// The calendars workouts can go to, once the app may see them.
private struct CalendarPicker: View {
    @Environment(SetupModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let calendars = model.calendars {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(Text("Add workouts to"))
                    .padding(.bottom, 6)
                if model.isAddOnly {
                    CalendarChoice(title: CalendarReference.defaultCalendar.displayTitle, color: nil, isSelected: true) {}
                    Text("With add-only access, iOS picks your default calendar. Change it in Settings → Apps → Calendar.")
                        .font(.footnote)
                        .foregroundStyle(Color(.inkSecondary))
                } else {
                    ForEach(calendars) { calendar in
                        CalendarChoice(
                            title: calendar.title,
                            color: model.calendarColors[calendar.id],
                            isSelected: model.selectedCalendarID == calendar.id
                        ) {
                            model.selectedCalendarID = calendar.id
                        }
                    }
                    Button("Make a new one in Calendar") {
                        if let url = URL(string: "calshow://") { openURL(url) }
                    }
                    .font(.subheadline.bold())
                    .frame(minHeight: 44)
                    // iOS doesn't say who a calendar is shared with, so the user has to know.
                    Text("If a calendar is shared, others see your workouts too.")
                        .font(.footnote)
                        .foregroundStyle(Color(.inkSecondary))
                }
            }
        }
    }
}

/// A selectable calendar.
private struct CalendarChoice: View {
    let title: String
    let color: CalendarColor?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Circle()
                    .fill(color.map { Color($0) } ?? Color(.inkTertiary))
                    .frame(width: 12, height: 12)
                Text(verbatim: title)
                    .fontWeight(isSelected ? .bold : .regular)
                    .foregroundStyle(Color(.ink))
                Spacer()
                if isSelected { AccentTick() }
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The Allow button beside a permission. Outlined, so Continue stays the one bold button.
private struct AllowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .padding(.horizontal, 18)
            .frame(minHeight: 38)
            .foregroundStyle(Color(.ink))
            .overlay(Capsule().strokeBorder(Color(.outline), lineWidth: 1.5))
            .frame(minHeight: 44)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private extension ButtonStyle where Self == AllowButtonStyle {
    static var allow: AllowButtonStyle { AllowButtonStyle() }
}
