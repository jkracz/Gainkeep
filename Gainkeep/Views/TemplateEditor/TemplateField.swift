import SwiftUI
import SyncCore
import UIKit

/// Edits part of an event template, showing its placeholders as pills that are typed
/// around and deleted whole.
struct TemplateField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let label: String
    /// A title is one line: Return ends editing instead of adding a line.
    var isSingleLine = false
    /// Lets the placeholder chips insert at the cursor.
    let inserter: Inserter

    /// Inserts placeholders into the field it's given to.
    final class Inserter {
        fileprivate weak var view: PillTextView?

        /// Replaces the selection with the placeholder, or adds it where the cursor last was.
        func insert(_ placeholder: TemplatePlaceholder) {
            guard let view else { return }
            view.insertText(placeholder.token)
        }
    }

    func makeUIView(context: Context) -> PillTextView {
        let view = PillTextView()
        view.delegate = context.coordinator
        view.accessibilityLabel = label
        view.returnKeyType = isSingleLine ? .done : .default
        view.show(text)
        inserter.view = view
        return view
    }

    func updateUIView(_ view: PillTextView, context: Context) {
        context.coordinator.field = self
        inserter.view = view
        if view.template != text { view.show(text) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PillTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(field: self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var field: TemplateField

        init(field: TemplateField) {
            self.field = field
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard field.isSingleLine, text.contains(where: \.isNewline) else { return true }
            if text.allSatisfy(\.isNewline) {
                textView.resignFirstResponder()
            } else {
                textView.insertText(text.split(whereSeparator: \.isNewline).joined(separator: " "))
            }
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let view = textView as? PillTextView else { return }
            view.turnTokensIntoPills()
            field.text = view.template
        }

        func textViewDidBeginEditing(_ textView: UITextView) { field.isFocused = true }
        func textViewDidEndEditing(_ textView: UITextView) { field.isFocused = false }
    }
}

/// A growing text view that shows template placeholders as pills.
final class PillTextView: UITextView {
    init() {
        super.init(frame: .zero, textContainer: nil)
        backgroundColor = .clear
        isScrollEnabled = false
        textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 10, right: 0)
        textContainer.lineFragmentPadding = 0
        smartQuotesType = .no
        tintColor = UIColor(resource: .accent)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Pills are images, so they're drawn again when the text size or appearance changes.
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]) { (view: PillTextView, _: UITraitCollection) in
            view.show(view.template)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not made from a storyboard") }

    /// The template being edited, with pills written as their `{tokens}`.
    var template: String { template(in: NSRange(location: 0, length: attributedText.length)) }

    private func template(in range: NSRange) -> String {
        var template = ""
        attributedText.enumerateAttribute(.attachment, in: range) { value, range, _ in
            if let pill = value as? PillAttachment {
                // Neighbouring pills are separate attachments, so each run is one pill.
                template += pill.placeholder.token
            } else {
                template += attributedText.attributedSubstring(from: range).string
            }
        }
        return template
    }

    /// Shows a template, keeping the cursor where it was if it still fits.
    func show(_ template: String) {
        let selection = selectedRange
        attributedText = rendered(TemplateText.pieces(of: template))
        typingAttributes = textAttributes
        let end = attributedText.length
        selectedRange = isFirstResponder ? NSRange(location: min(selection.location, end), length: 0) : NSRange(location: end, length: 0)
    }

    /// Replaces any token that was typed, pasted or inserted with its pill.
    func turnTokensIntoPills() {
        let hasTokens = TemplateText.pieces(of: attributedText.string).contains {
            if case .placeholder = $0 { true } else { false }
        }
        guard hasTokens, markedTextRange == nil else { return }
        let cursor = template(in: NSRange(location: 0, length: selectedRange.location)).utf16.count
        let pieces = TemplateText.pieces(of: template)
        attributedText = rendered(pieces)
        typingAttributes = textAttributes
        selectedRange = NSRange(location: TemplateText.editorOffset(forTemplateOffset: cursor, in: pieces), length: 0)
    }

    // Copies tokens rather than pictures of them, so they survive a paste.
    override func copy(_ sender: Any?) {
        UIPasteboard.general.string = template(in: selectedRange)
    }

    override func cut(_ sender: Any?) {
        copy(sender)
        insertText("")
    }

    private var textAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 8
        return [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor(resource: .ink), .paragraphStyle: paragraph]
    }

    private func rendered(_ pieces: [TemplateText.Piece]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for piece in pieces {
            switch piece {
            case .text(let text): result.append(NSAttributedString(string: text))
            case .placeholder(let placeholder): result.append(NSAttributedString(attachment: PillAttachment(placeholder, traits: traitCollection)))
            }
        }
        result.addAttributes(textAttributes, range: NSRange(location: 0, length: result.length))
        return result
    }
}

/// A placeholder drawn as a tinted pill.
private final class PillAttachment: NSTextAttachment {
    let placeholder: TemplatePlaceholder

    init(_ placeholder: TemplatePlaceholder, traits: UITraitCollection) {
        self.placeholder = placeholder
        super.init(data: nil, ofType: nil)
        let name = String(localized: placeholder.displayName)
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        let font = UIFont.systemFont(ofSize: body.pointSize - 1, weight: .bold)
        let title = NSAttributedString(string: name, attributes: [
            .font: font, .foregroundColor: UIColor(resource: .accent).resolvedColor(with: traits),
        ])
        let textSize = title.size()
        let size = CGSize(width: ceil(textSize.width) + 14, height: ceil(textSize.height) + 4)
        let fill = UIColor(resource: .fill).resolvedColor(with: traits)
        image = UIGraphicsImageRenderer(size: size).image { _ in
            fill.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6).fill()
            title.draw(at: CGPoint(x: 7, y: 2))
        }
        bounds = CGRect(x: 0, y: font.descender - 2, width: size.width, height: size.height)
        accessibilityLabel = name
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not archived") }
}
