import SwiftUI
import SyncCore

/// An event as it looks in the user's calendar: a block in the calendar's own colour
/// holding the title and times.
struct EventBlock<Extra: View>: View {
    let title: String
    let start: Date
    let end: Date
    let color: Color
    @ViewBuilder let extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.subheadline.bold())
                .foregroundStyle(Color(.ink))
            Text(start..<max(start, end), format: .interval.hour().minute())
                .font(.footnote)
                .foregroundStyle(Color(.inkSecondary))
            extra
        }
        .eventBlock(color: color)
        .accessibilityElement(children: .combine)
    }
}

extension EventBlock where Extra == EmptyView {
    init(content: EventContent, color: Color) {
        self.init(title: content.title, start: content.start, end: content.end, color: color) { EmptyView() }
    }
}

extension View {
    /// The tinted background and edge bar Calendar gives an event.
    func eventBlock(color: Color) -> some View {
        self
            .padding(.vertical, 10)
            .padding(.leading, 17)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) {
                color.opacity(0.16)
                    .overlay(alignment: .leading) { color.frame(width: 5) }
            }
            .clipShape(.rect(cornerRadius: 10))
    }
}

/// An event's notes, lined up under its block's text.
struct EventNotes: View {
    let notes: String

    var body: some View {
        Text(verbatim: notes)
            .font(.subheadline)
            .lineSpacing(5)
            .foregroundStyle(Color(.ink))
            .padding(.leading, 17)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
