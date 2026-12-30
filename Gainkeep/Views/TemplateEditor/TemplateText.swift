import Foundation
import SyncCore

/// A template split into the text the user typed and its placeholders, so the editor can
/// show `{distance}` as one "Distance" pill.
nonisolated enum TemplateText {
    enum Piece: Equatable {
        case text(String)
        case placeholder(TemplatePlaceholder)

        /// The piece as it's stored in the template.
        var source: String {
            switch self {
            case .text(let text): text
            case .placeholder(let placeholder): placeholder.token
            }
        }

        /// How much room the piece takes in the editor, in UTF-16 units. A pill is one character.
        var editorLength: Int {
            switch self {
            case .text(let text): text.utf16.count
            case .placeholder: 1
            }
        }
    }

    /// Splits a template. Braces that don't name a placeholder stay as text.
    static func pieces(of template: String) -> [Piece] {
        var pieces: [Piece] = []
        var text = ""
        var rest = template[...]
        while let first = rest.first {
            if first == "{", let placeholder = TemplatePlaceholder.allCases.first(where: { rest.hasPrefix($0.token) }) {
                if !text.isEmpty { pieces.append(.text(text)) }
                text = ""
                pieces.append(.placeholder(placeholder))
                rest = rest.dropFirst(placeholder.token.count)
            } else {
                text.append(first)
                rest = rest.dropFirst()
            }
        }
        if !text.isEmpty { pieces.append(.text(text)) }
        return pieces
    }

    /// Where a cursor at `offset` in the template sits in the editor, both in UTF-16 units.
    /// A cursor inside a placeholder's name goes just after its pill.
    static func editorOffset(forTemplateOffset offset: Int, in pieces: [Piece]) -> Int {
        var source = 0, editor = 0
        for piece in pieces {
            let length = piece.source.utf16.count
            guard offset > source else { break }
            if offset < source + length, case .text = piece { return editor + offset - source }
            source += length
            editor += piece.editorLength
        }
        return editor
    }
}

extension TemplatePlaceholder {
    /// What the editor calls the placeholder.
    var displayName: LocalizedStringResource {
        switch self {
        case .emoji: "Emoji"
        case .type: "Type"
        case .distance: "Distance"
        case .duration: "Duration"
        case .pace: "Pace"
        case .speed: "Speed"
        case .avgHR: "Heart rate"
        case .maxHR: "Max HR"
        case .calories: "Energy"
        case .elevation: "Elevation"
        case .start: "Start time"
        case .end: "End time"
        case .date: "Date"
        case .source: "Source"
        }
    }
}
