import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let themes = ThemeManager.shared
    private lazy var windows = WindowManager(themes: themes)
    private lazy var settings = SettingsWindowController(themes: themes)
    private let recentDocuments = RecentDocumentsMenu()

    /// What macOS asked to open before the app was ready.
    private var pendingURLs: [URL] = []
    private var didFinishLaunching = false

    // MARK: - Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        FontRegistrar.registerBundledFonts()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MenuBuilder.buildMainMenu(recentDocuments: recentDocuments)
        // An app built without a nib does not come to the front by itself.
        NSApp.activate()
        didFinishLaunching = true

        if pendingURLs.isEmpty {
            reopenLastDocument()
        } else {
            open(pendingURLs)
            pendingURLs.removeAll()
        }
        QuickLookLaunchCheck.run()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !windows.hasWindows { reopenLastDocument() }
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { false }

    // MARK: - Opening

    /// Finder, Open With, drag and drop, and the `mrkd` command all arrive
    /// here. Any file is accepted, because the user chose it. `FileReader`
    /// says so when it is not text.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard didFinishLaunching else {
            pendingURLs += urls
            return
        }
        open(urls)
        NSApp.activate()
    }

    private func open(_ urls: [URL]) {
        for url in urls {
            if StdinCapsule.isCapsule(url, homeDirectory: .homeDirectory) {
                openStandardInput(url)
            } else {
                windows.openFile(url)
            }
        }
    }

    /// Markdown piped to the `mrkd` command arrives as a file in mrkd's cache
    /// folder. It is text, not a document on disk.
    private func openStandardInput(_ capsule: URL) {
        do {
            let markdown = try String(contentsOf: capsule, encoding: .utf8)
            try FileManager.default.removeItem(at: capsule)
            windows.openText(markdown, title: "stdin")
        } catch {
            // The file stays where it is, so the piped text is not lost.
            let alert = NSAlert()
            alert.messageText = "Couldn’t read the piped Markdown"
            alert.informativeText = "\(error.localizedDescription)\n\n\(capsule.path)"
            alert.runModal()
        }
    }

    /// Something to look at rather than an empty app.
    private func reopenLastDocument() {
        if let url = RecentDocuments.mostRecent(
            from: NSDocumentController.shared.recentDocumentURLs,
            isOpenable: RecentDocuments.isOpenableFile
        ) {
            windows.openFile(url)
        } else {
            openDocument(nil)
        }
    }

    // MARK: - Menu actions

    @objc func showSettings(_ sender: Any?) {
        settings.showWindow(sender)
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = MarkdownFile.extensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose a Markdown file to view"
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach { windows.openFile($0) }
    }

    @objc func openFromClipboard(_ sender: Any?) {
        guard let markdown = NSPasteboard.general.string(forType: .string), !markdown.isEmpty else {
            NSSound.beep()
            return
        }
        windows.openText(markdown, title: "Clipboard")
    }

    @objc func openRecentDocument(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        windows.openFile(url)
    }

    @objc func showHelp(_ sender: Any?) {
        NSWorkspace.shared.open(URL(string: "https://github.com/jahala/mrkd#readme")!)
    }
}
