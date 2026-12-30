import SwiftUI
import SyncCore
import UIKit

/// When the calendar was last synced, or what's stopping it. Problems replace the
/// usual line, so there's one place to look.
struct SyncStatusLine: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(\.openURL) private var openURL
    @State private var refreshStatus = UIApplication.shared.backgroundRefreshStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if coordinator.isWaitingForICloudImport, let waiting = WaitingForICloudImport().errorDescription {
                Text(verbatim: waiting)
            } else if !hasProblem {
                // Redrawn every minute, to keep "2 min ago" true.
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    synced(now: context.date)
                }
            }
            if let error = coordinator.lastError {
                ProblemLine(text: Text(verbatim: error), color: Color(.danger))
            }
            if coordinator.calendarAccess == .addOnly {
                ProblemLine(
                    text: Text("With add-only access, Gainkeep can't update, undo or match events."),
                    buttonTitle: "Grant full access"
                ) {
                    Task { await coordinator.grantFullCalendarAccess() }
                }
            }
            switch refreshStatus {
            case .available:
                EmptyView()
            case .denied:
                ProblemLine(
                    text: Text("Background App Refresh is off, so workouts appear only when you open Gainkeep."),
                    buttonTitle: "Turn on in Settings"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            default:
                ProblemLine(text: Text("Background App Refresh isn't available, so workouts appear only when you open Gainkeep."))
            }
        }
        .font(.subheadline)
        .foregroundStyle(Color(.inkSecondary))
        .task {
            for await _ in NotificationCenter.default.signals(named: UIApplication.backgroundRefreshStatusDidChangeNotification) {
                refreshStatus = UIApplication.shared.backgroundRefreshStatus
            }
        }
    }

    private var hasProblem: Bool {
        coordinator.lastError != nil || coordinator.calendarAccess == .addOnly || refreshStatus != .available
    }

    private func synced(now: Date) -> Text {
        let calendar = coordinator.settings.destinationCalendar?.displayTitle ?? ""
        if coordinator.isSyncing { return Text("Syncing…") }
        guard let pass = coordinator.lastPass else { return Text("Adding workouts to \(calendar)") }
        // The timeline's date can be a moment before a pass that just finished.
        guard now.timeIntervalSince(pass.finishedAt) >= 60 else { return Text("Synced to \(calendar) just now") }
        return Text("Synced to \(calendar), \(pass.finishedAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))")
    }
}

/// Something that keeps workouts from syncing properly, with a way to fix it.
private struct ProblemLine: View {
    let text: Text
    var color = Color(.warning)
    var buttonTitle: LocalizedStringKey?
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            text.foregroundStyle(color)
            if let buttonTitle {
                Button(buttonTitle, action: action)
                    .font(.subheadline.bold())
            }
        }
    }
}

/// The past week in a number, a time and a row of days.
struct WeekHeader: View {
    let week: WeekSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(week.workoutCount) workouts")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Group {
                    if let duration = week.duration {
                        Text("\(duration.formatted(.units(allowed: [.hours, .minutes], width: .narrow))) in the last 7 days")
                    } else {
                        Text("In the last 7 days")
                    }
                }
                .foregroundStyle(Color(.inkSecondary))
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(week.days) { day in
                    DayCircle(day: day)
                    if day != week.days.last { Spacer(minLength: 0) }
                }
            }
        }
    }
}

/// A day of the week. Volt means the user trained, a ring means today, and dots count
/// the workouts when there was more than one.
private struct DayCircle: View {
    let day: WeekSummary.Day
    /// Dots beyond this say nothing more at a glance.
    private static let maxDots = 4

    private var trained: Bool { day.workoutCount > 0 }

