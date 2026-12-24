import AppKit
import cmark_gfm

/// Renders blocks: paragraphs, headings, code, quotes, lists, tables and
/// agent tag boxes. Each kind has one method, and the file for lists and the
/// file for tables extend this one.
struct BlockRenderer {

    let theme: Theme
    let layout: ParsedMarkdown.SourceLayout

    var inline: InlineRenderer { InlineRenderer(theme: theme) }

    // MARK: - Sibling blocks

    /// Renders blocks that carry their place in the source: the document's
    /// own, and those inside an agent tag box. An agent tag pair among them
    /// becomes one box. `didRender` is called after each block, and rendering
    /// stops when it returns false.
    func renderTopLevel(
        _ blocks: ArraySlice<CMarkNode>,
        into result: NSMutableAttributedString,
        didRender: () -> Bool = { true }
    ) {
        var previous: BlockKind?
        var index = blocks.startIndex
        while index < blocks.endIndex {
            let block = blocks[index]
            if let pair = layout.tagPairs[block.startLine],
               let closing = closingIndex(of: pair, after: index, in: blocks) {
                renderTagBox(pair, contents: blocks[(index + 1)..<closing], into: result)
                // Spaced from what follows the way a quote is.
                previous = .quote
                index = closing + 1
            } else {
                let start = result.length
                previous = renderSpaced(block, after: previous, into: result)
                if result.length > start,
                   let source = BlockSplitter.blockIndex(forLine: block.startLine, startLines: layout.startLines) {
                    result.addAttribute(
                        .sourceBlockIndex, value: source,
                        range: NSRange(location: start, length: result.length - start)
                    )
                }
                index += 1
            }
            guard didRender() else { return }
        }
    }

    /// Renders the blocks inside another block.
    func renderChildren(of node: CMarkNode, into result: NSMutableAttributedString) {
        var previous: BlockKind?
        for child in node.children { previous = renderSpaced(child, after: previous, into: result) }
    }

    /// Renders one block with the gap its neighbour above calls for, and
    /// returns what the next block should space itself from.
    private func renderSpaced(
        _ block: CMarkNode,
        after previous: BlockKind?,
        into result: NSMutableAttributedString
    ) -> BlockKind {
        let start = result.length
        let kind = BlockKind(block)
        render(block, into: result)
        result.setSpacingBefore(kind.spacing(after: previous) * theme.baseFontSize, forBlockAt: start)
        return kind
    }

    func render(_ node: CMarkNode, into result: NSMutableAttributedString) {
        switch BlockKind(node) {
        case .paragraph:
            inline.render(node.children, style: .body(theme), into: result)
            result.endBlock()
        case .heading:
            renderHeading(node, into: result)
        case .code:
            renderCode(node, into: result)
        case .quote:
            renderQuote(node, into: result)
        case .list:
            renderList(node, depth: 1, into: result)
        case .table:
            renderTable(node, into: result)
        case .rule:
            renderRule(into: result)
        case .html:
            var attributes = theme.bodyAttributes
            attributes[.foregroundColor] = NSColor.secondaryLabelColor
            result.append(NSAttributedString(string: node.literal, attributes: attributes))
        }
    }

    // MARK: - Headings and rules

    private func renderHeading(_ node: CMarkNode, into result: NSMutableAttributedString) {
        let level = Int(cmark_node_get_heading_level(node))
        let start = result.length
        inline.render(node.children, style: .heading(level, theme), into: result)
        result.addAttribute(
            .accessibilityHeadingLevel, value: level,
            range: NSRange(location: start, length: result.length - start)
        )
        result.endBlock()
    }

