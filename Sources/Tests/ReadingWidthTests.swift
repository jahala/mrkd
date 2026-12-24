import XCTest
import AppKit
@testable import mrkd

/// The reading width setting, end to end: a real controller in a real
/// (offscreen) window, measured through its text container.
@MainActor
final class ReadingWidthTests: DocumentTestCase {

    // MARK: - Helpers

    private func makeController(width: CGFloat) -> MarkdownViewController {
        host(MarkdownViewController(markdownString: "# Title\n\nSome body text.", themes: themes), width: width)
    }

    private func storeReadingWidth(_ rawValue: String?) {
        preferences.set(rawValue, for: .readingWidth)
    }

    private func columnWidth(of vc: MarkdownViewController) -> CGFloat? {
        textView(in: vc.view)?.textContainer?.containerSize.width
    }

    // MARK: - Column follows the setting

    func testStoredWideSettingWidensTheColumn() throws {
        storeReadingWidth("wide")
        let vc = makeController(width: 1600)
        XCTAssertEqual(columnWidth(of: vc), 1040)
    }

    func testUnsetSettingKeepsTheOld800PointColumn() throws {
        storeReadingWidth(nil)
        XCTAssertEqual(themes.readingWidth, .standard)
        let vc = makeController(width: 1600)
        XCTAssertEqual(columnWidth(of: vc), 800)
    }

    func testUnknownStoredValueReadsAsStandard() {
        storeReadingWidth("enormous")
        XCTAssertEqual(themes.readingWidth, .standard)
    }

    func testEveryChoiceSetsItsOwnColumnInAWideWindow() throws {
        let expected: [ReadingWidth: CGFloat] = [
            .narrow: 640, .standard: 800, .wide: 1040, .fullWindow: 1600 - 120,
        ]
        for width in ReadingWidth.allCases {
            storeReadingWidth(width.rawValue)
            let vc = makeController(width: 1600)
            XCTAssertEqual(columnWidth(of: vc), expected[width], "\(width)")
            let inset = textView(in: vc.view)?.textContainerInset.width
            XCTAssertEqual(inset, max(60, (1600 - (expected[width] ?? 0)) / 2), "\(width)")
        }
    }

    func testChangingTheSettingResizesEveryOpenWindowAtOnce() throws {
        storeReadingWidth(nil)
        let first = makeController(width: 1600)
        let second = makeController(width: 1300)
        XCTAssertEqual(columnWidth(of: first), 800)
        XCTAssertEqual(columnWidth(of: second), 800)

        themes.readingWidth = .fullWindow

        XCTAssertEqual(columnWidth(of: first), 1600 - 120)
        XCTAssertEqual(columnWidth(of: second), 1300 - 120)
        XCTAssertEqual(
            preferences.string(.readingWidth),
            "fullWindow",
            "the Quick Look extension reads the setting from the app's preferences"
        )
    }

    // MARK: - Smallest window

    /// At the smallest window mrkd allows, every choice is wider than the
    /// room there is. The column then fills the window less the side
    /// padding, so the text never runs under the window edge.
    func testAtTheMinimumWindowEveryChoiceKeepsTheSidePadding() {
        for fontSize in [11, 13, 16, 20] as [CGFloat] {
            let theme = Theme(.system, baseFontSize: fontSize, fontFamily: "SF Mono", codeFontFamily: "JetBrains Mono")
            let windowWidth = WindowSizer.minimumSize(for: theme).width
            for width in ReadingWidth.allCases {
                let layout = ColumnLayout(viewWidth: windowWidth, readingWidth: width)
                let limit = min(width.maxColumnWidth ?? .greatestFiniteMagnitude, windowWidth - 120)
                XCTAssertEqual(layout.columnWidth, limit, "\(width) at \(fontSize) pt")
                XCTAssertGreaterThan(layout.columnWidth, 0, "\(width) at \(fontSize) pt")
                XCTAssertGreaterThanOrEqual(layout.sideInset, 60, "\(width) at \(fontSize) pt")
                XCTAssertEqual(layout.columnWidth + 2 * layout.sideInset, windowWidth, accuracy: 0.001)
            }
        }
    }

