import XCTest
@testable import mrkd

final class HeadingRotorTests: XCTestCase {

    private let text = MarkdownRenderer.render("# One\n\ntext\n\n## Two\n\ntext\n\n# Three", theme: Theme(.system))

    private func walk(forward: Bool, matching filter: String = "") -> [String] {
        var titles: [String] = []
        var current: NSRange?
        while let next = HeadingRotor.heading(in: text, from: current, forward: forward, matching: filter) {
            titles.append((text.string as NSString).substring(with: next))
            current = next
        }
        return titles
    }

    /// The first heading used to be read without its first letter.
    func testEveryHeadingIsVisitedWhole() {
        XCTAssertEqual(walk(forward: true), ["One", "Two", "Three"])
        XCTAssertEqual(walk(forward: false), ["Three", "Two", "One"])
    }

    func testTypingNarrowsTheHeadings() {
        XCTAssertEqual(walk(forward: true, matching: "t"), ["Two", "Three"])
    }
}
