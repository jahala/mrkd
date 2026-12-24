import XCTest
import AppKit
@testable import mrkd

@MainActor
final class ThemeManagerTests: DocumentTestCase {

    // MARK: - Settings

    func testUnsetSettingsHaveTheirDefaults() {
        XCTAssertEqual(themes.selectedThemeName, "Default")
        XCTAssertEqual(themes.fontSize, 13)
        XCTAssertEqual(themes.fontFamily, "SF Mono")
        XCTAssertEqual(themes.codeFontFamily, "JetBrains Mono")
        XCTAssertEqual(themes.readingWidth, .standard)
    }

    func testSettingsAreStillThereAfterARelaunch() {
        themes.selectedThemeName = "Snazzy"
        themes.fontSize = 16
        themes.fontFamily = "Menlo"
        let relaunched = makeThemes()
        XCTAssertEqual(relaunched.currentTheme.name, "Snazzy")
        XCTAssertEqual(relaunched.currentTheme.bodyFontSize, 16)
        XCTAssertEqual(relaunched.currentTheme.fontFamily, "Menlo")
    }

    func testZoomStopsAtTheSmallestAndLargestSize() {
        for _ in 0..<50 { themes.changeFontSize(by: 1) }
        XCTAssertEqual(themes.fontSize, ThemeManager.fontSizes.upperBound)
        for _ in 0..<50 { themes.changeFontSize(by: -1) }
        XCTAssertEqual(themes.fontSize, ThemeManager.fontSizes.lowerBound)
    }

    func testIncreaseContrastReachesTheDocument() {
        let changed = expectation(forNotification: ThemeManager.themeDidChangeNotification, object: themes)
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: NSWorkspace.shared
        )
        wait(for: [changed], timeout: 30)
    }

    // MARK: - Imported themes

    private func writeTheme(named name: String, background: String, file: String) throws -> URL {
        try writeFixture(name: file, contents: """
        {"name": "\(name)", "colors": {"editor.background": "\(background)", "editor.foreground": "#808080"}}
        """)
    }

    private func background(of themes: ThemeManager) -> String? {
        let color = themes.currentTheme.backgroundColor.usingColorSpace(.sRGB)
        return color.map { String(format: "#%02x%02x%02x", Int(round($0.redComponent * 255)),
                                  Int(round($0.greenComponent * 255)), Int(round($0.blueComponent * 255))) }
    }

    func testAnImportedThemeIsSelectedAndSurvivesARelaunch() throws {
        try themes.importTheme(from: writeTheme(named: "Mine", background: "#112233", file: "mine.json"))
        XCTAssertEqual(themes.selectedThemeName, "Mine")
        XCTAssertTrue(themes.themeNames.contains("Mine"))
        XCTAssertEqual(background(of: themes), "#112233")

        let relaunched = makeThemes()
        XCTAssertEqual(relaunched.currentTheme.name, "Mine")
        XCTAssertEqual(background(of: relaunched), "#112233")
    }

    /// Both versions of an edited theme used to stay on disk, and the older
    /// one could win after a relaunch.
    func testImportingAnEditedThemeAgainReplacesIt() throws {
        try themes.importTheme(from: writeTheme(named: "Mine", background: "#112233", file: "mine.json"))
        try themes.importTheme(from: writeTheme(named: "Mine", background: "#445566", file: "a-mine-2.json"))
        XCTAssertEqual(background(of: themes), "#445566")
        XCTAssertEqual(background(of: makeThemes()), "#445566")
        XCTAssertEqual(themes.themeNames.filter { $0 == "Mine" }.count, 1)
    }
}
