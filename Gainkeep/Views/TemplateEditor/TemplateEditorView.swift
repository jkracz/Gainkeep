import SwiftUI
import SyncCore

/// Edits what events say: a live preview, a starting point, and the title and notes
/// with placeholders to tap in.
struct TemplateEditorView: View {
    private enum Field {
        case title
        case notes
    }

    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var title = EventTemplate.default.title
    @State private var notes = EventTemplate.default.notes
    @State private var focusedField: Field?
    /// Chips insert into the field the user was last in, even after it loses focus.
    @State private var lastField = Field.title
    @State private var titleInserter = TemplateField.Inserter()
    @State private var notesInserter = TemplateField.Inserter()
    @State private var hasLoaded = false

    private var template: EventTemplate {
        EventTemplate(title: title, notes: notes)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                TemplatePreviewBlock(template: template)
                StarterPicker(selection: template) { starter in
                    title = starter.title
                    notes = starter.notes
                }
                field(.title, label: "Title", text: $title, inserter: titleInserter)
                VStack(alignment: .leading, spacing: 8) {
                    field(.notes, label: "Notes", text: $notes, inserter: notesInserter)
                    Text("Lines and title parts with a missing value are left out.")
                        .font(.footnote)
                        .foregroundStyle(Color(.inkSecondary))
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.canvas))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlaceholderTray(insert: insert)
        }
        .navigationTitle("Event template")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear(perform: load)
        .onChange(of: focusedField) { _, field in
            if let field { lastField = field }
        }
        // Saves a second after the last change, so iCloud isn't written on every keystroke.
        .task(id: template) {
            guard hasLoaded, template != coordinator.settings.template else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            save()
        }
        .onDisappear {
            save()
        }
    }

    private func field(_ field: Field, label: LocalizedStringResource, text: Binding<String>, inserter: TemplateField.Inserter) -> some View {
        let isFocused = focusedField == field
        return VStack(alignment: .leading, spacing: 2) {
            SectionLabel(Text(label))
            TemplateField(
                text: text,
                isFocused: Binding(get: { isFocused }, set: { focus in
                    if focus { focusedField = field } else if focusedField == field { focusedField = nil }
                }),
                label: String(localized: label),
                isSingleLine: field == .title,
                inserter: inserter
            )
            Rectangle()
                .fill(isFocused ? Color(.accent) : Color(.hairline))
                .frame(height: 2)
        }
    }

    private func load() {
        guard !hasLoaded else { return }
        title = coordinator.settings.template.title
        notes = coordinator.settings.template.notes
        hasLoaded = true
    }

    private func save() {
        let template = template
        guard hasLoaded, template != coordinator.settings.template else { return }
        coordinator.updateSettings { $0.template = template }
    }

    private func insert(_ placeholder: TemplatePlaceholder) {
        switch lastField {
        case .title: titleInserter.insert(placeholder)
        case .notes: notesInserter.insert(placeholder)
        }
    }
}

/// The ready-made templates side by side. None is selected once the user has made their own.
private struct StarterPicker: View {
    let selection: EventTemplate
    let choose: (EventTemplate) -> Void

    private var choices: [(name: LocalizedStringResource, template: EventTemplate)] {
        [("Default", .default)] + StarterTemplate.allCases.map { ($0.displayName, $0.template) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.template) { choice in
                let isSelected = choice.template == selection
                Button { choose(choice.template) } label: {
                    Text(choice.name)
                        .font(.subheadline.weight(isSelected ? .bold : .regular))
                        .foregroundStyle(isSelected ? Color(.ink) : Color(.inkSecondary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(isSelected ? Color(.segmentSelected) : .clear, in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color(.fillSubtle), in: .rect(cornerRadius: 11))
    }
}

/// The placeholders to tap in, above the keyboard or the bottom of the screen.
private struct PlaceholderTray: View {
    let insert: (TemplatePlaceholder) -> Void

    /// Two rows, so most placeholders are in sight without hiding the notes.
    private var rows: [[TemplatePlaceholder]] {
        let all = TemplatePlaceholder.allCases
        return [Array(all.prefix(all.count / 2)), Array(all.dropFirst(all.count / 2))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(Text("Tap to insert"))
                .padding(.horizontal, Theme.gutter)
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 8) {
                            ForEach(row, id: \.self) { placeholder in
                                Button { insert(placeholder) } label: {
                                    Text(placeholder.displayName)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(Color(.ink))
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 34)
                                        .overlay(Capsule().strokeBorder(Color(.outline), lineWidth: 1))
                                        .contentShape(.capsule)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color(.card)
                .clipShape(.rect(topLeadingRadius: 28, topTrailingRadius: 28))
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

extension StarterTemplate {
    var displayName: LocalizedStringResource {
        switch self {
        case .minimal: "Minimal"
        case .detailed: "Detailed"
        case .runner: "Runner"
        }
    }
}