    func testMinimumWindowColumnInTheController() throws {
        storeReadingWidth("narrow")
        let vc = makeController(width: WindowSizer.minimumSize(for: themes.currentTheme).width)
        // The window rounds its size to whole points; measure what it chose.
        let viewWidth = vc.view.bounds.width
        let column = min(640, viewWidth - 120)
        XCTAssertEqual(columnWidth(of: vc), column)
        XCTAssertEqual(textView(in: vc.view)?.textContainerInset.width, max(60, (viewWidth - column) / 2))
    }

    // MARK: - Contents sidebar

    /// The sidebar has no background, so it shows only in the margin beside
    /// the column. At the standard width that is the old 1280-point rule.
    func testStandardWidthKeepsTheOldSidebarThreshold() throws {
        storeReadingWidth(nil)
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 1280).view)?.isHidden, false)
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 1279).view)?.isHidden, true)
    }

    func testSidebarNeverCoversAWiderColumn() throws {
        storeReadingWidth("wide")
        // 1040 + 2 × (200 sidebar + 24 margin + 16 gap) = 1520.
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 1520).view)?.isHidden, false)
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 1400).view)?.isHidden, true)

        storeReadingWidth("fullWindow")
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 2400).view)?.isHidden, true)
    }

    // MARK: - Images

    /// A document holding one picture far wider than any column.
    private func writeWideImageDocument() throws -> URL {
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 3000, pixelsHigh: 300,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            .write(to: folder.appendingPathComponent("wide.png"))
        return try writeFixture(name: "doc.md", contents: "# Picture\n\n![wide](wide.png)\n")
    }

    /// The width of one line in the column: the container less its line
    /// fragment padding on each side.
    private func lineWidth(of vc: MarkdownViewController) -> CGFloat? {
        guard let container = textView(in: vc.view)?.textContainer else { return nil }
        return container.containerSize.width - 2 * container.lineFragmentPadding
    }

    /// Waits until the loaded picture is in place at `expected` width, and
    /// returns the width it settled at.
    private func imageWidth(in vc: MarkdownViewController, settlingAt expected: CGFloat?) -> CGFloat? {
        var width: CGFloat?
        let deadline = Date().addingTimeInterval(30)
        repeat {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
            guard let storage = textView(in: vc.view)?.textStorage else { continue }
            storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
                // Any other size is still the renderer's placeholder.
                if let attachment = value as? NSTextAttachment, attachment.image?.size.width == 3000 {
                    width = attachment.bounds.width
                }
            }
        } while width != expected && Date() < deadline
        return width
    }

    /// A picture wider than the column is scaled to fit the column, at
    /// every reading width. The side margins sit outside the column, so
    /// they must not shrink the picture again.
    func testWideImageFillsTheColumnAtEveryWidth() throws {
        let document = try writeWideImageDocument()

        for width in ReadingWidth.allCases {
            storeReadingWidth(width.rawValue)
            let vc = makeController(for: document, width: 1400)
            let expected = try XCTUnwrap(lineWidth(of: vc))
            XCTAssertEqual(imageWidth(in: vc, settlingAt: expected), expected, "\(width)")
        }
    }

    func testChangingTheSettingRefitsAnOpenPicture() throws {
        let document = try writeWideImageDocument()
        storeReadingWidth("narrow")
        let vc = makeController(for: document, width: 1400)
        XCTAssertEqual(imageWidth(in: vc, settlingAt: 630), 630)

        themes.readingWidth = .wide

        XCTAssertEqual(imageWidth(in: vc, settlingAt: 1030), 1030)
    }

    func testNarrowWidthShowsTheSidebarInSmallerWindows() throws {
        storeReadingWidth("narrow")
        // 640 + 2 × 240 = 1120.
        XCTAssertEqual(first(TOCFloatingView.self, in: makeController(width: 1120).view)?.isHidden, false)
    }
}
