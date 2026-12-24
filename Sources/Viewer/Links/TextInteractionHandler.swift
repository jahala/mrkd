import AppKit

/// What the reader does to the text: click a link, select, or open the
/// context menu.
final class TextInteractionHandler: NSObject, NSTextViewDelegate {

    /// Called with the link as it is written in the document.
    var onOpenLink: ((String) -> Void)?
    var onSelectionChange: ((_ isEmpty: Bool) -> Void)?

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let link = link as? String else { return false }
        onOpenLink?(link)
        return true
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard let textView = notification.object as? NSTextView else { return }
        onSelectionChange?(textView.selectedRange().length == 0)
    }

    // MARK: - Context menu

    /// Built from scratch. The menu NSTextView offers is for editing, and its
    /// submenus log warnings when they are taken out one by one.
    func textView(_ textView: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        let menu = NSMenu()
        let selection = (textView.string as NSString).substring(with: textView.selectedRange())

        if !selection.isEmpty {
            menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "")
        }
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "")

        if let link = link(at: charIndex, in: textView) {
            menu.addItem(.separator())
            addItem("Open Link", #selector(openLink(_:)), link, to: menu)
            addItem("Copy Link", #selector(copyLink(_:)), link, to: menu)
        }
        if !selection.isEmpty {
            menu.addItem(.separator())
            addItem("Search with Google", #selector(searchWithGoogle(_:)), selection, to: menu)
            menu.addItem(.separator())
            menu.addItem(NSSharingServicePicker(items: [selection]).standardShareMenuItem)
        }
        return menu
    }

    private func addItem(_ title: String, _ action: Selector, _ text: String, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = text
    }

    private func link(at index: Int, in textView: NSTextView) -> String? {
        guard let text = textView.textStorage, index < text.length else { return nil }
        return text.attribute(.link, at: index, effectiveRange: nil) as? String
    }

    @objc private func openLink(_ sender: NSMenuItem) {
        guard let link = sender.representedObject as? String else { return }
        onOpenLink?(link)
    }

    @objc private func copyLink(_ sender: NSMenuItem) {
        guard let link = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link, forType: .string)
    }

    @objc private func searchWithGoogle(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String, let url = Self.searchURL(for: text) else { return }
        NSWorkspace.shared.open(url)
    }

    static func searchURL(for text: String) -> URL? {
        // `&`, `=` and `+` are allowed in a query but mean something there.
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+"))
        return text.addingPercentEncoding(withAllowedCharacters: allowed)
            .flatMap { URL(string: "https://www.google.com/search?q=\($0)") }
    }
}
