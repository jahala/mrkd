import AppKit

/// The themes as cards, each with a sample of text in that theme, and a card
/// to import one. One stop for the keyboard: the arrow keys move between the
/// cards, Return or Space picks one.
@MainActor
final class ThemePickerGridView: NSView {

    private static let columns = 3
    private static let spacing: CGFloat = 12
    private static let cardHeight: CGFloat = 140
    /// Three cards and their gaps are as wide as the groups below them, so
    /// the edges line up.
    private static let cardWidth =
        (SettingsForm.contentWidth - CGFloat(columns - 1) * spacing) / CGFloat(columns)

    var onImportTheme: (() -> Void)?

    private let themes: ThemeManager
    private var cards: [Card] = []
    private var themeNames: [String] = []
    private var focusedIndex = 0
    private var hasKeyboardFocus = false

    init(themes: ThemeManager) {
        self.themes = themes
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel("Theme")
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    /// Shows the themes there are now and which one is in use.
    func reload() {
        if themes.themeNames != themeNames {
            themeNames = themes.themeNames
            rebuildCards()
        }
        focusedIndex = themeNames.firstIndex(of: themes.selectedThemeName) ?? 0
        updateCards()
    }

    private func rebuildCards() {
        // Take the grid's own constraints with the cards they placed.
        removeConstraints(constraints)
        cards.forEach { $0.removeFromSuperview() }
        cards = themeNames.map { name in
            ThemeCard(name: name, themes: themes) { [themes] in themes.selectedThemeName = name }
        }
        cards.append(ImportCard { [weak self] in self?.onImportTheme?() })

        let rows = (cards.count + Self.columns - 1) / Self.columns
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: SettingsForm.contentWidth),
            heightAnchor.constraint(equalToConstant:
                CGFloat(rows) * Self.cardHeight + CGFloat(rows - 1) * Self.spacing),
        ])
        for (index, card) in cards.enumerated() {
            card.translatesAutoresizingMaskIntoConstraints = false
            addSubview(card)
            let x = CGFloat(index % Self.columns) * (Self.cardWidth + Self.spacing)
            let y = CGFloat(index / Self.columns) * (Self.cardHeight + Self.spacing)
            NSLayoutConstraint.activate([
                card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: x),
                card.topAnchor.constraint(equalTo: topAnchor, constant: y),
                card.widthAnchor.constraint(equalToConstant: Self.cardWidth),
                card.heightAnchor.constraint(equalToConstant: Self.cardHeight),
            ])
        }
    }

    private func updateCards() {
        for (index, card) in cards.enumerated() {
            card.isSelected = index < themeNames.count && themeNames[index] == themes.selectedThemeName
            card.isFocused = hasKeyboardFocus && index == focusedIndex
        }
    }

    // MARK: - Keyboard

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        hasKeyboardFocus = true
        updateCards()
        return true
    }

    override func resignFirstResponder() -> Bool {
        hasKeyboardFocus = false
        updateCards()
        return true
    }

    override func keyDown(with event: NSEvent) { interpretKeyEvents([event]) }
    override func moveLeft(_ sender: Any?) { moveFocus(by: -1) }
    override func moveRight(_ sender: Any?) { moveFocus(by: 1) }
    override func moveUp(_ sender: Any?) { moveFocus(by: -Self.columns) }
    override func moveDown(_ sender: Any?) { moveFocus(by: Self.columns) }
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }
    override func insertNewline(_ sender: Any?) { cards[focusedIndex].press() }

    override func insertText(_ insertString: Any) {
        if insertString as? String == " " { cards[focusedIndex].press() }
    }

    private func moveFocus(by step: Int) {
        guard cards.indices.contains(focusedIndex + step) else { return }
        focusedIndex += step
        updateCards()
    }
}

// MARK: - Cards

/// A rounded card that acts as one button.
@MainActor
private class Card: NSView {

    let press: () -> Void

