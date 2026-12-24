import Foundation

enum BlockSplitter {
    /// Splits markdown into the blocks blank lines separate. Blank lines
    /// inside fenced code belong to the code and do not split it.
    static func split(_ raw: String) -> [String] {
        var result: [String] = []
        var current: [String] = []
        var lines = raw.components(separatedBy: "\n")

        // Front matter is one block, blank lines and all.
        if let count = frontMatterLineCount(in: raw) {
            result.append(lines[..<count].joined(separator: "\n"))
            lines.removeFirst(count)
        }

        let fences = FenceScanner.roles(of: lines)
        // An agent tag line that has a partner is a block of its own, so a
        // tight `<thinking>` … `</thinking>` parses the same as one with
        // blank lines around its content. See `AgentTags`.
        let tagLines = Set(
            AgentTags.pairs(in: lines, isCode: { fences[$0] != .outside })
                .flatMap { [$0.open, $0.close] }
        )

        func flush() {
            let joined = current.joined(separator: "\n")
                .trimmingCharacters(in: .newlines)
            if !joined.isEmpty { result.append(joined) }
            current.removeAll(keepingCapacity: true)
        }

        for (index, line) in lines.enumerated() {
            switch fences[index] {
            case .opening:
                flush()
                current.append(line)
            case .inside:
                current.append(line)
            case .outside where tagLines.contains(index):
                flush()
                current.append(line)
                flush()
            case .outside:
                if line.trimmingCharacters(in: .whitespaces).isEmpty {
                    flush()
                } else {
                    current.append(line)
                }
            }
        }
        flush()
        return result
    }

    /// How many lines the YAML front matter at the start of `raw` takes,
    /// both delimiters included, or nil when there is none.
    ///
    /// This follows the convention GitHub, Jekyll and Obsidian share: the
    /// very first line is `---`, and the next line that is `---` or `...`
    /// closes it. Anywhere else, `---` is a rule or a heading underline. An
    /// opening line with nothing to close it is a rule too.
    static func frontMatterLineCount(in raw: String) -> Int? {
        guard raw.hasPrefix("---") else { return nil }

        let lines = raw.components(separatedBy: "\n")
        func bare(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard bare(lines[0]) == "---" else { return nil }
        for index in lines.indices.dropFirst() where bare(lines[index]) == "---" || bare(lines[index]) == "..." {
            return index + 1
        }
        return nil
    }

    /// 1-based line number at which each block begins once the blocks are
    /// joined by a blank line — which is exactly the string `MarkdownRenderer`
    /// hands to cmark. Pairs with `blockIndex(forLine:startLines:)` to turn a
    /// parsed node's source line back into the block it came from.
    static func startLines(joining blocks: [String]) -> [Int] {
        var starts: [Int] = []
        starts.reserveCapacity(blocks.count)
        var line = 1
        for block in blocks {
            starts.append(line)
            line += block.components(separatedBy: "\n").count + 1
        }
        return starts
    }

    /// Index of the block containing the given 1-based source line, or nil
    /// when the line precedes every block (or there are no blocks).
    static func blockIndex(forLine line: Int, startLines: [Int]) -> Int? {
        guard let first = startLines.first, line >= first else { return nil }
        var low = 0
        var high = startLines.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if startLines[mid] <= line {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return low
    }
}
