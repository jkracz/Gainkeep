import SyncCore
import Testing
@testable import Gainkeep

@Suite("Placeholders in the template editor")
struct TemplateTextTests {
    @Test("A template splits into its text and placeholders, and joins back unchanged")
    func splitsAndJoins() {
        let template = "{emoji} {type} · {distance}\nAvg: {avgHR}"

        let pieces = TemplateText.pieces(of: template)

        #expect(pieces == [
            .placeholder(.emoji), .text(" "), .placeholder(.type), .text(" · "), .placeholder(.distance),
            .text("\nAvg: "), .placeholder(.avgHR),
        ])
        #expect(pieces.map(\.source).joined() == template)
    }

    @Test("Braces that don't name a placeholder stay as text")
    func keepsUnknownBraces() {
        #expect(TemplateText.pieces(of: "{route} {pace") == [.text("{route} {pace")])
        #expect(TemplateText.pieces(of: "").isEmpty)
    }

    @Test("The cursor lands after a placeholder that was just typed or inserted", arguments: [
        ("Run{pace} · ", 9, 4),
        ("Run{pace} · ", 3, 3),
        ("Run{pace} · ", 11, 6),
        ("🏃{type}", 8, 3),
        ("{type}{pace}", 6, 1),
        ("Run{pace}", 5, 4),
    ])
    func placesCursor(template: String, offset: Int, expected: Int) {
        let pieces = TemplateText.pieces(of: template)

        #expect(TemplateText.editorOffset(forTemplateOffset: offset, in: pieces) == expected)
    }
}
