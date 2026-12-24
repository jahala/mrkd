import AppKit

/// The few edits the block renderers make to text they have built.
extension NSMutableAttributedString {

    var fullRange: NSRange { NSRange(location: 0, length: length) }

    var trailingNewlineCount: Int {
        let text = mutableString
        var count = 0
        while count < length, text.character(at: length - 1 - count) == 0x0A { count += 1 }
        return count
    }

    /// Ends the current block with one blank line. Does nothing at the start
    /// of the document.
    func endBlock() {
        guard length > 0 else { return }
        let missing = 2 - trailingNewlineCount
        if missing > 0 { append(NSAttributedString(string: String(repeating: "\n", count: missing))) }
    }

    func trimTrailingBlankLines() {
        let extra = trailingNewlineCount - 1
        if extra > 0 { deleteCharacters(in: NSRange(location: length - extra, length: extra)) }
    }

    /// Puts space above the block that starts at `location`.
    ///
    /// Space before the first paragraph of a box would be drawn inside the
    /// box, so it goes below the line above instead. That line is never in a
    /// box of its own, because every block that draws one ends with a blank
    /// line outside it.
    func setSpacingBefore(_ spacing: CGFloat, forBlockAt location: Int) {
        guard spacing > 0, location < length else { return }
        let first = attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle
        let isBox = !(first?.textBlocks ?? []).isEmpty
        guard !isBox || location > 0 else { return }

        let paragraph = mutableString.paragraphRange(for: NSRange(location: isBox ? location - 1 : location, length: 0))
        let existing = attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle
        let style = (existing ?? .default).mutableCopy() as! NSMutableParagraphStyle
        if isBox { style.paragraphSpacing += spacing } else { style.paragraphSpacingBefore = spacing }
        addAttribute(.paragraphStyle, value: style, range: paragraph)
    }

    /// Puts every paragraph in `range` inside `block`, keeping the rest of
    /// its formatting. The block goes outermost, so anything nested inside
    /// keeps its own border within this one.
    func wrapParagraphs(in range: NSRange, with block: NSTextBlock) {
        enumerateAttribute(.paragraphStyle, in: range) { value, subrange, _ in
            let existing = value as? NSParagraphStyle ?? .default
            let style = existing.mutableCopy() as! NSMutableParagraphStyle
            style.textBlocks = [block] + existing.textBlocks
            addAttribute(.paragraphStyle, value: style, range: subrange)
        }
    }

    /// Puts all of this text inside the blocks that `style` is inside.
    func nest(in style: NSParagraphStyle?) {
        for block in (style?.textBlocks ?? []).reversed() { wrapParagraphs(in: fullRange, with: block) }
    }
}

extension NSTextBlock {

    /// A full-width block with a bar down its left edge.
    static func bar(_ color: NSColor) -> NSTextBlock {
        let block = NSTextBlock()
        block.setBorderColor(color, for: .minX)
        block.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
        block.setWidth(12, type: .absoluteValueType, for: .padding, edge: .minX)
        block.setValue(100, type: .percentageValueType, for: .width)
        return block
    }

    func setPadding(horizontal: CGFloat, vertical: CGFloat) {
        for edge in [NSRectEdge.minX, .maxX] {
            setWidth(horizontal, type: .absoluteValueType, for: .padding, edge: edge)
        }
        for edge in [NSRectEdge.minY, .maxY] {
            setWidth(vertical, type: .absoluteValueType, for: .padding, edge: edge)
        }
    }
}
