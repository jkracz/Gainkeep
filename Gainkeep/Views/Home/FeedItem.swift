import Foundation
import SwiftUI
import SyncCore

/// A workout's current status and activity history in the home feed.
struct FeedItem: Identifiable, Hashable {
    /// Undoing a review choice or manual match reopens the earlier active entry.
    let current: ActivityLogEntry
    /// Every entry for the workout, newest first.
    let history: [ActivityLogEntry]

    var id: UUID { current.workoutID }

    var date: Date { current.workoutStart ?? current.date }

    var status: FeedStatus { FeedStatus(current) }

    static func items(from log: [ActivityLogEntry]) -> [FeedItem] {
        var order: [UUID] = []
        var byWorkout: [UUID: [ActivityLogEntry]] = [:]
        for entry in log.sorted(by: { $0.date > $1.date }) {
            if byWorkout[entry.workoutID] == nil { order.append(entry.workoutID) }
            byWorkout[entry.workoutID, default: []].append(entry)
        }
        return order.compactMap { id in
            guard let entries = byWorkout[id], let newest = entries.first else { return nil }
            let current = newest.reopensEarlierEntry ? entries.first { $0.undoneAt == nil } ?? newest : newest
            return FeedItem(current: current, history: entries)
        }
        .sorted { $0.date > $1.date }
    }
}

private extension ActivityLogEntry {
    var reopensEarlierEntry: Bool {
        guard undoneAt != nil else { return false }
        switch undo {
        case .returnToReview, .separateFromPlannedEvent: return true
        default: return false
        }
    }
}

/// A workout's status in the feed.
enum FeedStatus: Hashable {
    case added
    case matched
    case updated
    case removed
    case yours
    case needsReview
    case skipped
    case undone

    init(_ entry: ActivityLogEntry) {
        if entry.undoneAt != nil {
            // Show the calendar outcome when undoing an add.
            if case .create = entry.action { self = .removed } else { self = .undone }
            return
        }
        switch entry.action {
        case .create: self = .added
        case .adopt: self = .matched
        case .update, .relink, .removeWorkoutSection: self = .updated
        case .delete: self = .removed
        case .release: self = .yours
        case .holdForReview: self = entry.isAwaitingReview ? .needsReview : .added
        case .skip: self = .skipped
        }
    }

    var isInCalendar: Bool {
        switch self {
        case .added, .matched, .updated, .yours: true
        case .removed, .needsReview, .skipped, .undone: false
        }
    }

    /// What to add to the workout's row. Only for what's out of the ordinary: a workout
    /// that was simply added needs no label.
    var note: LocalizedStringResource? {
        switch self {
        case .added: nil
        case .matched: "matched your plan"
        case .updated: "updated"
        case .removed: "removed"
        case .yours: "yours now"
        case .needsReview: "needs an answer"
        case .skipped: "skipped"
        case .undone: "undone"
        }
    }
}

extension FeedItem {
    var name: String { current.workoutName }
}

extension ActivityLogEntry {
    /// The workout's name, or the plan's for a matched one. The event's own title can
    /// repeat stats and an emoji, which rows already leave to their detail line.
    var workoutName: String {
        switch action {
        case .adopt, .release, .removeWorkoutSection: return title
        default: break
        }
        guard let activityType, activityType != .other, WorkoutActivityType.known.contains(activityType) else {
            return title
        }
        return activityType.displayName
    }
}
