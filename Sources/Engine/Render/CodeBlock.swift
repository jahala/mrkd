import AppKit

/// A fenced code block, and the rule for which fences are diagrams.
enum CodeBlock {

    /// The language as a label, then the source, highlighted when the
    /// highlighter knows the language.
    static func render(code: String, language: String, theme: Theme) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let attributes = theme.codeBlockAttributes
        guard !language.isEmpty else {
            return NSAttributedString(string: code, attributes: attributes)
        }

        var label = attributes
        label[.foregroundColor] = theme.blockquoteColor
        label[.font] = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        result.append(NSAttributedString(string: language + "\n", attributes: label))

        if let highlighted = SyntaxHighlighter.shared.highlight(code, language: language, theme: theme) {
            let start = result.length
            result.append(highlighted)
            result.addAttribute(
                .paragraphStyle, value: attributes[.paragraphStyle] as Any,
                range: NSRange(location: start, length: result.length - start)
            )
        } else {
            result.append(NSAttributedString(string: code, attributes: attributes))
        }
        return result
    }

    /// A diagram that cannot be drawn, as the code block its author wrote. It
    /// stays inside the list or quote the diagram was in, and still counts as
    /// the same block of the source.
    static func diagramSource(
        _ source: String,
        theme: Theme,
        inheriting attributes: [NSAttributedString.Key: Any]
    ) -> NSAttributedString {
        let code = NSMutableAttributedString(
            attributedString: render(code: source, language: "mermaid", theme: theme)
        )
        code.nest(in: attributes[.paragraphStyle] as? NSParagraphStyle)
        if let block = attributes[.sourceBlockIndex] {
            code.addAttribute(.sourceBlockIndex, value: block, range: code.fullRange)
        }
        return code
    }

    /// True when the fence says `mermaid` and nothing else. A fence with
    /// extra words shows its source rather than a guess at what they mean.
    static func isMermaid(_ language: String) -> Bool {
        language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "mermaid"
    }
}
