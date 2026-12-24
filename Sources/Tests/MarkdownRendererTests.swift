import XCTest
import AppKit
@testable import mrkd

final class MarkdownRendererTests: XCTestCase {

    func testRenderPlainParagraphProducesText() {
        let result = MarkdownRenderer.render("Hello world.", theme: Theme(.system))
        XCTAssertTrue(result.string.contains("Hello world."))
    }

    func testRenderHeadingStampsAccessibilityLevel() {
        let result = MarkdownRenderer.render("# Title\n\nbody", theme: Theme(.system))
        var found: Int?
        let full = NSRange(location: 0, length: result.length)
        result.enumerateAttribute(.accessibilityHeadingLevel, in: full) { value, _, stop in
            if let level = value as? Int {
                found = level
                stop.pointee = true
            }
        }
        XCTAssertEqual(found, 1, "h1 must stamp .accessibilityHeadingLevel = 1")
    }

    func testRenderH2StampsLevel2() {
        let result = MarkdownRenderer.render("## Section", theme: Theme(.system))
        var found: Int?
        result.enumerateAttribute(
            .accessibilityHeadingLevel,
            in: NSRange(location: 0, length: result.length)
        ) { value, _, stop in
            if let level = value as? Int { found = level; stop.pointee = true }
        }
        XCTAssertEqual(found, 2)
    }

