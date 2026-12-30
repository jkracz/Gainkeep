import SwiftUI
import SyncCore

/// A workout's calendar event, history and available actions.
struct WorkoutSheet: View {
    /// Falls back to this snapshot if the workout leaves the activity log.
    let opened: FeedItem
    let workout: Workout?
    /// Defers removal through the feed's undo toast.
    let remove: (ActivityLogEntry) -> Void

    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var event: CalendarEvent?
    @State private var matching: ActivityLogEntry?
    @State private var confirming: ActivityLogEntry?
    @State private var undoFailed = false
    @State private var undoRefusedForEdit = false
    @State private var addFailed = false
    @State private var notAddedReason: SkipReason?

    private var item: FeedItem {
        FeedItem.items(from: coordinator.activityLog).first { $0.id == opened.id } ?? opened
    }
    private var entry: ActivityLogEntry { item.current }
    private var canAct: Bool { coordinator.hasFullCalendarAccess && !coordinator.isSyncing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if let event {
                    VStack(alignment: .leading, spacing: 14) {
                        EventBlock(content: event.content, color: coordinator.color(ofCalendar: event.calendarID))
                        if !event.content.readableNotes.isEmpty {
                            EventNotes(notes: event.content.readableNotes)
                                .textSelection(.enabled)
                        }
                    }
                }
                actions
                if item.history.count > 1 {
                    history
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 32)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.fraction(0.65), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.sheet))
        .task(id: EventSource(entryID: entry.id, hasFullAccess: coordinator.hasFullCalendarAccess)) { await loadEvent() }
        .sheet(item: $matching) { entry in
            MatchEventView(entry: entry)
        }
        .confirmationDialog(
            confirming?.undo.map { Text($0.confirmationTitle) } ?? Text(verbatim: ""),
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { entry in
            if let choices = entry.undo?.plannedEventChoices {
                ForEach(choices, id: \.self) { choice in
                    Button {
                        Task { await undo(entry, choice: choice) }
                    } label: {
                        Text(choice.confirmationButton)
                    }
                }
            } else if let kind = entry.undo {
                Button(role: kind == .removeCreatedEvent ? .destructive : nil) {
                    Task { await undo(entry) }
                } label: {
                    Text(kind.confirmationButton)
                }
            }
        } message: { entry in
            if let kind = entry.undo {
                Text(kind.confirmationMessage)
            }
        }
        .alert("Couldn't add the event", isPresented: $addFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            if let notAddedReason {
                Text(notAddedReason.logDescription)
            } else {
                Text("The workout may have changed in Health. Try again later.")
            }
        }
        .alert("Couldn't undo", isPresented: $undoFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            if undoRefusedForEdit {
                Text("You changed this event in your calendar, so it's yours now and Gainkeep won't delete it.")
            } else {
                Text("The event may have changed or been deleted. Check your calendar, then try again.")
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.name)
                    .font(.title.bold())
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Group {
                    outcome
                    // The event block already says when the workout was.
                    if event == nil { when }
                }
                .font(.subheadline)
                .foregroundStyle(Color(.inkSecondary))
            }
            Spacer()
            CloseButton()
        }
    }

    /// What Gainkeep did with the workout, and when.
    private var outcome: Text {
        let date = entry.date.relativeDayAndTime
        switch item.status {
        case .added:
            return Text("Added to \(coordinator.settings.destinationCalendar?.displayTitle ?? "") \(date)")
        case .matched:
            return Text("Matched your plan \(date)")
        case .updated, .removed, .yours, .needsReview, .skipped, .undone:
            return Text(entry.action.logDescription)
        }
    }

    private var when: Text {
        guard let workout else { return Text(item.date.relativeDayAndTime) }
        return Text("\(item.date.relativeDayAndTime) · \(workout.durationText) · \(workout.source.name)")
    }

    @ViewBuilder
    private var actions: some View {
        let rows = actionRows
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                ActionRow(action: row)
                    .disabled(row.needsAccess && !canAct)
                if row.id != rows.last?.id { Hairline(inset: RowIcon.titleInset) }
            }
            if entry.canUndo || entry.canMatchToEvent, !coordinator.hasFullCalendarAccess {
                FullAccessNotice()
                    .padding(.top, 12)
            } else if entry.canUndo, entry.undo == .removeCreatedEvent {
                Text("It won't be added again. You can undo this.")
                    .font(.footnote)
                    .foregroundStyle(Color(.inkSecondary))
                    .padding(.leading, RowIcon.titleInset)
            }
        }
    }

    private var actionRows: [SheetAction] {
        var rows: [SheetAction] = []
        if item.status.isInCalendar {
            rows.append(SheetAction(id: "open", title: "Open in Calendar", systemImage: "calendar", needsAccess: false) {
                if let url = URL(string: "calshow:\(Int(item.date.timeIntervalSinceReferenceDate))") { openURL(url) }
            })
        }
        if entry.canMatchToEvent {
            rows.append(SheetAction(id: "match", title: "Match to a planned event", systemImage: "link") { matching = entry })
        }
        if entry.canAddAsSeparateEvent {
            rows.append(SheetAction(id: "separate", title: "Add as a separate event", systemImage: "calendar.badge.plus") {
                Task { await addSeparateEvent() }
            })
        }
        if entry.canUndo, let kind = entry.undo {
            if kind == .removeCreatedEvent {
                rows.append(SheetAction(id: "remove", title: "Remove from calendar", systemImage: "trash", isDestructive: true) {
                    remove(entry)
                    dismiss()
                })
            } else {
                rows.append(SheetAction(id: "undo", title: kind.confirmationButton, systemImage: "arrow.uturn.backward") {
                    confirming = entry
                })
            }
        }
        return rows
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(Text("History"))
            ForEach(item.history) { entry in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.action.logDescription)
                            .font(.subheadline)
                            .foregroundStyle(Color(.ink))
                        Text(entry.date.relativeDayAndTime)
                            .font(.footnote)
                            .foregroundStyle(Color(.inkSecondary))
                    }
                    Spacer()
                    if entry.undoneAt != nil {
                        Text("Undone")
                            .font(.subheadline)
                            .foregroundStyle(Color(.inkSecondary))
                    } else if entry.id != item.current.id, entry.canUndo {
                        Button("Undo") { confirming = entry }
                            .font(.subheadline.bold())
                            .disabled(!canAct)
                    }
                }
            }
        }
    }

    /// Reloads the event when its entry or read access changes.
    private struct EventSource: Hashable {
        var entryID: UUID
        var hasFullAccess: Bool
    }

    private func loadEvent() async {
        guard coordinator.hasFullCalendarAccess, item.status.isInCalendar, let id = entry.eventID else {
            event = nil
            return
        }
        event = try? await coordinator.calendar.event(withID: id)
    }

    private func addSeparateEvent() async {
        do {
            try await coordinator.addSeparateEvent(for: entry)
            dismiss()
        } catch {
            if case ManualMatchError.notAdded(let reason) = error {
                notAddedReason = reason
            } else {
                notAddedReason = nil
            }
            addFailed = true
        }
    }

    private func undo(_ entry: ActivityLogEntry, choice: ActivityLogEntry.PlannedEventUndoChoice? = nil) async {
        do {
            try await coordinator.undo(entry, choice: choice)
            dismiss()
        } catch {
            undoRefusedForEdit = error as? UndoError == .eventEditedByUser
            undoFailed = true
            // Undo can release a user-edited event before throwing.
            await coordinator.refreshActivityLog()
        }
    }
}

/// Something the user can do with a workout from its sheet.
private struct SheetAction: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let systemImage: String
    var needsAccess = true
    var isDestructive = false
    let perform: () -> Void
}

/// A workout action with a plain icon.
private struct ActionRow: View {
    let action: SheetAction
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action.perform) {
            HStack(spacing: 14) {
                RowIcon(systemImage: action.systemImage, color: action.isDestructive ? Color(.danger) : Color(.inkSecondary))
                Text(action.title)
                    .foregroundStyle(action.isDestructive ? Color(.danger) : Color(.ink))
                Spacer()
                if !action.isDestructive { RowChevron() }
            }
            .frame(minHeight: 54)
            .contentShape(.rect)
            .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
    }
}
