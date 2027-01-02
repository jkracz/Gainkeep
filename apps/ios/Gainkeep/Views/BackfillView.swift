import SwiftUI
import SyncCore

/// Adds past workouts in a chosen range, after showing how many events that creates
/// and how many planned events it updates.
struct BackfillView: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @State private var from = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
    @State private var to = Date.now
    @State private var preview: SyncCoordinator.BackfillPreview?
    @State private var added: SyncCoordinator.BackfillCounts?
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                DatePicker("To", selection: $to, in: from...Date.now, displayedComponents: .date)
            } footer: {
                if #available(iOS 27, *) {
                    Text("If you let Gainkeep read only the past 30 days of Health data, older workouts can't be added.").quietFootnote()
                }
            }
            .quietRow()

            Section {
                if let preview, !preview.counts.hasWrites {
                    Text("Nothing new to add in these dates.")
                } else if let preview {
                    Text("This will create \(preview.counts.newEventCount) events.")
                    if preview.counts.plannedEventCount > 0 {
                        Text("This will update \(preview.counts.plannedEventCount) planned events.")
                        Button("Add workouts") {
                            Task { await commit(preview) }
                        }
                        .buttonStyle(.compactPrimary)
                        .disabled(isWorking)
                    } else {
                        Button("Add \(preview.counts.newEventCount) events") {
                            Task { await commit(preview) }
                        }
                        .buttonStyle(.compactPrimary)
                        .disabled(isWorking)
                    }
                } else {
                    Button("Preview") {
                        Task { await makePreview() }
                    }
                    .buttonStyle(.compactPrimary)
                    .disabled(isWorking)
                }
            } footer: {
                if let added {
                    Text("Added \(added.newEventCount) events.").quietFootnote()
                    if added.plannedEventCount > 0 {
                        Text("Updated \(added.plannedEventCount) planned events.").quietFootnote()
                    }
                } else {
                    Text("Workouts already in your calendar, and those your filters leave out, aren't added again.").quietFootnote()
                }
            }
            .quietRow()

            if let errorMessage {
                Section {
                    Text(verbatim: errorMessage)
                        .foregroundStyle(Color(.danger))
                }
                .quietRow()
            }
        }
        .quietList()
        .navigationTitle("Add past workouts")
        .onChange(of: from) { preview = nil }
        .onChange(of: to) { preview = nil }
    }

    /// From the start of the first day to the end of the last, or now if that's sooner.
    private var interval: DateInterval {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: from)
        let endOfLastDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        return DateInterval(start: start, end: max(start, min(endOfLastDay, .now)))
    }

    private func makePreview() async {
        isWorking = true
        defer { isWorking = false }
        do {
            preview = try await coordinator.previewBackfill(interval)
            added = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func commit(_ preview: SyncCoordinator.BackfillPreview) async {
        isWorking = true
        defer { isWorking = false }
        do {
            added = try await coordinator.backfill(preview.interval)
            self.preview = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
