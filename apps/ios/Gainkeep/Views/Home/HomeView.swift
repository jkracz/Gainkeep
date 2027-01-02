import SwiftUI
import SyncCore

/// The week so far, any question about a workout, and the workouts by day.
struct HomeView: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase
    @State private var workouts: [UUID: Workout] = [:]
    @State private var selected: FeedItem?
    @State private var matching: ActivityLogEntry?
    @State private var removal = PendingRemoval()

    private var items: [FeedItem] {
        FeedItem.items(from: coordinator.activityLog).filter { !removal.hiddenIDs.contains($0.current.id) }
    }

    var body: some View {
        let items = items
        let questions = items.filter { $0.status == .needsReview }
        let skipped = items.filter { $0.status == .skipped }
        let shown = items.filter { $0.status != .skipped && $0.status != .needsReview }
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    SyncStatusLine()
                    if items.isEmpty {
                        // Until a pass has run, there may be workouts it hasn't found yet.
                        if coordinator.lastPass != nil || coordinator.lastError != nil {
                            EmptyFeed()
                                .padding(.top, 120)
                        }
                    } else {
                        WeekHeader(week: week(of: shown))
                            .padding(.top, 24)
                        ForEach(questions) { item in
                            ReviewCard(item: item) { matching = item.current }
                                .padding(.top, 20)
                        }
                        ForEach(days(of: shown), id: \.self) { day in
                            SectionLabel(dayTitle(day))
                                .padding(.top, 28)
                            ForEach(shown.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }) { item in
                                Button { selected = item } label: {
                                    FeedRow(item: item, workout: workouts[item.id])
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if !skipped.isEmpty {
                            NavigationLink {
                                SkippedView(items: skipped)
                            } label: {
                                SkippedRow(items: skipped, minimumDuration: coordinator.settings.minimumDuration)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 20)
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 80)
            }
            .background(Color(.canvas))
            .refreshable { await coordinator.sync() }
            .safeAreaBar(edge: .top) { header }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let entry = removal.entry {
                    UndoToast(name: entry.workoutName) { removal.cancel() }
                        .id(entry.id)
                        .padding(.horizontal, Theme.gutter)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: removal.entry)
        }
        .sheet(item: $selected) { item in
            WorkoutSheet(opened: item, workout: workouts[item.id]) { entry in
                removal.start(entry, coordinator: coordinator)
            }
        }
        .sheet(item: $matching) { entry in
            MatchEventView(entry: entry)
        }
        .alert("Couldn't remove", isPresented: $removal.failed) {
            Button("OK", role: .cancel) {}
        } message: {
            if removal.refusedForEdit {
                Text("You changed this event in your calendar, so it's yours now and Gainkeep won't delete it.")
            } else {
                Text("The event may have changed or been deleted. Check your calendar, then try again.")
            }
        }
        .task(id: coordinator.activityLog) { await loadWorkouts() }
        .onChange(of: scenePhase) { _, phase in
            // Leaving the app shouldn't lose a removal the user meant.
            if phase != .active { removal.commitNow(coordinator: coordinator) }
        }
    }

    private var header: some View {
        HStack {
            LogoHeader()
            Spacer()
            NavigationLink { SettingsView() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 21))
                    .foregroundStyle(Color(.ink))
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Settings"))
        }
        .padding(.horizontal, Theme.gutter)
    }

    private func week(of items: [FeedItem]) -> WeekSummary {
        WeekSummary(
            workouts: items.filter(\.status.isInCalendar).map { ($0.date, workouts[$0.id]?.duration) },
            now: .now,
            calendar: .current
        )
    }

    private func days(of items: [FeedItem]) -> [Date] {
        var days: [Date] = []
        for item in items {
            let day = Calendar.current.startOfDay(for: item.date)
            if days.last != day { days.append(day) }
        }
        return days
    }

    private func dayTitle(_ day: Date) -> Text {
        if Calendar.current.isDateInToday(day) { return Text("Today") }
        if Calendar.current.isDateInYesterday(day) { return Text("Yesterday") }
        // Within the past week, the weekday alone says which day it was.
        if let week = Calendar.current.date(byAdding: .day, value: -7, to: .now), day > week {
            return Text(day, format: .dateTime.weekday(.wide))
        }
        return Text(day, format: .dateTime.weekday(.wide).day().month())
    }

    private func loadWorkouts() async {
        // Without Health access, rows show without stats.
        let recent = (try? await coordinator.health.recentWorkouts(limit: 100)) ?? []
        workouts = Dictionary(recent.map { ($0.id, $0) }) { first, _ in first }
    }
}

/// Defers event removal until the undo period ends or the app leaves the foreground.
@Observable
final class PendingRemoval {
    private(set) var entry: ActivityLogEntry?
    /// Entries kept out of the feed: the pending one, and any still being removed.
    private(set) var hiddenIDs: Set<UUID> = []
    var failed = false
    private(set) var refusedForEdit = false
    private var timer: Task<Void, Never>?
    static let delay: Duration = .seconds(4)

    func start(_ entry: ActivityLogEntry, coordinator: SyncCoordinator) {
        commitNow(coordinator: coordinator)
        self.entry = entry
        hiddenIDs.insert(entry.id)
        timer = Task {
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            commitNow(coordinator: coordinator)
        }
    }

    func cancel() {
        if let entry { hiddenIDs.remove(entry.id) }
        stopTimer()
    }

    func commitNow(coordinator: SyncCoordinator) {
        guard let entry else { return }
        stopTimer()
        Task {
            defer { hiddenIDs.remove(entry.id) }
            do {
                try await coordinator.undo(entry)
            } catch {
                refusedForEdit = error as? UndoError == .eventEditedByUser
                failed = true
                // Undo can release a user-edited event before throwing.
                await coordinator.refreshActivityLog()
            }
        }
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
        entry = nil
    }
}

/// A removal confirmation with an undo action.
private struct UndoToast: View {
    let name: String
    let undo: () -> Void

    var body: some View {
        HStack {
            Text("Removed “\(name)”")
                .lineLimit(1)
                .foregroundStyle(.white)
            Spacer()
            Button("Undo", action: undo)
                .fontWeight(.bold)
                .foregroundStyle(Color(.toastAction))
                .frame(minHeight: 44)
        }
        .font(.subheadline)
        .padding(.horizontal, 20)
        .frame(minHeight: 54)
        .background(Color(.toast), in: .capsule)
    }
}

/// What Home shows before the first workout.
private struct EmptyFeed: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("No workouts yet")
                .font(.title2.bold())
                .foregroundStyle(Color(.ink))
            Text("Finish one and it shows up here and in your calendar.")
                .foregroundStyle(Color(.inkSecondary))
            // Health never tells the app whether it may read workouts.
            Text("Missing some? Check Health → your profile → Apps → Gainkeep.")
                .font(.footnote)
                .foregroundStyle(Color(.inkTertiary))
                .padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