    /// A line along the bottom of an empty paragraph as wide as the column.
    /// Drawn characters would wrap in a narrow column, and VoiceOver would
    /// read each one.
    private func renderRule(into result: NSMutableAttributedString) {
        let line = NSTextBlock()
        line.setValue(100, type: .percentageValueType, for: .width)
        line.setBorderColor(theme.tableBorderColor, for: .maxY)
        line.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
        let style = NSMutableParagraphStyle()
        style.textBlocks = [line]

        var attributes = theme.bodyAttributes
        // Half height, so the rule sits midway between the lines around it.
        attributes[.font] = theme.font(size: theme.baseFontSize * 0.5, weight: .regular)
        attributes[.paragraphStyle] = style
        result.append(NSAttributedString(string: "\u{200B}\n", attributes: attributes))
        result.endBlock()
    }

    // MARK: - Code

    private func renderCode(_ node: CMarkNode, into result: NSMutableAttributedString) {
        // Newlines at the edges would show as blank rows inside the box.
        let code = node.literal.trimmingCharacters(in: .newlines)
        let language = cmark_node_get_fence_info(node).map { String(cString: $0) } ?? ""

        if CodeBlock.isMermaid(language) {
            // The view draws the diagram: it knows the display's scale.
            result.append(DeferredAttachment(kind: .diagram, source: code).placeholder())
        } else {
            result.append(CodeBlock.render(code: code, language: language, theme: theme))
        }
        result.endBlock()
    }

    // MARK: - Quotes and alerts

    private func renderQuote(_ node: CMarkNode, into result: NSMutableAttributedString) {
        let quote = NSMutableAttributedString()
        renderChildren(of: node, into: quote)
        guard quote.length > 0 else { return }
        // The box ends with its last line. The blank line after it is outside.
        quote.trimTrailingBlankLines()
        defer { result.endBlock() }

        if let type = AdmonitionType(quote: node) {
            renderAlert(type, contents: quote, into: result)
            return
        }
        // One text block for all its paragraphs, so the bar is unbroken.
        let bar = NSTextBlock.bar(theme.blockquoteBarColor)
        quote.addAttribute(.foregroundColor, value: theme.blockquoteColor, range: quote.fullRange)
        quote.wrapParagraphs(in: quote.fullRange, with: bar)
        result.append(quote)
    }

    private func renderAlert(
        _ type: AdmonitionType,
        contents: NSMutableAttributedString,
        into result: NSMutableAttributedString
    ) {
        // The marker, and the space or line break after it.
        var markerLength = (type.marker as NSString).length
        if contents.length > markerLength,
           [" ", "\n"].contains((contents.string as NSString).substring(with: NSRange(location: markerLength, length: 1))) {
            markerLength += 1
        }
        contents.deleteCharacters(in: NSRange(location: 0, length: markerLength))
        contents.insert(NSAttributedString(string: "\(type.icon) \(type.title)\n", attributes: [
            .font: theme.font(size: theme.baseFontSize, weight: .semibold),
            .foregroundColor: theme.admonitionColor(type: type),
        ]), at: 0)

        let box = NSTextBlock.bar(theme.admonitionColor(type: type))
        box.backgroundColor = theme.admonitionBackgroundColor(type: type)
        box.setPadding(horizontal: 12, vertical: 8)
        contents.wrapParagraphs(in: contents.fullRange, with: box)
        result.append(contents)
    }

    // MARK: - Agent tag boxes

    /// Where the block for the pair's closing tag is, or nil when something
    /// that runs past blank lines has swallowed it, such as an HTML comment
    /// left open. The opening tag then renders as the text it is.
    private func closingIndex(
        of pair: AgentTags.Pair,
        after index: Int,
        in blocks: ArraySlice<CMarkNode>
    ) -> Int? {
        let line = layout.startLines[pair.close]
        return blocks[(index + 1)...].firstIndex { $0.startLine >= line }
            .flatMap { blocks[$0].startLine == line ? $0 : nil }
    }

