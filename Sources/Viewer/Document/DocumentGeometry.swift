import AppKit

/// Where things are in the laid-out document, and where the reader is in it.
/// All positions are in the text view's coordinates.
///
/// Layout is non-contiguous: the position of text that has not been laid out
/// yet is an estimate, good enough for telling which heading is nearest. To
/// scroll somewhere, use `exactTop(of:)`, or call `layOut(through:)` first.
@MainActor
struct DocumentGeometry {

    let textView: NSTextView
    let scrollView: NSScrollView

    // MARK: - The viewport

    var viewportTop: CGFloat { scrollView.contentView.bounds.minY }
    var viewportHeight: CGFloat { scrollView.contentView.bounds.height }
    /// The furthest down the document scrolls.
    var maxScroll: CGFloat { max(0, textView.frame.height - viewportHeight) }

    func scroll(to y: CGFloat) {
        layOut(downTo: y + viewportHeight)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: max(0, y)))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    // MARK: - The text

    /// How wide an image can be without leaving the column.
    var lineWidth: CGFloat {
        guard let container = textView.textContainer else { return 0 }
        return container.size.width - 2 * container.lineFragmentPadding
    }

    func layOut(through location: Int) {
        textView.layoutManager?.ensureLayout(forCharacterRange: NSRange(location: 0, length: location))
    }

    /// The text view is only as tall as the text laid out so far, and it
    /// cannot be scrolled past its own end.
    private func layOut(downTo y: CGFloat) {
        guard let container = textView.textContainer else { return }
        let area = NSRect(x: 0, y: 0, width: container.size.width, height: max(0, y))
        textView.layoutManager?.ensureLayout(forBoundingRect: area, in: container)
    }

    func rect(of range: NSRange) -> NSRect {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return .zero }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        return layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
            .offsetBy(dx: 0, dy: textView.textContainerInset.height)
    }

    func top(of entry: TOCEntry) -> CGFloat {
        rect(of: NSRange(location: entry.location, length: 1)).minY
    }

    /// Lays out everything above the heading, which takes a moment in a long
    /// document.
    func exactTop(of entry: TOCEntry) -> CGFloat {
        layOut(through: entry.location + 1)
        return top(of: entry)
    }
}
