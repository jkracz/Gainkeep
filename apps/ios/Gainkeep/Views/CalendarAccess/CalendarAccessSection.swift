import SwiftUI
import SyncCore

/// How much calendar access Gainkeep has, and what add-only access leaves out.
struct CalendarAccessSection: View {
    @Environment(SyncCoordinator.self) private var coordinator

    var body: some View {
        Section {
            LabeledContent("Calendar access") { QuietValue(accessName) }
            RequiresFullAccess {
                Label("Update events when Health replaces a workout", systemImage: "arrow.triangle.2.circlepath")
                Label("Remove events when you delete a workout in Health", systemImage: "trash")
            }
        } footer: {
            if coordinator.hasFullCalendarAccess {
                Text("Events you edit or delete yourself are left alone.").quietFootnote()
            } else {
                Text("With add-only access, Gainkeep adds events but can't see them, so it can't keep them in step with Health. With full access, it finds the events it already added, so none are added twice.").quietFootnote()
            }
        }
    }

    private var accessName: String {
        switch coordinator.calendarAccess {
        case .full: String(localized: "Full")
        case .addOnly: String(localized: "Add only")
        case .none: String(localized: "None")
        }
    }
}
