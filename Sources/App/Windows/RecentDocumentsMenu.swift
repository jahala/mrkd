import AppKit

/// The Open Recent menu. AppKit only fills one that came from a nib, so mrkd
/// fills its own each time it opens.
@MainActor
final class RecentDocumentsMenu: NSObject, NSMenuDelegate {

    private let recentURLs: @MainActor () -> [URL]

    init(recentURLs: @escaping @MainActor () -> [URL] = { NSDocumentController.shared.recentDocumentURLs }) {
        self.recentURLs = recentURLs
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = recentURLs()
        for url in urls {
            let item = menu.addItem(
                withTitle: url.lastPathComponent,
                action: #selector(AppDelegate.openRecentDocument(_:)),
                keyEquivalent: ""
            )
            item.representedObject = url
            item.toolTip = url.path
        }
        if !urls.isEmpty { menu.addItem(.separator()) }
        menu.addItem(
            withTitle: "Clear Menu",
            action: urls.isEmpty ? nil : #selector(NSDocumentController.clearRecentDocuments(_:)),
            keyEquivalent: ""
        )
    }
}
