import AppKit

/// The menu bar. Actions have no target, so AppKit sends each to the document
/// in front, then the app, then the app delegate.
@MainActor
enum MenuBuilder {

    static func buildMainMenu(recentDocuments: NSMenuDelegate) -> NSMenu {
        let window = windowMenu()
        let help = menu("Help", [item("mrkd Help", #selector(AppDelegate.showHelp(_:)), "?")])
        NSApp.windowsMenu = window
        NSApp.helpMenu = help

        let bar = NSMenu()
        for menu in [appMenu(), fileMenu(recentDocuments), editMenu(), viewMenu(), window, help] {
            bar.addItem(submenu(menu))
        }
        return bar
    }

    private static func appMenu() -> NSMenu {
        menu("mrkd", [
            item("About mrkd", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Settings...", #selector(AppDelegate.showSettings(_:)), ","),
            .separator(),
            item("Hide mrkd", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit mrkd", #selector(NSApplication.terminate(_:)), "q"),
        ])
    }

    private static func fileMenu(_ recentDocuments: NSMenuDelegate) -> NSMenu {
        let recent = NSMenu(title: "Open Recent")
        recent.delegate = recentDocuments
        return menu("File", [
            item("Open...", #selector(AppDelegate.openDocument(_:)), "o"),
            item("New from Clipboard", #selector(AppDelegate.openFromClipboard(_:)), "n"),
            submenu(recent),
            .separator(),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])
    }

    private static func editMenu() -> NSMenu {
        menu("Edit", [
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Find...", #selector(MarkdownViewController.showFindBar(_:)), "f"),
            item("Find Next", #selector(MarkdownViewController.findNext(_:)), "g"),
            item("Find Previous", #selector(MarkdownViewController.findPrevious(_:)), "G", [.command, .shift]),
            item("Use Selection for Find", #selector(MarkdownViewController.useSelectionForFind(_:)), "e"),
        ])
    }

    private static func viewMenu() -> NSMenu {
        menu("View", [
            item("Actual Size", #selector(MarkdownViewController.resetFontSize(_:)), "0"),
            item("Zoom In", #selector(MarkdownViewController.increaseFontSize(_:)), "="),
            item("Zoom Out", #selector(MarkdownViewController.decreaseFontSize(_:)), "-"),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
    }

    private static func windowMenu() -> NSMenu {
        menu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
    }

    // MARK: - Parts

    private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        menu.items = items
        return menu
    }

    private static func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}
