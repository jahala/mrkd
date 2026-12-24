import AppKit

/// The document windows: one per file, plus one for each piece of text that
/// has no file behind it.
@MainActor
final class WindowManager: NSObject, NSWindowDelegate {

    private let themes: ThemeManager
    private var windows: [NSWindow] = []
    private var themeObserver: NSObjectProtocol?

    init(themes: ThemeManager) {
        self.themes = themes
        super.init()
        themeObserver = NotificationCenter.default.addObserver(
            forName: ThemeManager.themeDidChangeNotification, object: themes, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMinimumSizes() }
        }
    }

    deinit {
        if let themeObserver { NotificationCenter.default.removeObserver(themeObserver) }
    }

    var hasWindows: Bool { !windows.isEmpty }

    /// Shows `url`, in the window that already has it if there is one.
    func openFile(_ url: URL, heading: String? = nil) {
        NSDocumentController.shared.noteNewRecentDocumentURL(url)

        if let window = window(showing: url) {
            window.makeKeyAndOrderFront(nil)
            if let heading { (window.contentViewController as? MarkdownViewController)?.goToHeading(heading) }
            return
        }
        let controller = MarkdownViewController(fileURL: url, themes: themes)
        controller.onOpenDocument = { [weak self] in self?.openFile($0, heading: $1) }
        if let heading { controller.goToHeading(heading) }
        show(controller, title: url.lastPathComponent, representing: url)
    }

    /// Shows markdown with no file behind it. The title says where it came
    /// from.
    func openText(_ markdown: String, title: String) {
        let controller = MarkdownViewController(markdownString: markdown, themes: themes)
        controller.onOpenDocument = { [weak self] in self?.openFile($0, heading: $1) }
        show(controller, title: title, representing: nil)
    }

    // MARK: - Windows

    private func show(_ controller: MarkdownViewController, title: String, representing url: URL?) {
        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = title
        window.representedURL = url
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.minSize = WindowSizer.minimumSize(for: themes.currentTheme)
        window.delegate = self

        // Placed after it has its content, because setting that resizes it.
        window.contentViewController = controller
        placeOnCursorDisplay(window)
        window.makeKeyAndOrderFront(nil)
        windows.append(window)
    }

    private func window(showing url: URL) -> NSWindow? {
        let key = DocumentIdentity.key(for: url)
        return windows.first { $0.representedURL.map(DocumentIdentity.key) == key }
    }

    /// Sizes the window for the display under the mouse pointer and centres
    /// it there. Size and position come from the same display: sized for one
    /// and shown on another, a window looks too small or too big.
    private func placeOnCursorDisplay(_ window: NSWindow) {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main ?? screens.first else { return }
        let area = screen.visibleFrame
        window.setContentSize(WindowSizer.defaultSize(visible: area.size, readingWidth: themes.readingWidth))
        window.setFrameOrigin(NSPoint(
            x: area.midX - window.frame.width / 2,
            y: area.midY - window.frame.height / 2
        ))
    }

    private func updateMinimumSizes() {
        let size = WindowSizer.minimumSize(for: themes.currentTheme)
        windows.forEach { $0.minSize = size }
    }

    func windowWillClose(_ notification: Notification) {
        windows.removeAll { $0 === notification.object as? NSWindow }
    }
}
