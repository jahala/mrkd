import AppKit

final class OpenWithButton: NSView {

    private let button: NSButton
    private let fileURL: URL
    private var isHovered = false

    var theme: Theme {
        didSet { updateColors() }
    }

    /// The part that takes the keyboard and VoiceOver. The view around it
    /// only draws the frame.
    var keyView: NSView { button }

    init(fileURL: URL, theme: Theme) {
        self.fileURL = fileURL
        self.theme = theme

        button = NSButton()
        button.bezelStyle = .texturedRounded
        button.isBordered = false
        button.title = "Open in"
        button.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: "Open in")
        button.imagePosition = .imageTrailing
        button.font = NSFont.systemFont(ofSize: 12, weight: .medium)

        super.init(frame: .zero)

        setupViews()
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1

        addSubview(button)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.target = self
        button.action = #selector(buttonClicked)

        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: topAnchor),
            button.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 26)
        ])

        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))

        button.setAccessibilityHelp("Opens this file in another application")
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateColors()
    }

    private func updateColors() {
        let bgColor: NSColor = isHovered
            ? theme.accentColor.withAlphaComponent(0.15)
            : theme.codeBackgroundColor
        let borderColor: NSColor = isHovered
            ? theme.accentColor.withAlphaComponent(0.5)
            : theme.blockquoteBarColor
        let tint: NSColor = isHovered ? theme.accentColor : theme.textColor

        layer?.backgroundColor = bgColor.cgColor
        layer?.borderColor = borderColor.cgColor
        button.contentTintColor = tint
    }

    // MARK: - Button Action

    @objc private func buttonClicked() {
        let apps = Self.uniqueApps(
            NSWorkspace.shared.urlsForApplications(toOpen: fileURL),
            excluding: Bundle.main.bundleIdentifier,
            bundleIdentifier: { Bundle(url: $0)?.bundleIdentifier }
        )

        let menu = Self.menu(listing: apps)
        for item in menu.items where item.representedObject != nil {
            item.target = self
            item.action = #selector(openWithApp(_:))
        }

        // Show menu below the button
        let location = NSPoint(x: bounds.minX, y: bounds.minY)
        menu.popUp(positioning: nil, at: location, in: self)
    }

    /// The apps to offer, each once. macOS lists every copy it knows of:
    /// old versions, build folders, a second download. Copies share a bundle
    /// identifier, so the first copy of each identifier is kept, in the order
    /// macOS gives. An app without one is told apart by its path. The app the
    /// menu is shown in is left out. In Quick Look, `ownIdentifier` is the
    /// extension's own, so mrkd stays on the list there.
    static func uniqueApps(
        _ apps: [URL],
        excluding ownIdentifier: String?,
        bundleIdentifier: (URL) -> String?
    ) -> [URL] {
        var seen = Set<String>()
        return apps.filter { app in
            let identifier = bundleIdentifier(app)
            if let identifier, identifier == ownIdentifier { return false }
            return seen.insert(identifier ?? app.standardizedFileURL.path).inserted
        }
    }

    /// One item per app, named and with its icon, carrying the app's URL.
    static func menu(listing apps: [URL]) -> NSMenu {
        let menu = NSMenu()
        guard !apps.isEmpty else {
            let item = NSMenuItem(title: "No applications available", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return menu
        }

        let iconSize = NSSize(width: 16, height: 16)
        for appURL in apps {
            let item = NSMenuItem(title: appURL.deletingPathExtension().lastPathComponent, action: nil, keyEquivalent: "")
            item.representedObject = appURL
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            icon.size = iconSize
            item.image = icon
            // From macOS 27, AppKit hides menu item images unless asked. The
            // icons are how people spot the app they want, so ask. Older
            // SDKs lack the property, and apps built with them keep the
            // images AppKit has always shown.
            #if compiler(>=6.4)
            if #available(macOS 27, *) {
                item.preferredImageVisibility = .visible
            }
            #endif
            menu.addItem(item)
        }
        return menu
    }

    @objc private func openWithApp(_ sender: NSMenuItem) {
        guard let appURL = sender.representedObject as? URL else { return }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true

        NSWorkspace.shared.open([fileURL], withApplicationAt: appURL, configuration: configuration) { [weak self] _, error in
            if let error = error {
                DispatchQueue.main.async {
                    self?.showError(error)
                }
            }
        }
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Failed to open file"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
