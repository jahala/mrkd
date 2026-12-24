import XCTest
import AppKit
@testable import mrkd

@MainActor
final class MarkdownViewControllerTests: DocumentTestCase {

    private func png(side: Int) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    // MARK: - First display

    /// Quick Look waits for this before it shows the preview, so it has to
    /// come for every file, whatever is wrong with it.
    func testEveryFileReportsItsFirstDisplayOnce() throws {
        try Data([0x50, 0, 0, 1]).write(to: folder.appendingPathComponent("binary.md"))
        try Data([0xC3, 0x28]).write(to: folder.appendingPathComponent("latin.md"))
        _ = try writeFixture(name: "empty.md", contents: "")
        _ = try writeFixture(name: "good.md", contents: "# Hello")

        for name in ["binary.md", "latin.md", "empty.md", "good.md", "missing.md"] {
            let controller = MarkdownViewController(fileURL: folder.appendingPathComponent(name), themes: themes)
            var count = 0
            controller.onFirstDisplay = { count += 1 }
            host(controller)
            XCTAssertTrue(waitUntil { count > 0 }, "\(name) never reported")
            spinRunLoop(for: 0.05)
            XCTAssertEqual(count, 1, name)
        }
    }

    func testMarkdownWithNoFileFillsTheSidebar() {
        let controller = host(MarkdownViewController(markdownString: "# One\r\n\r\n## Two\r\n", themes: themes))
        XCTAssertTrue(waitUntil { controller.tocEntries.map(\.text) == ["One", "Two"] })
    }

    /// A long document is shown in two steps, and ends up whole.
    func testALongDocumentIsShownInFull() throws {
        let sections = (1...600).map { "## Section \($0)\n\nSome text that is long enough to count, number \($0).\n" }
        let markdown = sections.joined(separator: "\n")
        XCTAssertGreaterThan(markdown.utf8.count, 40_000)
        let long = markdown + String(repeating: "More text at the end. ", count: 600)
        let controller = makeController(for: try writeFixture(name: "long.md", contents: long))
        XCTAssertTrue(waitUntil { !controller.tocEntries.isEmpty })
        XCTAssertTrue(waitUntil { controller.tocEntries.count == 600 })
    }

    // MARK: - Settings

    func testAnErrorMessageAndAnEmptyDocumentFollowTheTheme() throws {
        try Data([0, 1]).write(to: folder.appendingPathComponent("binary.md"))
        _ = try writeFixture(name: "empty.md", contents: "")
        for name in ["binary.md", "empty.md"] {
            themes.selectedThemeName = "Default"
            let controller = makeController(for: folder.appendingPathComponent(name))
            let textView = try XCTUnwrap(textView(in: controller.view))
            themes.selectedThemeName = "Monokai"
            XCTAssertTrue(waitUntil { textView.backgroundColor == ThemePalette.monokai.background }, name)
        }
    }

    /// Zooming made the text above the reader taller, and kept the distance
    /// from the top of the document rather than the place in it.
    func testZoomKeepsTheReaderUnderTheSameHeading() throws {
        let markdown = (1...40).map { "## Part \($0)\n\nOne.\n\nTwo.\n\nThree.\n" }.joined(separator: "\n")
        let controller = makeController(for: try writeFixture(name: "zoom.md", contents: markdown))
        XCTAssertTrue(waitUntil { controller.tocEntries.count == 40 })
        let target = controller.tocEntries[24]
        XCTAssertTrue(waitUntil {
            controller.scrollToHeading(target)
            return controller.currentReadingAnchor().heading?.text == "Part 25"
        })
        let size = try XCTUnwrap(textView(in: controller.view)?.font?.pointSize)
        themes.fontSize = 22
        XCTAssertTrue(waitUntil { self.textView(in: controller.view)?.font?.pointSize != size })
        XCTAssertEqual(controller.currentReadingAnchor().heading?.text, "Part 25")
    }

    // MARK: - Links

    private func click(_ link: String, in controller: MarkdownViewController) throws {
        let textView = try XCTUnwrap(textView(in: controller.view))
        let handler = try XCTUnwrap(textView.delegate as? TextInteractionHandler)
        XCTAssertTrue(handler.textView(textView, clickedOnLink: link, at: 0))
    }

    func testALinkToAnotherDocumentOpensItAtItsHeading() throws {
        let controller = makeController(for: try writeFixture(name: "a.md", contents: "[b](b.md#two)"))
        var opened: [(URL, String?)] = []
        controller.onOpenDocument = { opened.append(($0, $1)) }
        try click("b.md#two", in: controller)
        XCTAssertEqual(opened.map(\.0.lastPathComponent), ["b.md"])
        XCTAssertEqual(opened.map(\.1), ["two"])
    }

    func testAHeadingAskedForBeforeTheDocumentIsReadyIsGoneToAfter() throws {
        let markdown = (1...60).map { "## Part \($0)\n\nText.\n" }.joined(separator: "\n")
        let url = try writeFixture(name: "b.md", contents: markdown)
        let controller = MarkdownViewController(fileURL: url, themes: themes)
        controller.goToHeading("part-30")
        host(controller)
        XCTAssertTrue(waitUntil { controller.currentReadingAnchor().heading?.text == "Part 30" })
    }

    // MARK: - Images

    func testAnImageThatCannotBeLoadedShowsItsDescription() throws {
        let url = try writeFixture(name: "a.md", contents: "# Top\n\n![A lost cat](gone.png)\n\n## After\n")
        let controller = makeController(for: url)
        let textView = try XCTUnwrap(textView(in: controller.view))
        XCTAssertTrue(waitUntil { textView.string.contains("A lost cat") })
        XCTAssertFalse(textView.string.contains("\u{FFFC}"), "the grey box is still there")
        // The headings below it moved. The sidebar has to know.
        XCTAssertTrue(waitUntil {
            let after = (textView.string as NSString).range(of: "After").location
            return controller.tocEntries.last?.location == after
        })
    }

    func testSeveralImagesThatCannotBeLoadedEachShowTheirOwn() throws {
        let markdown = "![one](1.png) ![two](2.png)\n\n![three](3.png)\n\nend"
        let controller = makeController(for: try writeFixture(name: "a.md", contents: markdown))
        let textView = try XCTUnwrap(textView(in: controller.view))
        XCTAssertTrue(waitUntil { !textView.string.contains("\u{FFFC}") && !textView.string.isEmpty })
        let words = textView.string.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        XCTAssertEqual(words, ["one", "two", "three", "end"])
    }

    func testAPictureShrinksWithTheWindow() throws {
        try png(side: 700).write(to: folder.appendingPathComponent("p.png"))
        let controller = makeController(for: try writeFixture(name: "a.md", contents: "![p](p.png)"), width: 1000)
        let textView = try XCTUnwrap(textView(in: controller.view))
        func width() -> CGFloat? {
            guard let text = textView.textStorage, text.length > 0 else { return nil }
            let attachment = text.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
            return attachment?.image?.size.width == 700 ? attachment?.bounds.width : nil
        }
        XCTAssertTrue(waitUntil { width() == 700 })
        controller.view.window?.setContentSize(NSSize(width: 600, height: 800))
        controller.view.window?.layoutIfNeeded()
        XCTAssertTrue(waitUntil { (width() ?? 700) <= 480 }, "\(width() ?? 0) wide in a 480 column")
    }
}
