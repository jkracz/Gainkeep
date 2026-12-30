import SwiftUI
import SyncCore

/// Shows what the user gets, before anything asks for permission.
struct WelcomeStep: View {
    @Environment(SetupModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LogoHeader()
                ExampleDay()
                    .padding(.top, 48)
                Text("Your workouts, on your calendar.")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color(.ink))
                    .padding(.top, 64)
                Text("Apple Health workouts, added to a calendar you choose. No account needed.")
                    .foregroundStyle(Color(.inkSecondary))
                    .padding(.top, 10)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.canvas))
        .toolbarVisibility(.hidden, for: .navigationBar)
        .safeAreaBar(edge: .bottom) {
            Button("Get started") { model.showStep(after: .welcome) }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 8)
        }
    }
}

/// A morning in a calendar with two workouts in it, the first just added.
private struct ExampleDay: View {
    private static let hours = 6...11
    private static let hourHeight: CGFloat = 52
    /// Where events start, past the hour labels.
    private static let eventInset: CGFloat = 46

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Self.hours, id: \.self) { hour in
                HStack(spacing: 8) {
                    Text(date(hour, 0), format: .dateTime.hour())
                        .font(.system(size: 11))
                        .foregroundStyle(Color(.inkTertiary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: Self.eventInset - 8, alignment: .leading)
                    Hairline()
                }
                .frame(height: 14)
                .offset(y: position(hour, 0) - 7)
            }
            event("Upper Body", from: (9, 45), to: (10, 55)) { EmptyView() }
            event("Morning Run · 10.2 km", from: (6, 30), to: (7, 40)) {
                AddedPill().offset(x: -12, y: 18)
            }
        }
        .frame(height: position(Self.hours.upperBound, 0) + 7, alignment: .top)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }

    private func event(
        _ title: LocalizedStringResource, from start: (Int, Int), to end: (Int, Int), @ViewBuilder badge: () -> some View
    ) -> some View {
        let top = position(start.0, start.1)
        return EventBlock(
            title: String(localized: title), start: date(start.0, start.1), end: date(end.0, end.1),
            color: Color(.exampleCalendar)
        ) {
            Spacer(minLength: 0)
        }
        .frame(height: position(end.0, end.1) - top)
        // The block is see-through, so keep the hour lines from showing under its text.
        .background(Color(.canvas), in: .rect(cornerRadius: 10))
        .overlay(alignment: .bottomTrailing, content: badge)
        .padding(.leading, Self.eventInset)
        .offset(y: top)
    }

    private func position(_ hour: Int, _ minute: Int) -> CGFloat {
        (CGFloat(hour - Self.hours.lowerBound) + CGFloat(minute) / 60) * Self.hourHeight
    }

    private func date(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: hour, minute: minute)) ?? .now
    }
}

private struct AddedPill: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Color(.volt))
                .frame(width: 20, height: 20)
                .background(Color(.onVolt), in: .circle)
            Text("Added from Health")
                .font(.footnote.bold())
                .foregroundStyle(Color(.onVolt))
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 34)
        .background(Color(.volt), in: .capsule)
    }
}
