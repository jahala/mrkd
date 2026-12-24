import AppKit

/// Swaps each math placeholder in finished text for its formula.
///
/// Runs after the blocks are rendered, so nothing in between has to know math
/// exists, and a formula inherits what the text around it carries.
struct MathSubstitution {

    let theme: Theme

    func apply(_ spans: [MathSpan], to text: NSMutableAttributedString) {
        guard !spans.isEmpty else { return }
        // Back to front: a replacement moves everything after it.
        for placeholder in MathSpanScanner.placeholderRanges(in: text.string as NSString).reversed()
        where placeholder.index < spans.count {
            let span = spans[placeholder.index]
            let inherited = text.attributes(at: placeholder.range.location, effectiveRange: nil)
            let formula = run(for: span, inheriting: inherited)
            text.replaceCharacters(in: placeholder.range, with: formula)
            if span.isDisplay {
                centre(NSRange(location: placeholder.range.location, length: formula.length), in: text)
            }
        }
    }

    /// The formula's attachment, or its source when SwaTex cannot parse it: a
    /// gap would leave the author nothing to correct.
    private func run(
        for span: MathSpan,
        inheriting attributes: [NSAttributedString.Key: Any]
    ) -> NSAttributedString {
        guard let layout = MathRenderer.layout(
            latex: span.latex, isDisplay: span.isDisplay, fontSize: theme.bodyFontSize
        ) else {
            return NSAttributedString(string: span.literal, attributes: attributes)
        }
        // Sized now, so the line has its final height from the first frame.
        // The view fills in the pixels once it knows the display's scale.
        return DeferredAttachment(kind: span.isDisplay ? .displayMath : .inlineMath, source: span.latex)
            .placeholder(attributes, bounds: layout.attachmentBounds)
    }

    /// Centres a display formula that has its line to itself. In the middle
    /// of a sentence, centring would drag the prose along.
    private func centre(_ range: NSRange, in text: NSMutableAttributedString) {
        let string = text.string as NSString
        let paragraph = string.paragraphRange(for: range)
        let others = string.substring(with: paragraph)
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard others.isEmpty else { return }

        let existing = text.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle
        let style = (existing ?? .default).mutableCopy() as! NSMutableParagraphStyle
        style.alignment = .center
        text.addAttribute(.paragraphStyle, value: style, range: paragraph)
    }
}
