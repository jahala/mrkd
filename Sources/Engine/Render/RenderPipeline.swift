import AppKit

/// Renders markdown off the main thread. Use it from the main thread, where
/// it also delivers.
///
/// Only the newest request matters: starting one stops the one before it, and
/// a stopped render is never delivered. Letting go of the pipeline stops
/// whatever it is doing.
final class RenderPipeline {

    /// A document this long shows its first screen before the rest is ready.
    /// Shorter ones finish fast enough that a second paint is only a flicker.
    private static let firstScreenThreshold = 50_000
    private static let firstScreenBlockCount = 30

    private let queue = DispatchQueue(label: "com.mrkd.render", qos: .userInitiated)
    private var current: Request?

    /// One request, and whether it is still wanted. The render reads that
    /// from its own queue, hence the lock.
    private final class Request: @unchecked Sendable {
        private let lock = NSLock()
        private var stopped = false

        var isStopped: Bool { lock.withLock { stopped } }
        func stop() { lock.withLock { stopped = true } }
    }

    deinit {
        cancel()
    }

    func cancel() {
        current?.stop()
        current = nil
    }

    /// Calls `deliver` with the finished text. A long document is delivered
    /// twice: its first screen, with `isComplete` false, then all of it.
    func render(
        _ markdown: String,
        theme: Theme,
        deliver: @escaping (_ text: NSAttributedString, _ isComplete: Bool) -> Void
    ) {
        cancel()
        let request = Request()
        current = request

        func send(_ text: NSAttributedString, isComplete: Bool) {
            DispatchQueue.main.async {
                if !request.isStopped { deliver(text, isComplete) }
            }
        }

        queue.async {
            let isLong = markdown.utf8.count > Self.firstScreenThreshold
            let firstScreen = isLong
                ? MarkdownRenderer.FirstScreen(blockCount: Self.firstScreenBlockCount) { send($0, isComplete: false) }
                : nil
            if let text = MarkdownRenderer.render(
                markdown, theme: theme, firstScreen: firstScreen, isCancelled: { request.isStopped }
            ) {
                send(text, isComplete: true)
            }
        }
    }
}
