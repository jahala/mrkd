import AppKit

/// Tells the reader their file is gone.
///
/// Edits need no banner, because the document reloads itself. A deleted file
/// is the one change with nothing to show.
final class DeletedFileBanner: NSView {

    static let height: CGFloat = 32

    private let onDismiss: () -> Void

    init(fileName: String, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        // Any size that fits the text. At zero its own constraints conflict
        // until the first layout.
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: Self.height))
        wantsLayer = true

        let label = NSTextField(labelWithString: "File has been deleted: \(fileName)")
        label.font = .systemFont(ofSize: 12)
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let button = NSButton(title: "Dismiss", target: self, action: #selector(dismiss))
        button.controlSize = .small
        button.isBordered = false
        button.setAccessibilityLabel("Dismiss notification")

        let stack = NSStackView(views: [label, button])
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        setAccessibilityRole(.group)
        setAccessibilityLabel("File deleted notification")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
    }

    @objc private func dismiss() {
        onDismiss()
    }
}
