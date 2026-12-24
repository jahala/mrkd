import AppKit

/// Settings: fonts, text size and reading width.
@MainActor
final class TextSection: SettingsSection {

    private static let fontSizes: [CGFloat] = [11, 12, 13, 14, 15, 16, 17, 18, 20]
    private static let monospacedFonts = [
        "SF Mono", "Menlo", "Fira Code", "JetBrains Mono", "Geist Mono", "Source Code Pro", "IBM Plex Mono",
        "iA Writer Mono V",
    ]
    private static let proportionalFonts = [
        "Geist", "Inter", "Open Sans", "Source Sans 3", "Literata", "Merriweather",
    ]

    let title = "Text"
    let content: NSView

    private let themes: ThemeManager
    private let bodyFont: ChoicePopUp<String>
    private let fontSize: ChoicePopUp<CGFloat>
    private let readingWidth: ChoicePopUp<ReadingWidth>
    private let codeFont: ChoicePopUp<String>

    init(themes: ThemeManager) {
        self.themes = themes
        bodyFont = Self.fontPopUp(Self.monospacedFonts + Self.proportionalFonts, selected: themes.fontFamily) {
            themes.fontFamily = $0
        }
        fontSize = ChoicePopUp(Self.fontSizes, selected: themes.fontSize.rounded(), title: {
            NSAttributedString(string: "\(Int($0)) pt", attributes: [.font: NSFont.menuFont(ofSize: 0)])
        }, onChoose: { themes.fontSize = $0 })
        readingWidth = ChoicePopUp(ReadingWidth.allCases, selected: themes.readingWidth, title: {
            NSAttributedString(string: $0.title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        }, onChoose: { themes.readingWidth = $0 })
        codeFont = Self.fontPopUp(Self.monospacedFonts, selected: themes.codeFontFamily) {
            themes.codeFontFamily = $0
        }
        content = SettingsForm.group([
            SettingsForm.row(title: "Body font", controls: [bodyFont]),
            SettingsForm.row(title: "Font size", controls: [fontSize]),
            SettingsForm.row(title: "Reading width", controls: [readingWidth]),
            SettingsForm.row(title: "Code font", controls: [codeFont]),
        ])
    }

    /// The fonts on this Mac, each written in itself.
    private static func fontPopUp(
        _ families: [String],
        selected: String,
        onChoose: @escaping (String) -> Void
    ) -> ChoicePopUp<String> {
        let installed = Set(NSFontManager.shared.availableFontFamilies)
        return ChoicePopUp(families.filter(installed.contains), selected: selected, title: { family in
            let font = NSFont(name: family, size: 13) ?? .menuFont(ofSize: 0)
            return NSAttributedString(string: family, attributes: [.font: font])
        }, onChoose: onChoose)
    }

    /// The zoom commands and other windows change these too.
    func settingsDidChange() {
        bodyFont.select(themes.fontFamily)
        fontSize.select(themes.fontSize.rounded())
        readingWidth.select(themes.readingWidth)
        codeFont.select(themes.codeFontFamily)
    }
}
