import XCTest
import AppKit
@testable import mrkd

final class ThemeImporterTests: XCTestCase {

    private func vsCode(_ json: String) throws -> ThemePalette {
        try ThemeImporter.parseVSCode(from: Data(json.utf8), name: "n")
    }

    private func rgb(_ color: NSColor) -> [Int] {
        guard let color = color.usingColorSpace(.sRGB) else { return [] }
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
    }

    /// VS Code's own theme files are JSON with comments.
    func testCommentsAndTrailingCommasAreFine() throws {
        let palette = try vsCode("""
        {
          // The editor.
          "colors": {
            "editor.background": "#102030", /* dark */
            "editor.foreground": "#ffffff",
          },
        }
        """)
        XCTAssertEqual(rgb(palette.background), [0x10, 0x20, 0x30])
    }

    func testShortAndTransparentColours() throws {
        let palette = try vsCode("""
        {"colors": {"editor.background": "#123", "editor.foreground": "#ffffffcc"}}
        """)
        XCTAssertEqual(rgb(palette.background), [0x11, 0x22, 0x33])
        XCTAssertEqual(palette.text.alphaComponent, 0.8, accuracy: 0.01)
    }

    func testAColourThatIsNotTextIsSkipped() throws {
        XCTAssertNoThrow(try vsCode("""
        {"colors": {"editor.background": "#000000", "editor.foreground": "#ffffff", "x": null, "y": 3}}
        """))
    }

    func testAThemeWithNoColoursIsRefused() {
        XCTAssertThrowsError(try vsCode("{}"))
        XCTAssertThrowsError(try vsCode("not json"))
    }
}
