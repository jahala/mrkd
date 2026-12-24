import AppKit

/// VoiceOver's Headings rotor: jump from one heading to the next.
final class HeadingRotor: NSObject, NSAccessibilityCustomRotorItemSearchDelegate {

    private weak var textView: NSTextView?

    /// The rotor keeps only a weak reference to its delegate, so the caller
    /// keeps this object.
    init(textView: NSTextView) {
        self.textView = textView
        super.init()
        textView.setAccessibilityCustomRotors([NSAccessibilityCustomRotor(label: "Headings", itemSearchDelegate: self)])
    }

    func rotor(
        _ rotor: NSAccessibilityCustomRotor,
        resultFor search: NSAccessibilityCustomRotor.SearchParameters
    ) -> NSAccessibilityCustomRotor.ItemResult? {
        guard let textView, let text = textView.textStorage,
              let range = Self.heading(
                  in: text,
                  from: search.currentItem?.targetRange,
                  forward: search.searchDirection == .next,
                  matching: search.filterString
              ) else { return nil }
        let result = NSAccessibilityCustomRotor.ItemResult(targetElement: textView)
        result.targetRange = range
        result.customLabel = (text.string as NSString).substring(with: range)
        return result
    }

    /// The nearest heading after or before `current`, or from the start or
    /// the end of the document when there is no current one.
    static func heading(
        in text: NSAttributedString,
        from current: NSRange?,
        forward: Bool,
        matching filter: String
    ) -> NSRange? {
        let area: NSRange
        if forward {
            let start = current.map(NSMaxRange) ?? 0
            area = NSRange(location: start, length: max(0, text.length - start))
        } else {
            area = NSRange(location: 0, length: current?.location ?? text.length)
        }
        var found: NSRange?
        text.enumerateAttribute(
            .accessibilityHeadingLevel, in: area, options: forward ? [] : .reverse
        ) { level, range, stop in
            guard level != nil else { return }
            let title = (text.string as NSString).substring(with: range)
            guard filter.isEmpty || title.localizedCaseInsensitiveContains(filter) else { return }
            found = range
            stop.pointee = true
        }
        return found
    }
}
