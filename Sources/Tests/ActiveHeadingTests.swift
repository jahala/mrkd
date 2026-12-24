import XCTest
@testable import mrkd

final class ActiveHeadingTests: XCTestCase {

    private func line(at top: CGFloat) -> CGFloat {
        ActiveHeading.line(viewportTop: top, viewportHeight: 800, maxScroll: 4000)
    }

    func testTheLineIsAQuarterDownTheViewport() {
        XCTAssertEqual(line(at: 0), 200)
        XCTAssertEqual(line(at: 3200), 3400)
    }

    func testTheLineReachesTheBottomWithTheDocument() {
        XCTAssertEqual(line(at: 3600), 3600 + 500)
        XCTAssertEqual(line(at: 4000), 4800)
    }

    func testAHeadingJumpedToIsActive() {
        XCTAssertLessThan(ActiveHeading.jumpFraction, ActiveHeading.bandFraction)
    }
}
