import XCTest
@testable import mrkd

@MainActor
final class RenderPipelineTests: DocumentTestCase {

    private let theme = Theme(.gitHubLight)
    private let long = String(repeating: "para *one* `two`\n\n", count: 4000)

    func testOnlyTheNewestRenderIsDelivered() {
        let pipeline = RenderPipeline()
        var delivered: [String] = []
        pipeline.render(long, theme: theme) { _, _ in delivered.append("old") }
        pipeline.render("new", theme: theme) { text, _ in delivered.append(text.string.trimmingCharacters(in: .newlines)) }
        XCTAssertTrue(waitUntil { !delivered.isEmpty })
        spinRunLoop(for: 0.1)
        XCTAssertEqual(delivered, ["new"])
    }

    func testALongDocumentComesInTwoParts() {
        let pipeline = RenderPipeline()
        var parts: [(length: Int, isComplete: Bool)] = []
        pipeline.render(long, theme: theme) { parts.append(($0.length, $1)) }
        XCTAssertTrue(waitUntil(timeout: 60) { parts.last?.isComplete == true })
        XCTAssertEqual(parts.map(\.isComplete), [false, true])
        XCTAssertLessThan(parts[0].length, parts[1].length)
    }

    func testAShortDocumentComesOnce() {
        let pipeline = RenderPipeline()
        var parts: [Bool] = []
        pipeline.render("# Short", theme: theme) { parts.append($1) }
        XCTAssertTrue(waitUntil { !parts.isEmpty })
        XCTAssertEqual(parts, [true])
    }

    func testACancelledRenderStopsEarly() {
        var blocks = 0
        let text = MarkdownRenderer.render(long, theme: theme) {
            blocks += 1
            return blocks == 3
        }
        XCTAssertNil(text)
        XCTAssertEqual(blocks, 3)
    }
}
