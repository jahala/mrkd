import Foundation
import cmark_gfm
import cmark_gfm_extensions

typealias CMarkNode = UnsafeMutablePointer<cmark_node>

/// A document parsed by cmark, with what mrkd took out of the source first.
/// Owns the parse tree and frees it.
final class ParsedMarkdown {

    let root: CMarkNode
    /// Every formula, in the order their placeholders number them.
    let math: [MathSpan]
    let layout: SourceLayout

    /// Where each source block starts in the text cmark parsed, and where
    /// each agent tag pair opens and closes. This is how a parsed node finds
    /// its way back to the markdown.
    struct SourceLayout {
        let startLines: [Int]
        /// Tag pairs, by the line their opening tag is on.
        let tagPairs: [Int: AgentTags.Pair]
    }

    init(_ markdown: String) {
        // Splitting first keeps math and typography out of fenced code. Math
        // comes out before smartening: a formula is not prose.
        var split = BlockSplitter.split(markdown)
        if BlockSplitter.frontMatterLineCount(in: markdown) != nil {
            split[0] = Self.fencedFrontMatter(split[0])
        }
        // Paired before smartening, which would curl an attribute's quotes.
        // `split` gives each paired tag a block of its own, so pairing its
        // blocks finds the pairs it found in the lines.
        let tagPairs = AgentTags.pairs(in: split)

        var math: [MathSpan] = []
        let blocks = split.map { block -> String in
            let (source, spans) = MathSpanScanner.extract(from: block, firstIndex: math.count)
            math.append(contentsOf: spans)
            return smartenMarkdown(source)
        }

        let startLines = BlockSplitter.startLines(joining: blocks)
        self.math = math
        layout = SourceLayout(
            startLines: startLines,
            tagPairs: Dictionary(tagPairs.map { (startLines[$0.open], $0) }, uniquingKeysWith: { first, _ in first })
        )
        root = Self.parse(blocks.joined(separator: "\n\n"))
    }

    deinit {
        cmark_node_free(root)
    }

    private static let registerExtensions: Void = cmark_gfm_core_extensions_ensure_registered()

    private static func parse(_ source: String) -> CMarkNode {
        _ = registerExtensions
        // cmark returns null only when it cannot allocate, and then it has
        // already ended the process itself.
        let parser = cmark_parser_new(CMARK_OPT_DEFAULT | CMARK_OPT_UNSAFE)!
        defer { cmark_parser_free(parser) }
        for name in ["table", "autolink", "strikethrough", "tasklist", "tagfilter"] {
            if let syntax = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, syntax)
            }
        }
        cmark_parser_feed(parser, source, source.utf8.count)
        return cmark_parser_finish(parser)!
    }

    /// Front matter as a fenced YAML block, so it shows as what it is rather
    /// than as a rule and a run-on paragraph.
    ///
    /// Only the two delimiter lines change, so every later block keeps its
    /// start line. The fence is longer than any run of backticks that opens a
    /// line inside, so no YAML line can close it early.
    private static func fencedFrontMatter(_ block: String) -> String {
        let body = block.components(separatedBy: "\n").dropFirst().dropLast()
        let longestRun = body.map { $0.drop(while: { $0 == " " }).prefix(while: { $0 == "`" }).count }.max() ?? 0
        let fence = String(repeating: "`", count: max(3, longestRun + 1))
        return ([fence + "yaml"] + body + [fence]).joined(separator: "\n")
    }
}

// MARK: - Reading nodes

extension UnsafeMutablePointer where Pointee == cmark_node {

    var type: cmark_node_type { cmark_node_get_type(self) }

    /// Names GFM's node types, which have no constants in Swift.
    var typeName: String { cmark_node_get_type_string(self).map { String(cString: $0) } ?? "" }

    var literal: String { cmark_node_get_literal(self).map { String(cString: $0) } ?? "" }

    var url: String { cmark_node_get_url(self).map { String(cString: $0) } ?? "" }

    var title: String { cmark_node_get_title(self).map { String(cString: $0) } ?? "" }

    var startLine: Int { Int(cmark_node_get_start_line(self)) }

    var next: CMarkNode? { cmark_node_next(self) }

    var children: some Sequence<CMarkNode> {
        sequence(first: cmark_node_first_child(self), next: { $0.map { cmark_node_next($0) } ?? nil })
            .lazy.prefix(while: { $0 != nil }).map { $0! }
    }

    /// The words in this node and everything under it.
    var plainText: String {
        switch type {
        case CMARK_NODE_TEXT, CMARK_NODE_CODE: return literal
        case CMARK_NODE_SOFTBREAK, CMARK_NODE_LINEBREAK: return " "
        default: return children.map(\.plainText).joined()
        }
    }
}
