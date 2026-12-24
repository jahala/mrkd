import AppKit
import Highlightr

/// Highlight.js, by way of Highlightr. One JavaScript context serves every
/// document, because each costs tens of megabytes, so calls take turns. The
/// context goes when macOS runs short of memory, and the next highlight makes
/// a new one.
final class SyntaxHighlighter: @unchecked Sendable {

    static let shared = SyntaxHighlighter()

    private let lock = NSLock()
    private var highlightr: Highlightr?
    private var themeName = ""
    private let memoryPressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical])

    private init() {
        memoryPressure.setEventHandler { [weak self] in self?.releaseMemory() }
        memoryPressure.resume()
    }

    /// `code` in the theme's colours, or nil when the highlighter is not
    /// available.
    func highlight(_ code: String, language: String, theme: Theme) -> NSAttributedString? {
        lock.withLock {
            guard let highlightr = highlightr ?? Highlightr() else { return nil }
            self.highlightr = highlightr
            if themeName != theme.highlightrTheme {
                highlightr.setTheme(to: theme.highlightrTheme)
                themeName = theme.highlightrTheme
            }
            highlightr.theme.codeFont = theme.codeFont
            return highlightr.highlight(code, as: language)
        }
    }

    func releaseMemory() {
        lock.withLock {
            highlightr = nil
            themeName = ""
        }
    }
}
