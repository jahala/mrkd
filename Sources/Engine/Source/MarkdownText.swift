import Foundation

extension String {
    /// Markdown as the rest of mrkd expects it: lines end in `\n`, and there
    /// is no byte order mark. Applied once, where text enters the app. Swift
    /// treats `\r\n` as one character that is not `\n`, so Windows line
    /// endings would otherwise slip past every check for a line break.
    var normalizedMarkdown: String {
        let text = hasPrefix("\u{FEFF}") ? String(dropFirst()) : self
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }
}
