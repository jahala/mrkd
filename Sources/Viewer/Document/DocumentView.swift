import AppKit

/// What a document window shows and where: the text in its column, the
/// contents sidebar beside it, the Open in button, and a banner when the
/// file is gone.
@MainActor
final class DocumentView: NSView {

    /// How close to the top and bottom the text and the sidebar come.
    private static let textInset: CGFloat = 40
    private static let sidebarInset: CGFloat = 80

    let scrollView = NSScrollView()
    let textView = CodeBorderLayoutManager.makeTextView(containerTracksWidth: false)
    let sidebar: TOCFloatingView
    /// Rides on the text view, so its marks scroll with the document.
    let gutter = ChangedBlockGutterView(frame: .zero)
    private let openWithButton: OpenWithButton?
    private var banner: DeletedFileBanner?

    /// Called for the find shortcuts. The app leaves this nil: its Edit menu
    /// has them. A Quick Look preview has no menu bar, so it sets this.
    var onFindShortcut: ((NSTextFinder.Action) -> Void)?

    init(fileURL: URL?, theme: Theme) {
        sidebar = TOCFloatingView(theme: theme)
        openWithButton = fileURL.map { OpenWithButton(fileURL: $0, theme: theme) }
        super.init(frame: .zero)
        autoresizingMask = [.width, .height]
        setUpText()
        setUpControls()
        apply(theme)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    private func setUpText() {
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.usesAdaptiveColorMappingForDarkAppearance = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.isGrammarCheckingEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.allowsUndo = false
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.addSubview(gutter)

        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.documentView = textView
        addSubview(scrollView)
    }

    private func setUpControls() {
        // On this view rather than in the scroll view, which has a layout of
        // its own that would move them.
        if let openWithButton {
            addSubview(openWithButton)
            NSLayoutConstraint.activate([
                openWithButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
                openWithButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            ])
            textView.nextKeyView = openWithButton.keyView
            openWithButton.keyView.nextKeyView = textView
        }

        addSubview(sidebar)
        NSLayoutConstraint.activate([
            sidebar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Sidebar.rightMargin),
            sidebar.widthAnchor.constraint(equalToConstant: Sidebar.width),
            sidebar.topAnchor.constraint(equalTo: topAnchor, constant: Self.sidebarInset),
            // A fixed bottom. The sidebar has no height of its own, so with a
            // looser one Quick Look lays it out as tall as its title.
            sidebar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.sidebarInset),
        ])
    }

    func apply(_ theme: Theme) {
        textView.backgroundColor = theme.backgroundColor
        scrollView.backgroundColor = theme.backgroundColor
        sidebar.theme = theme
        openWithButton?.theme = theme
    }

    // MARK: - Layout

    override func layout() {
        let bannerHeight = banner == nil ? 0 : DeletedFileBanner.height
        let (top, rest) = bounds.divided(atDistance: bannerHeight, from: .maxYEdge)
        banner?.frame = top
        scrollView.frame = rest
        super.layout()
    }

    /// Sizes and centres the text column, and shows the sidebar when it fits
    /// beside it. Returns whether the column's width changed.
    func layOutColumn(readingWidth: ReadingWidth) -> Bool {
        guard let container = textView.textContainer else { return false }
        let column = ColumnLayout(viewWidth: bounds.width, readingWidth: readingWidth)
        let isChanged = container.size.width != column.columnWidth
        container.size.width = column.columnWidth
        textView.textContainerInset = NSSize(width: column.sideInset, height: Self.textInset)
        textView.frame.size.width = bounds.width
        sidebar.isHidden = !column.showsSidebar
        return isChanged
    }

    // MARK: - Deleted file

    func showDeletedBanner(fileName: String) {
        guard banner == nil else { return }
        let banner = DeletedFileBanner(fileName: fileName) { [weak self] in self?.hideDeletedBanner() }
        addSubview(banner)
        self.banner = banner
        needsLayout = true
    }

    func hideDeletedBanner() {
        guard let banner else { return }
        banner.removeFromSuperview()
        self.banner = nil
        needsLayout = true
    }

    // MARK: - Find shortcuts

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let onFindShortcut,
           let action = FindKeyEquivalent.action(
               characters: event.charactersIgnoringModifiers ?? "",
               modifiers: event.modifierFlags
           ) {
            onFindShortcut(action)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
