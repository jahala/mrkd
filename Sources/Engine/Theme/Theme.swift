import AppKit

/// Everything the renderer needs to style a document: a palette and the
/// reader's fonts. The attribute dictionaries are derived from those two.
struct Theme {
    let palette: ThemePalette
    let baseFontSize: CGFloat
    let fontFamily: String
    let codeFontFamily: String

    init(
        _ palette: ThemePalette,
        baseFontSize: CGFloat = 13,
        fontFamily: String = "SF Mono",
        codeFontFamily: String = "SF Mono"
    ) {
        self.palette = palette
        self.baseFontSize = baseFontSize
        self.fontFamily = fontFamily
        self.codeFontFamily = codeFontFamily
    }

    var name: String { palette.name }
    var isDark: Bool { palette.isDark }
    var bodyFontSize: CGFloat { baseFontSize }
    var codeFontSize: CGFloat { baseFontSize - 1 }

    // MARK: - Colours

    var backgroundColor: NSColor { palette.background }
    var textColor: NSColor { palette.text }
    var linkColor: NSColor { palette.link }
    /// Marks what is active: the current sidebar entry, a changed block.
    var accentColor: NSColor { headingColor(level: 1) }
    var codeBackgroundColor: NSColor { palette.codeBackground }
    var codeTextColor: NSColor { palette.codeText }
    var blockquoteColor: NSColor { palette.quote }
    var blockquoteBarColor: NSColor { palette.quoteBar }
    var tableHeaderBackgroundColor: NSColor { codeBackgroundColor.withAlphaComponent(0.5) }
    var tableRowAlternateBackgroundColor: NSColor { codeBackgroundColor.withAlphaComponent(0.25) }
    var tableBorderColor: NSColor { .separatorColor }

    var highlightrTheme: String {
        palette.syntaxTheme ?? (isDark ? "atom-one-dark" : "atom-one-light")
    }

    func headingColor(level: Int) -> NSColor {
        palette.headings.indices.contains(level - 1) ? palette.headings[level - 1] : textColor
    }

    func admonitionColor(type: AdmonitionType) -> NSColor {
        palette.admonitions[type] ?? textColor
    }

    func admonitionBackgroundColor(type: AdmonitionType) -> NSColor {
        admonitionColor(type: type).withAlphaComponent(0.08)
    }

    // MARK: - Fonts

    /// The body font at a size and weight. A family without that weight gives
    /// the nearest it has.
    func font(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        Self.font(family: fontFamily, size: size, weight: weight)
    }

    func codeFont(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        Self.font(family: codeFontFamily, size: size, weight: weight)
    }

    /// Asks by family rather than changing the weight of a font already
    /// found: for anything but the system's own fonts, macOS ignores that and
    /// returns the same font. A family that is not installed, which includes
    /// "SF Mono", becomes the system's monospaced font.
    private static func font(family: String, size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: family,
            .traits: [NSFontDescriptor.TraitKey.weight: weight],
        ])
        return NSFont(descriptor: descriptor, size: size) ?? .monospacedSystemFont(ofSize: size, weight: weight)
    }

    var bodyFont: NSFont { font(size: bodyFontSize, weight: .regular) }
    var codeFont: NSFont { codeFont(size: codeFontSize, weight: .regular) }

    func headingFont(level: Int) -> NSFont {
        let scales: [CGFloat] = [2.15, 1.69, 1.38, 1.15, 1.0, 0.92]
        let scale = scales.indices.contains(level - 1) ? scales[level - 1] : 1
        return font(size: baseFontSize * scale, weight: headingWeight(level: level))
    }

    func headingWeight(level: Int) -> NSFont.Weight { level <= 3 ? .semibold : .medium }

    // MARK: - Attributes

    var bodyAttributes: [NSAttributedString.Key: Any] {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = baseFontSize * 0.35
        paragraphStyle.paragraphSpacing = baseFontSize * 0.5
        return [
            .font: bodyFont,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle,
            .kern: baseFontSize * -0.007,
            .ligature: 1,
        ]
    }

    var inlineCodeAttributes: [NSAttributedString.Key: Any] {
        return [
            .font: codeFont,
            .foregroundColor: codeTextColor,
            .inlineCodeBorderColor: codeBackgroundColor,
            .kern: 0 as CGFloat,
            .ligature: 0,
        ]
    }

    /// Each call makes a new text block. Paragraphs that share a background
    /// must share one result, or each gets a box of its own.
    var codeBlockAttributes: [NSAttributedString.Key: Any] {
        let block = NSTextBlock()
        block.setValue(100, type: .percentageValueType, for: .width)
        block.backgroundColor = codeBackgroundColor
        block.setWidth(8, type: .absoluteValueType, for: .padding, edge: .minY)
        block.setWidth(8, type: .absoluteValueType, for: .padding, edge: .maxY)
        block.setWidth(16, type: .absoluteValueType, for: .padding, edge: .minX)
        block.setWidth(16, type: .absoluteValueType, for: .padding, edge: .maxX)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = codeFontSize * 0.2
        paragraphStyle.textBlocks = [block]
        return [
            .font: codeFont,
            .foregroundColor: codeTextColor,
            .paragraphStyle: paragraphStyle,
            .kern: 0 as CGFloat,
            .ligature: 0,
        ]
    }

    func headingAttributes(level: Int) -> [NSAttributedString.Key: Any] {
        let headingSize = headingFont(level: level).pointSize
        let paragraphStyle = NSMutableParagraphStyle()
        let topSpacing: CGFloat = level <= 2 ? 24 : level <= 4 ? 16 : 12
        paragraphStyle.paragraphSpacingBefore = topSpacing
        paragraphStyle.paragraphSpacing = 8
        // Proportional line height — larger headings need more leading
        paragraphStyle.lineSpacing = headingSize * 0.25

        // Per-level tracking: tighter for large headings, slightly loose for mid-sizes
        let tracking: [CGFloat] = [-0.3, 0.2, -0.3, -0.15, -0.15, -0.1]
        let kern = level >= 1 && level <= 6 ? tracking[level - 1] : 0

        return [
            .font: headingFont(level: level),
            .foregroundColor: headingColor(level: level),
            .paragraphStyle: paragraphStyle,
            .kern: kern,
            .ligature: 1,
        ]
    }
}