    func testSmartTypographyIsAppliedToProse() {
        // Default theme allows smart typography (smartTypographyAllowed = true).
        let result = MarkdownRenderer.render(#"It's "great" today."#, theme: Theme(.system))
        XCTAssertTrue(result.string.contains("\u{2019}"), "apostrophe must curl")
        XCTAssertTrue(result.string.contains("\u{201C}great\u{201D}"), "double quotes must curl")
    }

    // applyContextualSpacing gets its start position from the attributed
    // string's length, which counts UTF-16 code units. It used to step
    // through the Swift String by Characters instead. An emoji is one
    // Character but several UTF-16 units, so every emoji before a block
    // pushed the two counts further apart.

    private func spacingBefore(in result: NSAttributedString, at location: Int) -> CGFloat {
        let style = result.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle
        return style?.paragraphSpacingBefore ?? 0
    }

    func testRenderDoesNotCrashWhenEmojiOutnumberTheRestOfTheDocument() {
        // Each family emoji is 11 UTF-16 units but one Character. Three of
        // them put the start position past the end of the string counted in
        // Characters, which trapped with "String index is out of bounds".
        let markdown = String(repeating: "👨‍👩‍👧‍👦", count: 3) + "\n\nend"
        let result = MarkdownRenderer.render(markdown, theme: Theme(.system))
        let end = (result.string as NSString).range(of: "end")
        XCTAssertNotEqual(end.location, NSNotFound)
        XCTAssertGreaterThan(spacingBefore(in: result, at: end.location), 0)
        XCTAssertGreaterThan(spacingBefore(in: result, at: NSMaxRange(end) - 1), 0)
    }

    func testContextualSpacingCoversTheWholeParagraphAfterAnEmoji() {
        // One emoji is not enough to crash, but the spacing range came out
        // one unit short and missed the paragraph's last character.
        let result = MarkdownRenderer.render("👍 one\n\ntwo three", theme: Theme(.system))
        let text = result.string as NSString
        let two = text.range(of: "two")
        let three = text.range(of: "three")
        XCTAssertGreaterThan(spacingBefore(in: result, at: two.location), 0)
        XCTAssertGreaterThan(
            spacingBefore(in: result, at: NSMaxRange(three) - 1), 0,
            "the last character of the second paragraph must carry its spacing"
        )
    }

    // MARK: - Front matter

    private func headingTexts(in result: NSAttributedString) -> [String] {
        var texts: [String] = []
        let text = result.string as NSString
        result.enumerateAttribute(
            .accessibilityHeadingLevel,
            in: NSRange(location: 0, length: result.length)
        ) { value, range, _ in
            if value != nil { texts.append(text.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        return texts
    }

    /// Without this, CommonMark reads the opening `---` as a rule and the
    /// YAML lines plus the closing `---` as a level-2 heading.
    func testFrontMatterRendersAsACodeBlockAndNotAsAHeading() {
        let source = "---\ntitle: My plan\nstatus: draft\n---\n\n# Real heading\n\nBody."
        let result = MarkdownRenderer.render(source, theme: Theme(.system))
        let text = result.string as NSString

        XCTAssertEqual(headingTexts(in: result), ["Real heading"])

        let title = text.range(of: "title: My plan")
        XCTAssertNotEqual(title.location, NSNotFound, "the front matter must still be shown")
        let style = result.attribute(.paragraphStyle, at: title.location, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertFalse(style?.textBlocks.isEmpty ?? true, "front matter must sit in a code block")
        XCTAssertFalse(result.string.contains("---"), "the delimiters are not part of the content")
    }

    func testTheBlockAfterFrontMatterKeepsItsSourceIndex() {
        // Block 0 is the front matter, so the heading is block 1. The
        // changed-block highlight depends on the two counts agreeing.
        let result = MarkdownRenderer.render("---\na: 1\n\nb: 2\n---\n\n# Heading", theme: Theme(.system))
        let heading = (result.string as NSString).range(of: "Heading")
        XCTAssertEqual(result.attribute(.sourceBlockIndex, at: heading.location, effectiveRange: nil) as? Int, 1)
    }

    /// The text blocks that draw a horizontal rule: a line along the bottom
    /// edge, as wide as the column.
    private func ruleBlocks(in result: NSAttributedString) -> [NSTextBlock] {
        var blocks: [NSTextBlock] = []
        result.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: result.length)) { value, _, _ in
            for block in (value as? NSParagraphStyle)?.textBlocks ?? []
            where block.width(for: .border, edge: .maxY) > 0 && !blocks.contains(where: { $0 === block }) {
                blocks.append(block)
            }
        }
        return blocks
    }

    func testAHyphenRuleRendersAsARuleAndNotAsADash() {
        let result = MarkdownRenderer.render("Above\n\n---\n\nBelow", theme: Theme(.system))
        XCTAssertFalse(result.string.contains("\u{2014}"), "got: \(result.string.debugDescription)")
        XCTAssertEqual(ruleBlocks(in: result).count, 1, "the rule must be drawn like `***` is")
    }

    /// A rule is a line across the column at any width, never a run of
    /// characters that wraps when the column is narrow.
    func testARuleIsALineAsWideAsTheColumn() {
        let theme = Theme(.system)
        for source in ["Above\n\n***\n\nBelow", "Above\n\n___\n\nBelow", "Above\n\n- - -\n\nBelow"] {
            let result = MarkdownRenderer.render(source, theme: theme)
            XCTAssertFalse(result.string.contains("\u{2500}"), "no drawn characters: \(source)")
            guard let rule = ruleBlocks(in: result).first else { return XCTFail("no rule in \(source)") }
            XCTAssertEqual(rule.value(for: .width), 100, source)
            XCTAssertEqual(rule.valueType(for: .width), .percentageValueType, source)
            XCTAssertEqual(rule.borderColor(for: .maxY), theme.tableBorderColor, source)
            XCTAssertEqual(rule.width(for: .border, edge: .minY), 0, "one line, not a box: \(source)")
        }
    }

    func testARuleLaterInTheDocumentIsNotFrontMatter() {
        let result = MarkdownRenderer.render("Intro\n\n---\n\nSection\n---", theme: Theme(.system))
        XCTAssertEqual(headingTexts(in: result), ["Section"])
    }

    func testFencedCodeBlockLeadingNewlineIsStripped() {
        // Source has a literal blank line right after the opening fence —
        // cmark preserves the leading \n in the literal. Renderer should strip.
        let source = "```\n\ncode\n```"
        let result = MarkdownRenderer.render(source, theme: Theme(.system))
        // The rendered string shouldn't start the code content with a newline.
        // We detect this by checking that no two consecutive newlines occur
        // right before "code".
        XCTAssertFalse(result.string.contains("\n\ncode"),
            "leading newline inside fenced block should not produce a blank line")
    }

    // MARK: - Styles inside styles

    private let fonts = Theme(.gitHubLight, fontFamily: "Helvetica Neue", codeFontFamily: "Menlo")

    private func render(_ markdown: String) -> NSAttributedString {
        MarkdownRenderer.render(markdown, theme: fonts)
    }

    private func attributes(of text: String, in rendered: NSAttributedString) -> [NSAttributedString.Key: Any] {
        let range = (rendered.string as NSString).range(of: text)
        guard range.location != NSNotFound else {
            XCTFail("no \"\(text)\" in \"\(rendered.string)\"")
            return [:]
        }
        return rendered.attributes(at: range.location, effectiveRange: nil)
    }

    private func font(of text: String, in rendered: NSAttributedString) -> NSFont? {
        attributes(of: text, in: rendered)[.font] as? NSFont
    }

    private func paragraph(of text: String, in rendered: NSAttributedString) -> NSParagraphStyle? {
        attributes(of: text, in: rendered)[.paragraphStyle] as? NSParagraphStyle
    }

    func testCodeKeepsItsFontInsideEverything() {
        for markdown in ["See [`run`](http://a.b)", "*see `run`*", "**see `run`**", "~~`run`~~", "# The `run` one",
                         "- `run`", "> `run`", "| `run` |\n|---|\n| a |"] {
            XCTAssertEqual(font(of: "run", in: render(markdown))?.familyName, "Menlo", markdown)
        }
    }

    func testBoldAndItalicsCombineInEitherOrder() throws {
        for markdown in ["*aaa **bbb** ccc*", "**aaa *bbb* ccc**"] {
            let traits = try XCTUnwrap(font(of: "bbb", in: render(markdown))).fontDescriptor.symbolicTraits
            XCTAssertTrue(traits.contains(.italic), markdown)
            XCTAssertNotEqual(font(of: "aaa", in: render(markdown)), font(of: "bbb", in: render(markdown)), markdown)
        }
    }

    /// In every font but the default one, bold text and links looked like the
    /// text around them.
    func testBoldIsHeavierInEveryFont() throws {
        func weight(_ text: String, _ rendered: NSAttributedString) throws -> CGFloat {
            let font = try XCTUnwrap(rendered.attribute(
                .font, at: (rendered.string as NSString).range(of: text).location, effectiveRange: nil
            ) as? NSFont)
            let traits = font.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
            return try XCTUnwrap(traits?[.weight] as? CGFloat)
        }
        for family in ["SF Mono", "Menlo", "Helvetica Neue", "Georgia"] {
            let theme = Theme(.gitHubLight, fontFamily: family)
            let rendered = MarkdownRenderer.render("aaa **bbb** [ccc](http://a.b)", theme: theme)
            XCTAssertGreaterThan(try weight("bbb", rendered), try weight("aaa", rendered), family)
            XCTAssertGreaterThan(try weight("ccc", rendered), try weight("aaa", rendered), family)
        }
    }

    /// Crashed.
    func testAnEmptyLinkInsideItalics() {
        XCTAssertEqual(render("*[](http://a.b)*").string.trimmingCharacters(in: .newlines), "")
    }

    // MARK: - Blocks inside lists

    func testBoxesInsideAListKeepTheirBox() {
        XCTAssertEqual(paragraph(of: "code", in: render("- a\n\n  ```\n  code\n  ```\n"))?.textBlocks.count, 2)
        XCTAssertEqual(paragraph(of: "quoted", in: render("- a\n\n  > quoted\n"))?.textBlocks.count, 2)
    }

    func testAListStartsAtItsOwnNumber() {
        XCTAssertTrue(render("0. zero\n1. one\n").string.hasPrefix("0."))
        XCTAssertTrue(render("7. seven\n").string.hasPrefix("7."))
    }

    func testTaskListsShowABoxForEachTask() {
        let text = render("- [ ] open\n- [x] done\n  - nested\n- plain\n").string
        XCTAssertEqual(text, "\u{2610}\u{FE0E}\topen\n\u{2611}\u{FE0E}\tdone\n\u{2022}\tnested\n\u{2022}\tplain\n")
    }

    // MARK: - Tables

    func testColumnsAreAlignedAsWritten() {
        let table = render("| L | C | R |\n|:--|:-:|--:|\n| aaa | bbb | ccc |\n")
        XCTAssertEqual(paragraph(of: "aaa", in: table)?.alignment, .left)
        XCTAssertEqual(paragraph(of: "bbb", in: table)?.alignment, .center)
        XCTAssertEqual(paragraph(of: "ccc", in: table)?.alignment, .right)
    }

    /// Where the text system puts `text`, and the box drawn around it.
    private func layout(of text: String, in result: NSAttributedString) throws -> (line: NSRect, box: NSRect) {
        let view = CodeBorderLayoutManager.makeTextView(containerTracksWidth: false)
        view.textContainer?.size = NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude)
        view.textStorage?.setAttributedString(result)
        let layoutManager = try XCTUnwrap(view.layoutManager)
        layoutManager.ensureLayout(for: try XCTUnwrap(view.textContainer))
        let range = (result.string as NSString).range(of: text)
        let glyph = layoutManager.glyphIndexForCharacter(at: range.location)
        let block = try XCTUnwrap(paragraph(of: text, in: result)?.textBlocks.first)
        return (
            layoutManager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil),
            layoutManager.boundsRect(for: block, at: glyph, effectiveRange: nil)
        )
    }

    /// The gap above a table was drawn inside its first cell, which pushed
    /// that one heading below the others.
    func testHeadingsOfATableAreLevel() throws {
        let table = render("Text above.\n\n| one | two |\n|---|---|\n| a | b |\n")
        XCTAssertEqual(try layout(of: "one", in: table).line.minY, try layout(of: "two", in: table).line.minY)
    }

    /// The gap above a box, and the blank line after one, belong outside it.
    func testABoxFitsItsText() throws {
        for (markdown, kind) in [
            ("> inside", "quote"), ("> [!NOTE]\n> inside", "alert"), ("| inside |\n|---|", "table"),
        ] {
            let alone = try layout(of: "inside", in: render(markdown))
            for above in ["Text.", "- item", "> quote", "| table |\n|---|"] {
                let after = try layout(of: "inside", in: render("\(above)\n\n\(markdown)\n\nText."))
                XCTAssertEqual(after.line.minY - after.box.minY, alone.line.minY - alone.box.minY, accuracy: 0.5, "\(kind) after \(above)")
                XCTAssertEqual(after.box.height, alone.box.height, accuracy: 0.5, "\(kind) after \(above)")
                XCTAssertEqual(after.box.width, alone.box.width, "\(kind) after \(above)")
            }
            XCTAssertLessThan(alone.box.maxY - alone.line.maxY, 10, "\(kind) has a blank line in it")
        }
    }

    // MARK: - Fences

    func testNothingInsideAFenceIsChanged() {
        let nested = "```\n\n\"q\" $x$ a -- b\n\n\n\nend\n```"
        XCTAssertTrue(render("````\n\(nested)\n````\n").string.contains(nested))
        XCTAssertTrue(render("```\n```js\n\n\n\"q\"\n```\n").string.contains("```js\n\n\n\"q\""))
    }

    func testTextAfterInlineBackticksIsStillText() {
        XCTAssertTrue(render("```one line``` ok\n\nThen \"quoted\"\n").string.contains("\u{201C}quoted\u{201D}"))
    }
}
