import AppKit

extension NSAttributedString.Key {
    /// Heading level (1–6), for VoiceOver's rotor and the contents sidebar.
    static let accessibilityHeadingLevel = NSAttributedString.Key("MrkdHeadingLevel")

    /// Border colour for inline code, drawn by `CodeBorderLayoutManager`.
    static let inlineCodeBorderColor = NSAttributedString.Key("MrkdInlineCodeBorder")

    /// Index of the `BlockSplitter` block a run of text came from. Lets the
    /// view mark the blocks a live reload changed without parsing again.
    static let sourceBlockIndex = NSAttributedString.Key("MrkdSourceBlockIndex")
}

/// Turns markdown into styled text.
enum MarkdownRenderer {

    /// A part of the document to hand over early, so a long one shows its
    /// first screen while the rest still renders.
    struct FirstScreen {
        let blockCount: Int
        let deliver: (NSAttributedString) -> Void
    }

    static func render(_ markdown: String, theme: Theme) -> NSAttributedString {
        // Only a cancelled render has no result, and this one never is.
        render(markdown, theme: theme, isCancelled: { false }) ?? NSAttributedString()
    }

    /// Renders the document, or returns nil as soon as `isCancelled` says the
    /// result is no longer wanted. `firstScreen` is delivered at most once,
    /// and only when the document is longer than it.
    static func render(
        _ markdown: String,
        theme: Theme,
        firstScreen: FirstScreen? = nil,
        isCancelled: () -> Bool
    ) -> NSAttributedString? {
        let document = ParsedMarkdown(markdown)
        let blocks = Array(document.root.children)
        let result = NSMutableAttributedString()

        var renderedCount = 0
        var wasCancelled = false
        BlockRenderer(theme: theme, layout: document.layout).renderTopLevel(blocks[...], into: result) {
            renderedCount += 1
            if let firstScreen, renderedCount == firstScreen.blockCount, renderedCount < blocks.count {
                let copy = NSMutableAttributedString(attributedString: result)
                finish(copy, math: document.math, theme: theme)
                firstScreen.deliver(copy)
            }
            wasCancelled = isCancelled()
            return !wasCancelled
        }
        guard !wasCancelled else { return nil }

        finish(result, math: document.math, theme: theme)
        return result
    }

    private static func finish(_ result: NSMutableAttributedString, math: [MathSpan], theme: Theme) {
        result.trimTrailingBlankLines()
        MathSubstitution(theme: theme).apply(math, to: result)
    }
}
