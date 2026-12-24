import AppKit

/// Shows one markdown document: renders it, renders it again when the file or
/// the settings change, and keeps the reader where they were.
///
/// The app and the Quick Look extension both use it, so it knows nothing
/// about windows or menus.
final class MarkdownViewController: NSViewController {

    /// A save arrives as several file events in a row. Waiting this long
    /// after the last one makes them one render, of a file written in full.
    private static let reloadDelay: TimeInterval = 0.12
    private static let activeHeadingDelay: TimeInterval = 0.05

    let fileURL: URL?
    private let themes: ThemeManager

    /// Opens another markdown file this one links to, at a heading if the
    /// link names one. Without it, macOS picks the app.
    var onOpenDocument: ((URL, _ heading: String?) -> Void)?

    /// Called once, when there is something to look at: the first screen of
    /// the document, or the reason there is none.
    var onFirstDisplay: (() -> Void)?

    /// Handle the find shortcuts here instead of in an Edit menu. For hosts
    /// with no menu bar.
    var handlesFindKeyEquivalents = false {
        didSet { if isViewLoaded { updateFindShortcuts() } }
    }

    // MARK: - Content

    private enum Content {
        case markdown(String)
        /// Why the file cannot be shown.
        case failure(String)
    }

    private var content: Content
    /// The markdown the text on screen came from. Nil until a document has
    /// been shown in full.
    private var displayedMarkdown: String?

    // MARK: - Parts

    private let pipeline = RenderPipeline()
    private let textInteraction = TextInteractionHandler()
    private var documentView: DocumentView!
    private var geometry: DocumentGeometry!
    private var attachments: AttachmentResolver!
    private var headingRotor: HeadingRotor!
    private(set) var findController: DocumentFindController!
    private var fileWatcher: FileWatcher?
    private var observers: [NSObjectProtocol] = []

    private lazy var reloadDebouncer = Debouncer(delay: Self.reloadDelay) { [weak self] in
        self?.reloadFile()
    }
    private lazy var activeHeadingDebouncer = Debouncer(delay: Self.activeHeadingDelay) { [weak self] in
        self?.updateActiveHeading()
    }

    // MARK: - What to put back

    /// Where the reader was before the text was replaced.
    private struct ReadingState {
        let anchor: ScrollAnchor
        let selection: FindMatch?
        let isSelectionFinds: Bool
    }

    /// Set while a new version of a document on screen is being rendered.
    private var readingState: ReadingState?

    /// A heading to go to once the document is on screen.
    private var requestedHeading: String?

    /// True when a file change is waiting for the reader to let go of their
    /// selection, which a reload would destroy.
    private(set) var isLiveReloadHeldBySelection = false

    // MARK: - Lifecycle

    init(fileURL: URL, themes: ThemeManager) {
        self.fileURL = fileURL
        self.themes = themes
        self.content = .markdown("")
        super.init(nibName: nil, bundle: nil)
    }

