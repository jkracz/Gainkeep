import SwiftUI
import SyncCore
import UIKit

/// Screens start with space, then a thin divider, then at most one tinted block. See `design.md`.
nonisolated enum Theme {
    /// The space between a screen's edge and its content.
    static let gutter: CGFloat = 20

    /// Titles in navigation bars use the app's ink rather than black and white.
    @MainActor static func styleNavigationBars() {
        let ink = UIColor(resource: .ink)
        UINavigationBar.appearance().titleTextAttributes = [.foregroundColor: ink]
        UINavigationBar.appearance().largeTitleTextAttributes = [.foregroundColor: ink]
    }
}

extension Color {
    nonisolated init(_ calendarColor: CalendarColor) {
        self.init(red: calendarColor.red, green: calendarColor.green, blue: calendarColor.blue)
    }
}

/// A full-width capsule button: the one bold thing on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color(.buttonLabel))
            .background(Color(.buttonFill), in: .capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

/// A primary capsule button sized for a row or a tinted block.
struct CompactPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .padding(.horizontal, 18)
            .frame(minHeight: 38)
            .foregroundStyle(Color(.buttonLabel))
            .background(Color(.buttonFill), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

/// Plain bold text, for the quieter choice beside a primary button.
struct PlainBoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .frame(minHeight: 44)
            .foregroundStyle(Color(.ink))
            .contentShape(.rect)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == CompactPrimaryButtonStyle {
    static var compactPrimary: CompactPrimaryButtonStyle { CompactPrimaryButtonStyle() }
}

extension ButtonStyle where Self == PlainBoldButtonStyle {
    static var plainBold: PlainBoldButtonStyle { PlainBoldButtonStyle() }
}

extension View {
    /// The tinted block. One on a screen is usually plenty.
    func card(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.card), in: .rect(cornerRadius: 20))
    }

    /// A list without cards: rows sit straight on the background, with hairlines between them.
    /// Rows also need `.quietRow()`.
    func quietList() -> some View {
        self
            // Unlike a plain list's, its headings scroll away with their rows.
            .listStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color(.canvas))
    }

    /// A row of a `quietList()`. Works on a whole section or group of rows.
    func quietRow() -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Color(.hairline))
            .listSectionSeparator(.hidden)
            .foregroundStyle(Color(.ink))
    }

    /// The small print under a list's section.
    func quietFootnote() -> some View {
        self
            .font(.footnote)
            .foregroundStyle(Color(.inkSecondary))
    }
}

/// A sentence-case section heading in quiet text.
struct SectionLabel: View {
    let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        text
            .font(.subheadline)
            .foregroundStyle(Color(.inkSecondary))
            .accessibilityAddTraits(.isHeader)
    }
}

extension Text {
    /// A heading over a list's section, set apart from the section above.
    func quietHeading() -> some View {
        SectionLabel(self).padding(.top, 20)
    }
}

/// The value at the end of a row.
struct QuietValue: View {
    let value: String

    init(_ value: String) {
        self.value = value
    }

    var body: some View {
        Text(verbatim: value).foregroundStyle(Color(.inkSecondary))
    }
}

/// A thin line between rows, optionally starting where the rows' text does.
struct Hairline: View {
    var inset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color(.hairline))
            .frame(height: 1)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}

/// A plain one-colour icon in a fixed column, so row titles line up.
struct RowIcon: View {
    let systemImage: String
    var color = Color(.inkSecondary)

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 22)
            .accessibilityHidden(true)
    }

    /// Where a row's title starts, for insetting dividers.
    static let titleInset: CGFloat = 36
}

/// The chevron at the end of a row that opens something.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(.chevron))
            .accessibilityHidden(true)
    }
}

/// A filled tick for something allowed or chosen.
struct AccentTick: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color(.onAccent))
            .frame(width: 22, height: 22)
            .background(Color(.accent), in: .circle)
    }
}

/// The round close button at the top of a sheet.
struct CloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(.inkSecondary))
                .frame(width: 32, height: 32)
                .background(Color(.fillSubtle), in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(-6)
        .accessibilityLabel(Text("Close"))
    }
}