    /// The tag's name as a label, then the blocks between the tags. Most
    /// boxes are a neutral outline, because tag names are open-ended and none
    /// means more than another. Reasoning (`<thinking>` and its kin) is not
    /// what the agent hands over, so it sits back on a grey fill in muted text.
    private func renderTagBox(
        _ pair: AgentTags.Pair,
        contents: ArraySlice<CMarkNode>,
        into result: NSMutableAttributedString
    ) {
        let start = result.length
        let labelStyle = NSMutableParagraphStyle()
        labelStyle.lineSpacing = theme.baseFontSize * 0.35
        labelStyle.paragraphSpacing = theme.baseFontSize * 0.35
        result.append(NSAttributedString(string: pair.name + "\n", attributes: [
            .font: theme.font(size: theme.codeFontSize, weight: .semibold),
            .foregroundColor: theme.textColor,
            .paragraphStyle: labelStyle,
            .sourceBlockIndex: pair.open,
        ]))
        renderTopLevel(contents, into: result)

        // The box ends with its last line. The blank line after it is the
        // gap to the next block and stays outside.
        let blankLines = max(0, result.trailingNewlineCount - 1)
        let box = NSRange(location: start, length: result.length - blankLines - start)

        let block = NSTextBlock()
        if AgentTags.isReasoning(pair.name) {
            block.backgroundColor = theme.codeBackgroundColor
            result.addAttribute(.foregroundColor, value: MutedText.color(
                text: theme.textColor, fill: theme.codeBackgroundColor, page: theme.backgroundColor
            ), range: box)
        } else {
            // No fill, so a code block or table inside keeps its own.
            block.setBorderColor(theme.blockquoteBarColor)
            block.setWidth(1, type: .absoluteValueType, for: .border)
            block.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
        }
        block.setPadding(horizontal: 12, vertical: 8)
        block.setValue(100, type: .percentageValueType, for: .width)
        result.wrapParagraphs(in: box, with: block)
        result.endBlock()
    }
}

// MARK: - Block kinds

/// The kinds of block mrkd tells apart, and the gap between two of them.
enum BlockKind {
    case paragraph, heading, code, quote, list, table, rule, html

    init(_ node: CMarkNode) {
        switch node.type {
        case CMARK_NODE_HEADING: self = .heading
        case CMARK_NODE_CODE_BLOCK: self = .code
        case CMARK_NODE_BLOCK_QUOTE: self = .quote
        case CMARK_NODE_LIST: self = .list
        case CMARK_NODE_THEMATIC_BREAK: self = .rule
        case CMARK_NODE_HTML_BLOCK: self = .html
        default: self = node.typeName == "table" ? .table : .paragraph
        }
    }

    /// Extra space above this block, in multiples of the font size.
    ///
    /// Headings bring their own. Code has none: the line spacing around it
    /// and its padding are enough.
    func spacing(after previous: BlockKind?) -> CGFloat {
        switch (previous, self) {
        case (nil, _), (_, .heading), (_, .code): return 0
        case (.paragraph, .paragraph): return 0.4
        case (.paragraph, .quote), (.paragraph, .table): return 0.8
        case (.code, _), (.quote, _), (.list, _): return 0.8
        default: return 0
        }
    }
}

// MARK: - Alerts

private extension AdmonitionType {

    /// The alert a quote opens with, as GitHub writes them: `> [!NOTE]`.
    init?(quote: CMarkNode) {
        guard let paragraph = cmark_node_first_child(quote), paragraph.type == CMARK_NODE_PARAGRAPH,
              let text = cmark_node_first_child(paragraph), text.type == CMARK_NODE_TEXT,
              let type = Self.allCases.first(where: { text.literal.hasPrefix($0.marker) })
        else { return nil }
        self = type
    }

    var marker: String { "[!\(rawValue.uppercased())]" }
    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .note: return "\u{270F}"
        case .tip: return "\u{1F4A1}"
        case .important: return "\u{2757}"
        case .warning: return "\u{26A0}\u{FE0F}"
        case .caution: return "\u{1F6D1}"
        }
    }
}