    init(markdownString: String, themes: ThemeManager) {
        self.fileURL = nil
        self.themes = themes
        self.content = .markdown(markdownString.normalizedMarkdown)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not supported")
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    override func loadView() {
        documentView = DocumentView(fileURL: fileURL, theme: themes.currentTheme)
        view = documentView

        let textView = documentView.textView
        geometry = DocumentGeometry(textView: textView, scrollView: documentView.scrollView)
        attachments = AttachmentResolver(geometry: geometry, document: fileURL) { [weak self] in
            self?.updateHeadings()
        }
        findController = DocumentFindController(textView: textView, scrollView: documentView.scrollView)
        headingRotor = HeadingRotor(textView: textView)

        textView.delegate = textInteraction
        textInteraction.onOpenLink = { [weak self] in self?.open(link: $0) }
        textInteraction.onSelectionChange = { [weak self] in self?.selectionDidChange(isEmpty: $0) }
        documentView.sidebar.onSelect = { [weak self] in self?.scrollToHeading($0) }
        updateFindShortcuts()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        observe(ThemeManager.themeDidChangeNotification, from: themes) { $0.settingsDidChange() }
        documentView.scrollView.contentView.postsBoundsChangedNotifications = true
        observe(NSView.boundsDidChangeNotification, from: documentView.scrollView.contentView) {
            $0.activeHeadingDebouncer.schedule()
        }

        if let fileURL {
            readFile()
            let watcher = FileWatcher(url: fileURL)
            watcher.delegate = self
            watcher.start()
            fileWatcher = watcher
        }
        render()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        layOutColumn()
    }

    private func observe(
        _ name: Notification.Name,
        from sender: AnyObject,
        _ respond: @escaping @MainActor (MarkdownViewController) -> Void
    ) {
        observers.append(NotificationCenter.default.addObserver(
            forName: name, object: sender, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { if let self { respond(self) } }
        })
    }

    private func layOutColumn() {
        guard documentView.layOutColumn(readingWidth: themes.readingWidth) else { return }
        // The text wraps differently now, so the marks beside it are off.
        documentView.gutter.clear()
        attachments.refit()
    }

    private func settingsDidChange() {
        // The column first, so pictures are fitted to its new width.
        layOutColumn()
        rememberReadingState()
        render()
    }

    // MARK: - Rendering

    private func readFile() {
        guard let fileURL else { return }
        switch FileReader.read(url: fileURL) {
        case .success(let markdown): content = .markdown(markdown)
        case .failure(let failure): content = .failure(failure.message)
        }
    }

    private func render() {
        let theme = themes.currentTheme
        switch content {
        case .markdown(let markdown):
            pipeline.render(markdown, theme: theme) { [weak self] text, isComplete in
                self?.display(text, of: markdown, isComplete: isComplete, theme: theme)
            }
        case .failure(let message):
            pipeline.cancel()
            display(message, theme: theme)
        }
    }

    private func display(_ text: NSAttributedString, of markdown: String, isComplete: Bool, theme: Theme) {
        // A first screen is for a reader with nothing to look at yet. In
        // place of a whole document it would throw away their position.
        guard isComplete || displayedMarkdown == nil else { return }

        let scrollPosition = geometry.viewportTop
        replaceText(with: text, theme: theme)
        attachments.resolve(theme: theme)

        if isComplete {
            let previous = displayedMarkdown
            displayedMarkdown = markdown
            if let readingState {
                self.readingState = nil
                restore(readingState)
            } else {
                geometry.scroll(to: scrollPosition)
            }
            if let previous, previous != markdown { markChanges(from: previous, to: markdown, color: theme.accentColor) }
            goToRequestedHeading()
        }
        didDisplay()
    }

    private func display(_ failure: String, theme: Theme) {
        displayedMarkdown = nil
        readingState = nil
        replaceText(with: NSAttributedString(string: failure, attributes: [
            .font: theme.bodyFont,
            .foregroundColor: theme.blockquoteColor,
        ]), theme: theme)
        didDisplay()
    }

    private func replaceText(with text: NSAttributedString, theme: Theme) {
        documentView.gutter.clear()
        documentView.textView.textStorage?.setAttributedString(text)
        documentView.apply(theme)
        findController.applyTheme(theme)
        updateHeadings()
    }

    private func didDisplay() {
        onFirstDisplay?()
        onFirstDisplay = nil
    }

    // MARK: - Reading position

    private func rememberReadingState() {
        guard displayedMarkdown != nil else { return }
        readingState = ReadingState(
            anchor: currentReadingAnchor(),
            selection: findController.currentMatch(),
            isSelectionFinds: findController.ownsSelection
        )
    }

    private func restore(_ state: ReadingState) {
        let headingTop = state.anchor.heading.flatMap { key -> CGFloat? in
            guard let index = ScrollAnchoring.keys(for: tocEntries).firstIndex(of: key) else { return nil }
            return geometry.exactTop(of: tocEntries[index])
        }
        geometry.scroll(to: ScrollAnchoring.offset(
            restoring: state.anchor, headingY: headingTop, maxScroll: geometry.maxScroll
        ))
        // After the position, so a match still on screen does not move it.
        if let selection = state.selection {
            findController.restore(selection, isFindResult: state.isSelectionFinds)
        }
    }

    /// Where the reader is, as a heading and a distance from it, which holds
    /// when the text above gets longer or shorter.
    func currentReadingAnchor() -> ScrollAnchor {
        ScrollAnchoring.anchor(
            headings: zip(tocEntries, ScrollAnchoring.keys(for: tocEntries)).map { entry, key in
                HeadingPosition(key: key, y: geometry.top(of: entry))
            },
            viewportTop: geometry.viewportTop,
            band: geometry.viewportHeight * ActiveHeading.bandFraction,
            maxScroll: geometry.maxScroll
        )
    }

    // MARK: - Headings

    /// The headings in the text on screen.
    var tocEntries: [TOCEntry] { documentView.sidebar.entries }

    private func updateHeadings() {
        guard let text = documentView.textView.textStorage else { return }
        documentView.sidebar.entries = TOCBuilder.build(from: text)
        activeHeadingDebouncer.schedule()
    }

    private func updateActiveHeading() {
        let line = ActiveHeading.line(
            viewportTop: geometry.viewportTop,
            viewportHeight: geometry.viewportHeight,
            maxScroll: geometry.maxScroll
        )
        // Stops at the first heading below the line, because measuring one
        // can mean laying out everything above it.
        documentView.sidebar.activeEntry = tocEntries.prefix { geometry.top(of: $0) < line }.last
    }

    func scrollToHeading(_ entry: TOCEntry) {
        geometry.scroll(to: geometry.exactTop(of: entry) - geometry.viewportHeight * ActiveHeading.jumpFraction)
    }

    /// Goes to the heading a link names, once the document is on screen.
    func goToHeading(_ fragment: String) {
        requestedHeading = fragment
        if displayedMarkdown != nil { goToRequestedHeading() }
    }

    private func goToRequestedHeading() {
        guard let fragment = requestedHeading else { return }
        requestedHeading = nil
        guard let entry = HeadingLink.heading(for: fragment, in: tocEntries) else { return }
        scrollToHeading(entry)
    }

    // MARK: - Links

    private func open(link: String) {
        switch LinkTarget(link, in: fileURL) {
        case .heading(let fragment):
            goToHeading(fragment)
        case .document(let url, let heading):
            if let onOpenDocument { onOpenDocument(url, heading) } else { NSWorkspace.shared.open(url) }
        case .open(let url):
            if !NSWorkspace.shared.open(url) { NSSound.beep() }
        case .reveal(let url):
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case nil:
            NSSound.beep()
        }
    }

    // MARK: - Live reload

    private func reloadFile() {
        guard geometry.textView.selectedRange().length == 0 || findController.ownsSelection else {
            isLiveReloadHeldBySelection = true
            return
        }
        isLiveReloadHeldBySelection = false
        rememberReadingState()
        readFile()
        render()
    }

    private func selectionDidChange(isEmpty: Bool) {
        findController.selectionDidChange()
        if isEmpty, isLiveReloadHeldBySelection { reloadFile() }
    }

    /// Marks the blocks a reload changed, unless it changed every one: a mark
    /// down the whole document points at nothing.
    private func markChanges(from old: String, to new: String, color: NSColor) {
        guard let text = documentView.textView.textStorage else { return }
        let ranges = BlockDiff.changedRanges(from: old, to: new, in: text)
        guard let last = ranges.last else { return }
        geometry.layOut(through: NSMaxRange(last))
        documentView.gutter.flash(
            besideTextRects: ranges.map(geometry.rect),
            textLeftEdge: documentView.textView.textContainerInset.width,
            color: color
        )
    }

    // MARK: - Menu actions

    @IBAction func showFindBar(_ sender: Any?) { find(.showFindInterface) }
    @IBAction func findNext(_ sender: Any?) { find(.nextMatch) }
    @IBAction func findPrevious(_ sender: Any?) { find(.previousMatch) }
    @IBAction func useSelectionForFind(_ sender: Any?) { find(.setSearchString) }

    @IBAction func increaseFontSize(_ sender: Any?) { themes.changeFontSize(by: 1) }
    @IBAction func decreaseFontSize(_ sender: Any?) { themes.changeFontSize(by: -1) }
    @IBAction func resetFontSize(_ sender: Any?) { themes.fontSize = ThemeManager.defaultFontSize }

    private func find(_ action: NSTextFinder.Action) {
        findController.perform(action)
        // The bar may only now exist. It takes the window's appearance until
        // it is given the document's.
        findController.applyTheme(themes.currentTheme)
    }

    private func updateFindShortcuts() {
        documentView.onFindShortcut = handlesFindKeyEquivalents ? { [weak self] in self?.find($0) } : nil
    }
}

// MARK: - FileWatcherDelegate

extension MarkdownViewController: FileWatcherDelegate {

    func fileWatcher(_ watcher: FileWatcher, didDetectChangeFor url: URL) {
        documentView.hideDeletedBanner()
        reloadDebouncer.schedule()
    }

    func fileWatcher(_ watcher: FileWatcher, didDetectDeletionOf url: URL) {
        documentView.showDeletedBanner(fileName: url.lastPathComponent)
    }
}
