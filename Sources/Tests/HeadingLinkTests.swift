import XCTest
@testable import mrkd

final class HeadingLinkTests: XCTestCase {

    func testSlugifyLowercases() {
        XCTAssertEqual(HeadingLink.slug("Hello"), "hello")
    }

    func testSlugifyReplacesSpacesWithHyphens() {
        XCTAssertEqual(HeadingLink.slug("Hello World"), "hello-world")
    }

    func testSlugifyDropsPunctuation() {
        XCTAssertEqual(HeadingLink.slug("Foo: Bar!"), "foo-bar")
    }

    func testSlugifyCollapsesRunsOfWhitespace() {
        XCTAssertEqual(HeadingLink.slug("a   b"), "a-b")
    }

    func testSlugifyKeepsUnderscoresAndHyphens() {
        XCTAssertEqual(HeadingLink.slug("snake_case-and-kebab"), "snake_case-and-kebab")
    }

    func testSlugifyIsIdempotent() {
        let once = HeadingLink.slug("My Heading 1.0")
        let twice = HeadingLink.slug(once)
        XCTAssertEqual(once, twice)
    }

    func testResolveMatchesByText() {
        let entries = [
            TOCEntry(level: 1, text: "Quick Start", location: 0),
            TOCEntry(level: 2, text: "Installation Notes", location: 100),
        ]
        let match = HeadingLink.heading(for: "installation-notes", in: entries)
        XCTAssertEqual(match?.location, 100)
    }

    func testResolveReturnsNilWhenNoMatch() {
        let entries = [TOCEntry(level: 1, text: "Intro", location: 0)]
        XCTAssertNil(HeadingLink.heading(for: "missing", in: entries))
    }

    /// GitHub numbers headings that share a name.
    func testRepeatedHeadingsAreTheNumberedOnes() {
        let entries = [10, 20, 30].map { TOCEntry(level: 2, text: "Notes", location: $0) }
        XCTAssertEqual(HeadingLink.heading(for: "notes", in: entries)?.location, 10)
        XCTAssertEqual(HeadingLink.heading(for: "notes-1", in: entries)?.location, 20)
        XCTAssertEqual(HeadingLink.heading(for: "notes-2", in: entries)?.location, 30)
        XCTAssertNil(HeadingLink.heading(for: "notes-3", in: entries))
    }
}
