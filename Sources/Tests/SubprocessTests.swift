import XCTest
@testable import mrkd

final class SubprocessTests: XCTestCase {

    private func shell(_ script: String, timeout: TimeInterval = 30) -> Subprocess.Outcome {
        Subprocess.run("/bin/sh", ["-c", script], timeout: timeout)
    }

    /// More than a pipe holds, which stalls a command nobody reads from.
    func testALotOfOutputArrivesWhole() {
        guard case .exited(0, let output, _) = shell("yes 0123456789 | head -c 500000") else { return XCTFail() }
        XCTAssertEqual(output.utf8.count, 500_000)
    }

    /// A shell profile that starts an agent leaves it holding the pipe. The
    /// command itself is done, so waiting for the agent would hang.
    func testSomethingLeftRunningDoesNotHoldUpTheAnswer() {
        let start = Date()
        XCTAssertEqual(shell("sleep 20 & echo done"), .exited(status: 0, output: "done\n", errorOutput: ""))
        XCTAssertLessThan(Date().timeIntervalSince(start), 15)
    }
}
