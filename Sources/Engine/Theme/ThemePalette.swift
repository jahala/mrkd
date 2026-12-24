import AppKit

enum AdmonitionType: String, CaseIterable {
    case note, tip, important, warning, caution
}

/// A theme's colours, and nothing else. Built-in themes, imported themes and
/// the Increase Contrast variant are all values of this one type.
struct ThemePalette {
    let name: String
    let background: NSColor
    let text: NSColor
    let link: NSColor
    let codeText: NSColor
    let codeBackground: NSColor
    let quote: NSColor
    let quoteBar: NSColor
    /// Colours for heading levels 1 to 6. The first is also the theme's
    /// accent, so anything "active" matches the document's headings.
    let headings: [NSColor]
    /// The Highlightr theme for code, or nil to pick one that suits the
    /// background.
    var syntaxTheme: String?
    var admonitions: [AdmonitionType: NSColor] = Self.systemAdmonitions

    /// The rule for what counts as a dark theme, shared by everything that
    /// picks a light or dark variant of something.
    var isDark: Bool {
        (background.usingColorSpace(.sRGB)?.brightnessComponent ?? 0.5) < 0.5
    }

    static let systemAdmonitions: [AdmonitionType: NSColor] = [
        .note: .systemBlue,
        .tip: .systemGreen,
        .important: .systemPurple,
        .warning: .systemOrange,
        .caution: .systemRed,
    ]

    /// The same theme for people who turned on Increase Contrast: text at
    /// full strength, quotes close to it, everything else as it was.
    var increasedContrast: ThemePalette {
        let strongest: NSColor = isDark ? .white : .black
        return ThemePalette(
            name: name,
            background: background,
            text: strongest,
            link: link,
            codeText: codeText,
            codeBackground: codeBackground,
            quote: NSColor(white: isDark ? 0.8 : 0.2, alpha: 1),
            quoteBar: NSColor(white: isDark ? 0.7 : 0.3, alpha: 1),
            headings: Array(repeating: strongest, count: 6),
            syntaxTheme: syntaxTheme,
            admonitions: admonitions
        )
    }
}

// MARK: - Built-in palettes

extension ThemePalette {

    /// macOS's own colours, which follow light and dark appearance. Computed,
    /// because fading a system colour fixes it to the appearance of the moment.
    static var system: ThemePalette {
        ThemePalette(
            name: "Default",
            background: .textBackgroundColor,
            text: .labelColor,
            link: .linkColor,
            codeText: .labelColor,
            codeBackground: .quaternaryLabelColor.withAlphaComponent(0.15),
            quote: .secondaryLabelColor,
            quoteBar: .tertiaryLabelColor,
            headings: Array(repeating: .labelColor, count: 6)
        )
    }

    static let gitHubLight = ThemePalette(
        name: "GitHub Light",
        background: rgb(0xFFFFFF),
        text: rgb(0x1F2328),
        link: rgb(0x0969DA),
        codeText: rgb(0x1F2328),
        codeBackground: rgb(0xF6F8FA),
        quote: rgb(0x59636E),
        quoteBar: rgb(0xD0D7DE),
        headings: Array(repeating: rgb(0x1F2328), count: 6),
        syntaxTheme: "github"
    )

    static let gitHubDark = ThemePalette(
        name: "GitHub Dark",
        background: rgb(0x0D1117),
        text: rgb(0xE6EDF3),
        link: rgb(0x58A6FF),
        codeText: rgb(0xE6EDF3),
        codeBackground: rgb(0x161B22),
        quote: rgb(0x8B949E),
        quoteBar: rgb(0x30363D),
        headings: Array(repeating: rgb(0xE6EDF3), count: 6),
        syntaxTheme: "github-dark"
    )

    static let monokai = ThemePalette(
        name: "Monokai",
        background: rgb(0x272822),
        text: rgb(0xF8F8F2),
        link: rgb(0x66D9EF),
        codeText: rgb(0xF8F8F2),
        codeBackground: rgb(0x1E1F1C),
        quote: rgb(0x75715E),
        quoteBar: rgb(0x49483E),
        headings: Array(repeating: rgb(0xA6E22E), count: 6),
        syntaxTheme: "monokai",
        admonitions: [
            .note: rgb(0x66D9EF),
            .tip: rgb(0xA6E22E),
            .important: rgb(0xAE81FF),
            .warning: rgb(0xFD971F),
            .caution: rgb(0xF92672),
        ]
    )

    static let catppuccinMocha = ThemePalette(
        name: "Catppuccin Mocha",
        background: rgb(0x1E1E2E),
        text: rgb(0xCDD6F4),
        link: rgb(0x74C7EC),
        codeText: rgb(0xCDD6F4),
        codeBackground: rgb(0x313244),
        quote: rgb(0xA6ADC8),
        quoteBar: rgb(0x45475A),
        headings: Array(repeating: rgb(0xCBA6F7), count: 6),
        syntaxTheme: "atom-one-dark",
        admonitions: [
            .note: rgb(0x74C7EC),
            .tip: rgb(0xA6E3A1),
            .important: rgb(0xCBA6F7),
            .warning: rgb(0xFAB387),
            .caution: rgb(0xF38BA8),
        ]
    )

    /// From sindresorhus/iterm2-snazzy. Snazzy defines no code background or
    /// quote bar: the first is its background darkened so code reads as inset,
    /// the second sits between the background and bright black.
    static let snazzy = ThemePalette(
        name: "Snazzy",
        background: rgb(0x272935),
        text: rgb(0xEFF0EA),
        link: rgb(0x57C7FE),
        codeText: rgb(0xEFF0EA),
        codeBackground: rgb(0x1E2029),
        quote: rgb(0x686767),
        quoteBar: rgb(0x3D3F4A),
        headings: Array(repeating: rgb(0xFF69C0), count: 6),
        syntaxTheme: "atom-one-dark",
        admonitions: [
            .note: rgb(0x57C7FE),
            .tip: rgb(0x5AF78D),
            .important: rgb(0xFF69C0),
            .warning: rgb(0xF3F99C),
            .caution: rgb(0xFF5B56),
        ]
    )

    private static func rgb(_ value: UInt32) -> NSColor {
        NSColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}
