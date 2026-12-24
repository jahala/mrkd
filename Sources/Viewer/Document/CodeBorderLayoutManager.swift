import AppKit

/// Draws a thin rounded border around inline code, where a background colour
/// would only fill a rectangle.
final class CodeBorderLayoutManager: NSLayoutManager {

    /// A text view on mrkd's TextKit 1 stack. TextKit 2 fails to lay out
    /// NSTextBlock, which code blocks and tables use ("deferral block timed
    /// out"), and a plain NSTextView starts on TextKit 2. Every text view
    /// that shows rendered markdown is made here.
    static func makeTextView(containerTracksWidth: Bool) -> NSTextView {
        let textStorage = NSTextStorage()
        let layoutManager = CodeBorderLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer()
        textContainer.widthTracksTextView = containerTracksWidth
        layoutManager.addTextContainer(textContainer)
        return NSTextView(frame: .zero, textContainer: textContainer)
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let textStorage, let textContainer = textContainers.first else { return }

        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        textStorage.enumerateAttribute(.inlineCodeBorderColor, in: characters) { value, range, _ in
            guard let color = value as? NSColor else { return }
            color.setStroke()
            enumerateEnclosingRects(
                forGlyphRange: glyphRange(forCharacterRange: range, actualCharacterRange: nil),
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: textContainer
            ) { rect, _ in
                // Wider than the glyphs, so the border does not crowd them.
                // Thin spaces in the text keep it clear of the words beside.
                let border = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -3, dy: 1.5)
                NSBezierPath(roundedRect: border, xRadius: 2, yRadius: 2).stroke()
            }
        }
    }
}
