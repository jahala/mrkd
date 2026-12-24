import AppKit
import cmark_gfm

/// The look inherited by the text inside a block. Bold, italics, links and
/// code each add to what surrounds them, so they combine in any order.
struct TextStyle {
    /// The block's own attributes: body text, a heading, a table header.
    private let base: [NSAttributedString.Key: Any]
    private let size: CGFloat
    private let weight: NSFont.Weight
    private let isHeading: Bool
    var isItalic = false
    var isStrong = false
    var isStruck = false
    var link: String?

    static func body(_ theme: Theme) -> TextStyle {
        TextStyle(base: theme.bodyAttributes, size: theme.bodyFontSize, weight: .regular, isHeading: false)
    }

    static func heading(_ level: Int, _ theme: Theme) -> TextStyle {
        TextStyle(
            base: theme.headingAttributes(level: level),
            size: theme.headingFont(level: level).pointSize,
            weight: theme.headingWeight(level: level),
            isHeading: true
        )
    }

    static func tableHeader(_ theme: Theme) -> TextStyle {
        TextStyle(base: theme.bodyAttributes, size: theme.bodyFontSize, weight: .semibold, isHeading: false)
    }

    func attributes(_ theme: Theme) -> [NSAttributedString.Key: Any] {
        var attributes = base
        attributes[.font] = slanted(theme.font(size: size, weight: emphasizedWeight))
        addLink(to: &attributes, theme)
        return attributes
    }

    func codeAttributes(_ theme: Theme) -> [NSAttributedString.Key: Any] {
        var attributes = base.merging(theme.inlineCodeAttributes) { _, code in code }
        // Code is a point smaller than the text it sits in, at any size. It
        // starts from regular: a heading's code is told apart by its font.
        let codeSize = size - (theme.bodyFontSize - theme.codeFontSize)
        attributes[.font] = slanted(theme.codeFont(size: codeSize, weight: isStrong ? .bold : .regular))
        if isHeading { attributes[.foregroundColor] = base[.foregroundColor] }
        addLink(to: &attributes, theme)
        return attributes
    }

    /// Bold is a step heavier than the text around it, and so is a link in
    /// body text. Headings are heavy enough for a link as they are.
    private var emphasizedWeight: NSFont.Weight {
        var weight = weight
        if link != nil, !isHeading { weight = weight.oneStepHeavier }
        if isStrong { weight = weight.oneStepHeavier }
        return weight
    }

    private func slanted(_ font: NSFont) -> NSFont {
        isItalic ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
    }

    private func addLink(to attributes: inout [NSAttributedString.Key: Any], _ theme: Theme) {
        if isStruck { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        guard let link else { return }
        attributes[.link] = link
        attributes[.toolTip] = link
        attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        if !isHeading { attributes[.foregroundColor] = theme.linkColor }
    }
}

private extension NSFont.Weight {
    var oneStepHeavier: NSFont.Weight {
        if rawValue < NSFont.Weight.medium.rawValue { return .medium }
        return rawValue < NSFont.Weight.bold.rawValue ? .bold : .heavy
    }
}

/// Renders the text inside a block.
struct InlineRenderer {

    let theme: Theme

    func render(_ nodes: some Sequence<CMarkNode>, style: TextStyle, into result: NSMutableAttributedString) {
        for node in nodes { render(node, style: style, into: result) }
    }

    private func render(_ node: CMarkNode, style: TextStyle, into result: NSMutableAttributedString) {
        var inner = style
        switch node.type {
        case CMARK_NODE_TEXT, CMARK_NODE_HTML_INLINE:
            append(node.literal, style.attributes(theme), to: result)
            return
        case CMARK_NODE_SOFTBREAK:
            append(" ", style.attributes(theme), to: result)
            return
        case CMARK_NODE_LINEBREAK:
            append("\n", style.attributes(theme), to: result)
            return
        case CMARK_NODE_CODE:
            // Thin spaces keep the border clear of the words around it. They
            // carry no border colour, so none is drawn over them.
            let spacer = style.attributes(theme)
            append("\u{2009}", spacer, to: result)
            append(node.literal, style.codeAttributes(theme), to: result)
            append("\u{2009}", spacer, to: result)
            return
        case CMARK_NODE_IMAGE:
            renderImage(node, style: style, into: result)
            return
        case CMARK_NODE_EMPH:
            inner.isItalic = true
        case CMARK_NODE_STRONG:
            inner.isStrong = true
        case CMARK_NODE_LINK:
            inner.link = node.url
        default:
            if node.typeName == "strikethrough" { inner.isStruck = true }
        }
        render(node.children, style: inner, into: result)
    }

    private func renderImage(_ node: CMarkNode, style: TextStyle, into result: NSMutableAttributedString) {
        let description = [node.plainText, node.title, node.url].first { !$0.isEmpty } ?? ""
        let image = DeferredAttachment(kind: .image, source: node.url, description: description)
            .placeholder(style.attributes(theme))
        result.append(image)
        result.endBlock()
    }

    private func append(
        _ text: String,
        _ attributes: [NSAttributedString.Key: Any],
        to result: NSMutableAttributedString
    ) {
        result.append(NSAttributedString(string: text, attributes: attributes))
    }
}
