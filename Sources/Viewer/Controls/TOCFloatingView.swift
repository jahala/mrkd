import AppKit

/// The contents sidebar: the document's headings, with the one the reader is
/// under highlighted. It has no background and floats beside the column.
final class TOCFloatingView: NSView {

    var entries: [TOCEntry] = [] {
        didSet { if entries != oldValue { rebuildRows() } }
    }

    var theme: Theme {
        didSet { applyTheme() }
    }

    var activeEntry: TOCEntry? {
        didSet {
            guard activeEntry != oldValue else { return }
            for (entry, row) in rows { row.isActive = entry == activeEntry }
            scrollToActiveRow()
        }
    }

    var onSelect: ((TOCEntry) -> Void)?

    private let headerLabel = NSTextField(labelWithString: "")
    private let scrollView = NSScrollView()
    private let stackView = NSStackView()
    private let emptyLabel = NSTextField(labelWithString: "No headings")
    private var rows: [TOCEntry: TOCRowView] = [:]

    init(theme: Theme) {
        self.theme = theme
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setupViews()
        applyTheme()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    /// On the next turn of the run loop, when new rows have been laid out.
    private func scrollToActiveRow() {
        guard let activeEntry, let row = rows[activeEntry] else { return }
        DispatchQueue.main.async { row.scrollToVisible(row.bounds) }
    }

    private func setupViews() {
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerLabel)

        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 0
        stackView.distribution = .fill

        // Flipped clip view so the row stack anchors to the visual TOP of the
        // scroll area. NSClipView is unflipped by default — without this,
        // a short row list (fewer entries than fill the height) sinks to the
        // bottom of the scrollView's empty space.
        let clipView = FlippedClipView()
        clipView.documentView = stackView
        clipView.drawsBackground = false
        stackView.translatesAutoresizingMaskIntoConstraints = false

        scrollView.contentView = clipView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        emptyLabel.font = .systemFont(ofSize: 12)
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            headerLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            headerLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            headerLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),

            scrollView.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stackView.topAnchor.constraint(equalTo: clipView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    private func applyTheme() {
        headerLabel.attributedStringValue = NSAttributedString(string: "ON THIS PAGE", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: theme.blockquoteColor,
            .kern: 0.6,
        ])
        emptyLabel.textColor = theme.blockquoteColor
        rebuildRows()
    }

    private func rebuildRows() {
        rows.values.forEach { $0.removeFromSuperview() }
        rows.removeAll()
        scrollView.isHidden = entries.isEmpty
        emptyLabel.isHidden = !entries.isEmpty

        for entry in entries {
            let row = TOCRowView(entry: entry, theme: theme) { [weak self] in self?.onSelect?(entry) }
            row.isActive = entry == activeEntry
            rows[entry] = row
            stackView.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }
    }
}

private final class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}

private final class TOCRowView: NSView {

    var isActive: Bool = false {
        didSet {
            guard isActive != oldValue else { return }
            updateAppearance()
        }
    }

    private let entry: TOCEntry
    private let theme: Theme
    private let onClick: () -> Void

    private let titleField: NSTextField
    private let stripeLayer = CALayer()
    private var isHovered = false

    init(entry: TOCEntry, theme: Theme, onClick: @escaping () -> Void) {
        self.entry = entry
        self.theme = theme
        self.onClick = onClick
        titleField = NSTextField(labelWithString: entry.text)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setupViews()
        updateAppearance()

        // One button per heading for VoiceOver, instead of loose text.
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(entry.text)
        titleField.setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    private func setupViews() {
        wantsLayer = true

        let indent = CGFloat(entry.level - 1) * 14

        titleField.font = entry.level == 1
            ? .systemFont(ofSize: 12, weight: .semibold)
            : .systemFont(ofSize: 12, weight: .regular)
        titleField.lineBreakMode = .byTruncatingTail
        titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleField)

        layer?.addSublayer(stripeLayer)

        NSLayoutConstraint.activate([
            titleField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: indent + 14),
            titleField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            titleField.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 24),
        ])

        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func layout() {
        super.layout()
        stripeLayer.frame = CGRect(x: 0, y: 0, width: 2, height: bounds.height)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    private func updateAppearance() {
        stripeLayer.isHidden = !isHovered && !isActive
        let stripeAlpha: CGFloat = isActive ? 0.8 : 0.5
        stripeLayer.backgroundColor = theme.accentColor.withAlphaComponent(stripeAlpha).cgColor

        let bgAlpha: CGFloat = {
            switch (isActive, isHovered) {
            case (true, true):   return 0.10
            case (true, false):  return 0.04
            case (false, true):  return 0.06
            case (false, false): return 0
            }
        }()
        layer?.backgroundColor = bgAlpha == 0
            ? nil
            : theme.accentColor.withAlphaComponent(bgAlpha).cgColor

        titleField.textColor = isActive
            ? theme.accentColor
            : (entry.level == 1 ? theme.textColor : theme.blockquoteColor)
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
