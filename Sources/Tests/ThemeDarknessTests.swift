import XCTest
import AppKit
@testable import mrkd

/// One darkness rule for a theme, shared by the syntax-highlighting theme
/// and the find bar's appearance.
final class ThemeDarknessTests: XCTestCase {

    func testIsDarkFollowsTheDocumentBackground() {
        // Catppuccin Mocha's base is #1e1e2e; GitHub Light's is #ffffff.
        XCTAssertTrue(Theme(.catppuccinMocha).isDark)
        XCTAssertTrue(Theme(.monokai).isDark)
        XCTAssertTrue(Theme(.gitHubDark).isDark)
        XCTAssertFalse(Theme(.gitHubLight).isDark)
    }

    func testTheDefaultSyntaxThemeFollowsTheSameRule() {
        // A theme that does not name a Highlightr theme gets one that suits
        // its background, by the same rule.
        for (background, syntaxTheme) in [(NSColor.black, "atom-one-dark"), (.white, "atom-one-light")] {
            let palette = ThemePalette(
                name: "Plain", background: background, text: .gray, link: .gray, codeText: .gray,
                codeBackground: .gray, quote: .gray, quoteBar: .gray, headings: []
            )
            XCTAssertEqual(Theme(palette).highlightrTheme, syntaxTheme)
        }
    }
}