    var body: some View {
        VStack(spacing: 7) {
            Text(day.date, format: .dateTime.weekday(.narrow))
                .font(.system(size: 14, weight: trained ? .bold : .regular))
                .foregroundStyle(trained ? Color(.onVolt) : Color(.inkTertiary))
                .frame(width: 38, height: 38)
                .background(trained ? Color(.volt) : Color(.fillSubtle), in: .circle)
                .overlay {
                    if day.isToday {
                        Circle().strokeBorder(Color(.ink), lineWidth: 2).padding(-4)
                    }
                }
            HStack(spacing: 3) {
                if day.workoutCount > 1 {
                    ForEach(0..<min(day.workoutCount, Self.maxDots), id: \.self) { _ in
                        Circle().fill(Color(.ink)).frame(width: 4, height: 4)
                    }
                }
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(day.date.formatted(.dateTime.weekday(.wide))): \(day.workoutCount) workouts"))
    }
}

/// Asks whether a held workout is one the user planned.
struct ReviewCard: View {
    @Environment(SyncCoordinator.self) private var coordinator
    let item: FeedItem
    /// Lets the user pick among several plans.
    let choose: () -> Void
    @State private var candidates: [CalendarEvent] = []
    @State private var problem: LocalizedStringResource?

    /// The plan to ask about by name: only when there's no doubt which one is meant.
    private var plan: CalendarEvent? { candidates.count == 1 ? candidates.first : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if let plan {
                        Text("Was this “\(plan.content.title)”?")
                    } else {
                        Text("Did you plan this workout?")
                    }
                }
                .font(.headline.bold())
                .foregroundStyle(Color(.ink))
                Text("\(item.name) · \(item.date.relativeDayAndTime)")
                    .font(.subheadline)
                    .foregroundStyle(Color(.inkSecondary))
            }
            HStack(spacing: 22) {
                Group {
                    if let plan {
                        Button("Yes, match it") { Task { await match(plan) } }
                    } else {
                        Button("Find it", action: choose)
                    }
                }
                .buttonStyle(.compactPrimary)
                Button("Keep separate") { Task { await addSeparately() } }
                    .buttonStyle(.plainBold)
            }
            .disabled(coordinator.isSyncing || !coordinator.hasFullCalendarAccess)
        }
        .card()
        .task(id: coordinator.lastPass?.finishedAt) {
            guard coordinator.hasFullCalendarAccess else { return }
            candidates = (try? await coordinator.matchCandidates(for: item.current)) ?? []
        }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if let problem { Text(problem) }
        }
    }

    private func match(_ plan: CalendarEvent) async {
        do {
            try await coordinator.match(item.current, to: plan)
        } catch {
            problem = "The event or the workout may have changed. Check your calendar, then try again."
        }
    }

    private func addSeparately() async {
        do {
            try await coordinator.addSeparateEvent(for: item.current)
        } catch {
            if case ManualMatchError.notAdded(let reason) = error {
                problem = reason.logDescription
            } else {
                problem = "The workout may have changed in Health. Try again later."
            }
        }
    }
}

/// A workout in the feed: its name, stats and start time.
struct FeedRow: View {
    let item: FeedItem
    let workout: Workout?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name)
                    .font(.headline.bold())
                    .foregroundStyle(item.status.isInCalendar ? Color(.ink) : Color(.inkSecondary))
                    .lineLimit(1)
                if !details.isEmpty {
                    Text(verbatim: details.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Color(.inkSecondary))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(item.date, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(Color(.inkSecondary))
        }
        .frame(minHeight: 62)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var details: [String] {
        [workout?.distanceText, workout?.durationText, item.status.note.map { String(localized: $0) }].compactMap(\.self)
    }
}

extension Workout {
    var distanceText: String? {
        guard let meters = metrics.distanceMeters, meters > 0 else { return nil }
        return Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    var durationText: String {
        Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

extension Date {
    /// "today, 7:44 AM", for the middle of a line.
    var relativeDayAndTime: String {
        let time = formatted(.dateTime.hour().minute())
        if Calendar.current.isDateInToday(self) { return String(localized: "today, \(time)") }
        if Calendar.current.isDateInYesterday(self) { return String(localized: "yesterday, \(time)") }
        return formatted(.dateTime.weekday().day().month().hour().minute())
    }
}

/// How many workouts were left out, and why when it's one simple reason.
struct SkippedRow: View {
    let items: [FeedItem]
    let minimumDuration: TimeInterval

    var body: some View {
        HStack {
            Group {
                if areAllTooShort {
                    Text("\(items.count) skipped, shorter than \(Duration.seconds(minimumDuration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))")
                } else {
                    Text("\(items.count) skipped")
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color(.inkSecondary))
            Spacer()
            RowChevron()
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private var areAllTooShort: Bool {
        items.allSatisfy { if case .skip(_, .tooShort) = $0.current.action { true } else { false } }
    }
}

/// The workouts Gainkeep left out, and why.
struct SkippedView: View {
    let items: [FeedItem]

    var body: some View {
        List(items) { item in
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name)
                    .font(.headline.bold())
                Text(item.current.action.logDescription)
                    .font(.subheadline)
                    .foregroundStyle(Color(.inkSecondary))
                Text(item.date.relativeDayAndTime)
                    .font(.footnote)
                    .foregroundStyle(Color(.inkSecondary))
            }
            .quietRow()
        }
        .quietList()
        .navigationTitle("Skipped")
    }
}
