import AppKit

/// One titled part of the Settings window.
@MainActor
protocol SettingsSection: AnyObject {
    var title: String { get }
    var content: NSView { get }
    /// A line under the content, hidden until it has something to say.
    var note: NSTextField? { get }

    /// The window is about to be shown. The time to check anything that can
    /// have changed outside mrkd.
    func willAppear()
    /// A theme, font or width changed, here or elsewhere.
    func settingsDidChange()
}

extension SettingsSection {
    var note: NSTextField? { nil }
    func willAppear() {}
    func settingsDidChange() {}

    /// Shows a checked status in its row: the word, the button that acts on
    /// it, and the note under the group.
    func show(_ row: SettingsStatus, details: String, in status: SettingsStatusView, button: NSButton) {
        status.show(row.text, tone: row.tone, details: details)
        button.title = row.action ?? ""
        button.isHidden = row.action == nil
        button.isEnabled = true
        note?.stringValue = row.note ?? ""
        note?.isHidden = row.note == nil
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {

    private let themeSection: ThemeSection
    private let sections: [any SettingsSection]
    private var themeObserver: NSObjectProtocol?

    init(themes: ThemeManager) {
        themeSection = ThemeSection(themes: themes)
        sections = [themeSection, TextSection(themes: themes), CommandLineSection(), QuickLookSection()]
        super.init(window: NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        ))
        window?.title = "Settings"
        window?.isReleasedWhenClosed = false
        window?.contentView = SettingsForm.page(sections.map {
            SettingsForm.section(title: $0.title, content: $0.content, note: $0.note)
        })

        themeObserver = NotificationCenter.default.addObserver(
            forName: ThemeManager.themeDidChangeNotification, object: themes, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sections.forEach { $0.settingsDidChange() } }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    deinit {
        if let themeObserver { NotificationCenter.default.removeObserver(themeObserver) }
    }

    /// Over the document window in front, or in the middle of the screen.
    override func showWindow(_ sender: Any?) {
        guard let window else { return }
        if !window.isVisible {
            window.center()
            if let front = NSApp.orderedWindows.first(where: { $0.isVisible && $0 !== window }) {
                window.setFrameOrigin(NSPoint(
                    x: front.frame.midX - window.frame.width / 2,
                    y: front.frame.midY - window.frame.height / 2
                ))
            }
        }
        sections.forEach { $0.willAppear() }
        super.showWindow(sender)
        window.makeFirstResponder(themeSection.picker)
    }
}
