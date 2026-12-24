import Foundation

/// Where each line of a markdown source stands relative to fenced code.
///
/// The one place that knows the fence rules. Splitting, math and smart
/// typography all ask it, so they cannot disagree about what is code. The
/// rules are CommonMark's: a fence is three or more backticks or tildes, only
/// a run of the same character at least as long closes it, a closing line
/// holds nothing else, and the text after opening backticks holds no backtick.
enum FenceScanner {

    enum Role: Equatable {
        case outside
        /// The line that opens a fence and starts a block of its own.
        case opening
        /// Any other line that belongs to a fence, its closing line included.
        case inside
    }

    static func roles(of lines: [String]) -> [Role] {
        var roles: [Role] = []
        roles.reserveCapacity(lines.count)
        var open: Fence?

        for line in lines {
            if let fence = open {
                let content = Content(line, skippingListMarkers: false)
                // A quote ends at the first line without its marker, and
                // takes an unclosed fence with it.
                if !fence.isQuoted || content.isQuoted {
                    roles.append(.inside)
                    if fence.isClosed(by: content.text) { open = nil }
                    continue
                }
                open = nil
            }

            let content = Content(line, skippingListMarkers: true)
            open = Fence(opening: content.text, isQuoted: content.isQuoted)
            if open == nil {
                roles.append(.outside)
            } else {
                // Splitting before a fence that sits inside a quote or on a
                // list marker's line would break the quote or list in two.
                roles.append(content.isQuoted ? .inside : .opening)
            }
        }
        return roles
    }

    private struct Fence {
        let marker: Character
        let length: Int
        let isQuoted: Bool

        init?(opening text: Substring, isQuoted: Bool) {
            guard let marker = text.first, marker == "`" || marker == "~" else { return nil }
            let length = text.prefix(while: { $0 == marker }).count
            guard length >= 3 else { return nil }
            if marker == "`", text.dropFirst(length).contains("`") { return nil }
            self.marker = marker
            self.length = length
            self.isQuoted = isQuoted
        }

        func isClosed(by text: Substring) -> Bool {
            let run = text.prefix(while: { $0 == marker }).count
            return run >= length && text.dropFirst(run).allSatisfy(\.isWhitespace)
        }
    }

    /// A line without the indentation, quote markers and list markers that
    /// put it inside other blocks.
    private struct Content {
        private(set) var text: Substring
        private(set) var isQuoted = false

        init(_ line: String, skippingListMarkers: Bool) {
            text = line[...]
            while true {
                text = text.drop(while: { $0 == " " || $0 == "\t" })
                if text.first == ">" {
                    isQuoted = true
                    text = text.dropFirst()
                } else if skippingListMarkers, let afterMarker = Self.afterListMarker(text) {
                    text = afterMarker
                } else {
                    return
                }
            }
        }

        private static func afterListMarker(_ text: Substring) -> Substring? {
            guard let first = text.first else { return nil }
            let rest: Substring
            if "-*+".contains(first) {
                rest = text.dropFirst()
            } else {
                let digits = text.prefix(while: { $0.isASCII && $0.isNumber })
                guard (1...9).contains(digits.count) else { return nil }
                let afterDigits = text.dropFirst(digits.count)
                guard afterDigits.first == "." || afterDigits.first == ")" else { return nil }
                rest = afterDigits.dropFirst()
            }
            guard rest.first == " " || rest.first == "\t" else { return nil }
            return rest
        }
    }
}
