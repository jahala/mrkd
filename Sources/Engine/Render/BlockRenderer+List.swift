import AppKit
import cmark_gfm
import cmark_gfm_extensions

extension BlockRenderer {

    func renderList(_ list: CMarkNode, depth: Int, into result: NSMutableAttributedString) {
        let isOrdered = cmark_node_get_list_type(list) == CMARK_ORDERED_LIST
        let firstNumber = Int(cmark_node_get_list_start(list))
        for (index, item) in list.children.enumerated() {
            let marker: ListMarker
            if item.typeName == "tasklist" {
                marker = .task(isDone: cmark_gfm_extensions_get_tasklist_item_checked(item))
            } else {
                marker = isOrdered ? .number(firstNumber + index) : .bullet
            }
            renderItem(item, marker: marker, depth: depth, into: result)
        }
    }

    private func renderItem(
        _ item: CMarkNode,
        marker: ListMarker,
        depth: Int,
        into result: NSMutableAttributedString
    ) {
        let indent = ListIndent(depth: depth)
        var attributes = theme.bodyAttributes
        attributes[.paragraphStyle] = indent.markerLine
        if marker == .bullet {
            // Slightly larger, and nudged down to sit level with the text.
            attributes[.font] = theme.font(size: theme.baseFontSize * 1.15, weight: .regular)
            attributes[.baselineOffset] = -0.5
        }
        result.append(NSAttributedString(string: marker.text + "\t", attributes: attributes))

        var isOnMarkerLine = true
        for child in item.children {
            let start = result.length
            switch BlockKind(child) {
            case .paragraph:
                inline.render(child.children, style: .body(theme), into: result)
                result.append(NSAttributedString(string: "\n"))
                result.addAttribute(
                    .paragraphStyle, value: isOnMarkerLine ? indent.markerLine : indent.followingLine,
                    range: NSRange(location: start, length: result.length - start)
                )
            case .list:
                if isOnMarkerLine { result.append(NSAttributedString(string: "\n", attributes: attributes)) }
                renderList(child, depth: depth + 1, into: result)
            default:
                // Code, quotes and tables draw their own boxes, so they are
                // moved in as a whole rather than given the list's indents.
                if isOnMarkerLine { result.append(NSAttributedString(string: "\n", attributes: attributes)) }
                let boxStart = result.length
                render(child, into: result)
                result.wrapParagraphs(
                    in: NSRange(location: boxStart, length: result.length - boxStart),
                    with: indent.box
                )
            }
            isOnMarkerLine = false
        }
        // An item with nothing in it still ends its line.
        if isOnMarkerLine { result.append(NSAttributedString(string: "\n", attributes: attributes)) }
    }
}

private enum ListMarker: Equatable {
    case bullet
    case number(Int)
    case task(isDone: Bool)

    /// The boxes ask for their text form. A ticked one is an emoji otherwise,
    /// wider than the empty one and in colours of its own.
    var text: String {
        switch self {
        case .bullet: return "\u{2022}"
        case .number(let number): return "\(number)."
        case .task(let isDone): return isDone ? "\u{2611}\u{FE0E}" : "\u{2610}\u{FE0E}"
        }
    }
}

/// Where an item's marker and text start at a given depth.
private struct ListIndent {
    let markerLine: NSParagraphStyle
    let followingLine: NSParagraphStyle
    /// Holds a block that draws its own box, moved in to line up with the text.
    let box: NSTextBlock

    init(depth: Int) {
        let markerX = CGFloat(depth) * 24
        let textX = markerX + 18

        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.paragraphSpacing = 2
        style.tabStops = [NSTextTab(textAlignment: .left, location: textX)]
        style.defaultTabInterval = 36
        style.firstLineHeadIndent = markerX
        style.headIndent = textX
        markerLine = style

        let following = style.mutableCopy() as! NSMutableParagraphStyle
        following.firstLineHeadIndent = textX
        followingLine = following

        box = NSTextBlock()
        box.setValue(100, type: .percentageValueType, for: .width)
        box.setWidth(textX, type: .absoluteValueType, for: .padding, edge: .minX)
    }
}
