import XCTest
@testable import mrkd

@MainActor
final class LinkTargetTests: DocumentTestCase {

    private let document = URL(fileURLWithPath: "/notes/plan.md")
    private func target(_ link: String) -> LinkTarget? { LinkTarget(link, in: document) }
    private func file(_ path: String) -> URL { URL(fileURLWithPath: path) }

    func testLinksWithinTheDocument() {
        XCTAssertEqual(target("#getting-started"), .heading("getting-started"))
        XCTAssertEqual(target("#caf%C3%A9"), .heading("café"))
    }

    func testLinksToOtherDocuments() {
        XCTAssertEqual(target("other.md"), .document(file("/notes/other.md"), heading: nil))
        XCTAssertEqual(target("../a%20b.markdown#top"), .document(file("/a b.markdown"), heading: "top"))
        XCTAssertEqual(target("file:///x/y.md"), .document(file("/x/y.md"), heading: nil))
    }

    func testAddressesOpenInTheirApp() throws {
        for link in ["https://example.com/a.md", "mailto:a@example.com"] {
            XCTAssertEqual(target(link), .open(try XCTUnwrap(URL(string: link))))
        }
    }

    func testFilesThatOnlyShowSomethingAreOpened() {
        for name in ["a.png", "a.pdf", "a.mp4", "a.txt", "a.html"] {
            XCTAssertEqual(target(name), .open(file("/notes/\(name)")), name)
        }
    }

    /// A document can come from anywhere. A click must not run what it
    /// points at.
    func testFilesThatRunSomethingAreOnlyShownInFinder() {
        for name in ["a.command", "a.sh", "a.py", "a.app", "a.pkg", "a.jar", "a.workflow", "noextension", "a.zzz"] {
            XCTAssertEqual(target(name), .reveal(file("/notes/\(name)")), name)
        }
    }

    func testAFolderIsOpened() throws {
        XCTAssertEqual(
            LinkTarget(folder.path, in: nil), .open(URL(fileURLWithPath: folder.path))
        )
    }

    func testARelativeLinkInTextWithNoFileLeadsNowhere() {
        XCTAssertNil(LinkTarget("other.md", in: nil))
    }

    func testASearchKeepsEveryCharacter() {
        XCTAssertEqual(
            TextInteractionHandler.searchURL(for: "a&b=c + d#e")?.absoluteString,
            "https://www.google.com/search?q=a%26b%3Dc%20%2B%20d%23e"
        )
    }
}
