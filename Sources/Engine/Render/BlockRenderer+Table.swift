import AppKit
import cmark_gfm
import cmark_gfm_extensions

extension BlockRenderer {

    func renderTable(_ node: CMarkNode, into result: NSMutableAttributedString) {
        let rows = node.children.map { Array($0.children) }
        // GFM gives every row as many cells as the header.
        guard let columnCount = rows.first?.count, columnCount > 0 else { return }
        let alignments = columnAlignments(of: node, count: columnCount)

        let table = NSTextTable()
        table.numberOfColumns = columnCount
        table.setContentWidth(100, type: .percentageValueType)
        table.hidesEmptyCells = false

        for (rowIndex, row) in rows.enumerated() {
            let isHeader = rowIndex == 0
            for (column, cell) in row.prefix(columnCount).enumerated() {
                let style = NSMutableParagraphStyle()
                style.alignment = alignments[column]
                style.textBlocks = [cellBlock(in: table, row: rowIndex, column: column)]

                let text = NSMutableAttributedString()
                inline.render(cell.children, style: isHeader ? .tableHeader(theme) : .body(theme), into: text)
                // A cell is a paragraph, so it has to end like one.
                if text.trailingNewlineCount == 0 { text.append(NSAttributedString(string: "\n")) }
                text.addAttribute(.paragraphStyle, value: style, range: text.fullRange)
                result.append(text)
            }
        }
        result.endBlock()
    }

    private func cellBlock(in table: NSTextTable, row: Int, column: Int) -> NSTextTableBlock {
        let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
        if row == 0 {
            block.backgroundColor = theme.tableHeaderBackgroundColor
        } else if row.isMultiple(of: 2) {
            block.backgroundColor = theme.tableRowAlternateBackgroundColor
        }
        block.setBorderColor(theme.tableBorderColor)
        block.setWidth(0.5, type: .absoluteValueType, for: .border)
        block.setPadding(horizontal: 10, vertical: 6)
        return block
    }

    /// What the `:--`, `:-:` and `--:` in the delimiter row ask for.
    private func columnAlignments(of table: CMarkNode, count: Int) -> [NSTextAlignment] {
        guard let letters = cmark_gfm_extensions_get_table_alignments(table) else {
            return Array(repeating: .natural, count: count)
        }
        return (0..<count).map { column in
            switch letters[column] {
            case UInt8(ascii: "l"): return .left
            case UInt8(ascii: "c"): return .center
            case UInt8(ascii: "r"): return .right
            default: return .natural
            }
        }
    }
}
