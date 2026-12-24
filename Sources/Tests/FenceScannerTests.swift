import XCTest
@testable import mrkd

/// Where code fences open and close. Math, smart quotes and change marks all
/// ask this, and it has to agree with the markdown parser.
final class FenceScannerTests: XCTestCase {

    /// One letter per line: `.` outside, `o` opening, `#` inside.
    private func roles(_ lines: String...) -> String {
        FenceScanner.roles(of: lines).map { role in
            switch role {
            case .outside: return "."
            case .opening: return "o"
            case .inside: return "#"
            }
        }.joined()
    }

    func testAPlainFence() {
        XCTAssertEqual(roles("a", "```", "b", "```", "c"), ".o##.")
        XCTAssertEqual(roles("~~~", "```", "~~~", "c"), "o##.")
    }

    func testAShorterFenceDoesNotCloseALongerOne() {
        XCTAssertEqual(roles("````", "```", "b", "```", "````", "c"), "o####.")
    }

    func testAFenceWithALanguageDoesNotCloseOne() {
        XCTAssertEqual(roles("```", "```js", "b", "```", "c"), "o###.")
    }

    func testBackticksOnOneLineAreInlineCode() {
        XCTAssertEqual(roles("```one line``` ok", "b"), "..")
    }

    func testFencesInQuotesAndLists() {
        // Never `o` in a quote: a new block there would split the quote.
        XCTAssertEqual(roles("> ```", "> a", "> ```", "b"), "###.")
        XCTAssertEqual(roles("- ```", "  a", "  ```", "b"), "o##.")
    }
}