    var isSelected = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isSelected)
        }
    }

    var isFocused = false {
        didSet { if isFocused != oldValue { needsDisplay = true } }
    }

    init(label: String, role: NSAccessibility.Role, press: @escaping () -> Void) {
        self.press = press
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        setAccessibilityElement(true)
        setAccessibilityRole(role)
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    /// The card takes every click on it, not the sample text inside.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) != nil ? self : nil
    }

    override func mouseDown(with event: NSEvent) { press() }

    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }

    func outline(inset: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), xRadius: 8, yRadius: 8)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isFocused else { return }
        NSGraphicsContext.saveGraphicsState()
        NSFocusRingPlacement.only.set()
        outline(inset: 2).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

/// One theme: its name over a sample of markdown.
@MainActor
private final class ThemeCard: Card {

    private static let sample = """
    # Heading

    Text with **bold** and `code`.

    ```swift
    let x = 42
    ```
    """
    /// The sample is set smaller than a document, to fit the card.
    private static let sampleScale: CGFloat = 0.6

    private let name: String
    private let themes: ThemeManager
    /// The document's own TextKit 1 stack: the sample has a code block, which
    /// TextKit 2 cannot lay out. It follows the scroll view's width by itself,
    /// rather than waiting for the scroll view to size it.
    private let preview = CodeBorderLayoutManager.makeTextView(containerTracksWidth: true)

    init(name: String, themes: ThemeManager, press: @escaping () -> Void) {
        self.name = name
        self.themes = themes
        super.init(label: name, role: .radioButton, press: press)

        let label = NSTextField(labelWithString: name)
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        preview.autoresizingMask = [.width]
        preview.isVerticallyResizable = true
        preview.isEditable = false
        preview.isSelectable = false
        preview.textContainerInset = NSSize(width: 4, height: 4)

        let scrollView = NSScrollView()
        scrollView.documentView = preview
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        for view in [label, scrollView] {
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            scrollView.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 4),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
        renderPreview()
    }

    /// Some themes have a light and a dark version.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        renderPreview()
    }

    private func renderPreview() {
        guard let theme = themes.theme(named: name) else { return }
        let sample = NSMutableAttributedString(attributedString: MarkdownRenderer.render(Self.sample, theme: theme))
        sample.enumerateAttribute(.font, in: sample.fullRange) { value, range, _ in
            guard let font = value as? NSFont,
                  let smaller = NSFont(descriptor: font.fontDescriptor, size: font.pointSize * Self.sampleScale)
            else { return }
            sample.addAttribute(.font, value: smaller, range: range)
        }
        preview.textStorage?.setAttributedString(sample)
        preview.backgroundColor = theme.backgroundColor
    }

    override func draw(_ dirtyRect: NSRect) {
        let width: CGFloat = isSelected ? 2 : 1
        let border = outline(inset: width / 2)
        border.lineWidth = width
        (isSelected ? NSColor.controlAccentColor : .separatorColor).setStroke()
        border.stroke()
        super.draw(dirtyRect)
    }
}

@MainActor
private final class ImportCard: Card {

    init(press: @escaping () -> Void) {
        super.init(label: "Import Theme\u{2026}", role: .button, press: press)
    }

    override func draw(_ dirtyRect: NSRect) {
        let border = outline(inset: 2)
        border.lineWidth = 1.5
        border.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.tertiaryLabelColor.setStroke()
        border.stroke()

        let plus = text("+", .systemFont(ofSize: 32, weight: .light))
        let label = text("Import Theme\u{2026}", .systemFont(ofSize: 11, weight: .medium))
        let plusBottom = bounds.midY - plus.size().height / 2
        plus.draw(at: NSPoint(x: bounds.midX - plus.size().width / 2, y: plusBottom + 8))
        label.draw(at: NSPoint(x: bounds.midX - label.size().width / 2, y: plusBottom - 8))
        super.draw(dirtyRect)
    }

    private func text(_ string: String, _ font: NSFont) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor])
    }
}
