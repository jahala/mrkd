import Foundation

/// Runs a command-line tool and collects what it prints. Blocks until it
/// ends, so call it off the main thread.
enum Subprocess {

    /// How a command ended.
    enum Outcome: Equatable, Sendable {
        case exited(status: Int32, output: String, errorOutput: String)
        case couldNotStart(String)
        case timedOut(seconds: Int)
    }

    /// A command that does not finish within `timeout` is stopped, so a stuck
    /// one cannot keep the caller waiting for ever.
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval) -> Outcome {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice

        // Read while the command runs: it would stall on a full pipe.
        let endOfOutput = DispatchGroup()
        let output = PipeReader(endOfOutput)
        let errorOutput = PipeReader(endOfOutput)
        process.standardOutput = output.pipe
        process.standardError = errorOutput.pipe

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            output.stop()
            errorOutput.stop()
            return .couldNotStart(error.localizedDescription)
        }

        let didFinish = finished.wait(timeout: .now() + timeout) == .success
        if !didFinish {
            process.terminate()
            if finished.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                finished.wait()
            }
        }
        // The output normally ends with the command. Something it left running
        // in the background, such as an agent started by a shell profile, can
        // hold the pipe open, so do not wait for that.
        _ = endOfOutput.wait(timeout: .now() + 1)
        output.stop()
        errorOutput.stop()

        guard didFinish else { return .timedOut(seconds: Int(timeout.rounded(.up))) }
        return .exited(status: process.terminationStatus, output: output.text, errorOutput: errorOutput.text)
    }
}

/// Collects what arrives in a pipe, and leaves `endOfOutput` at the end.
private final class PipeReader: @unchecked Sendable {

    let pipe = Pipe()
    private let lock = NSLock()
    private var data = Data()

    init(_ endOfOutput: DispatchGroup) {
        endOfOutput.enter()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                endOfOutput.leave()
            } else {
                self?.append(chunk)
            }
        }
    }

    var text: String { lock.withLock { String(decoding: data, as: UTF8.self) } }

    func stop() { pipe.fileHandleForReading.readabilityHandler = nil }

    private func append(_ chunk: Data) { lock.withLock { data.append(chunk) } }
}
