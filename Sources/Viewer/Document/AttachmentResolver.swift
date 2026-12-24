import AppKit

/// Fills in what the renderer left as a placeholder: linked images, math and
/// Mermaid diagrams. Each kind has a provider that makes the picture.
///
/// What cannot be shown as a picture is shown as text instead: a diagram's
/// source, a formula's source, an image's description. A blank space would
/// leave the reader guessing.
@MainActor
final class AttachmentResolver {

    private let geometry: DocumentGeometry
    private let images: ImageAttachmentProvider
    private let math = MathAttachmentProvider()
    private let diagrams = DiagramAttachmentProvider()

    /// Called when text took a picture's place, which moves everything after
    /// it. Several replacements in a row make one call.
    private let onTextMoved: () -> Void
    private var isTextMovedScheduled = false

    /// The placeholders still waiting for their picture, and where each one
    /// is now. An answer for a placeholder that is no longer here, because
    /// the document was replaced, is dropped.
    private var waiting: [ObjectIdentifier: NSRange] = [:]

    private var storage: NSTextStorage? { geometry.textView.textStorage }

    init(geometry: DocumentGeometry, document: URL?, onTextMoved: @escaping () -> Void) {
        self.geometry = geometry
        self.images = ImageAttachmentProvider(document: document)
        self.onTextMoved = onTextMoved
    }

    /// Starts on every placeholder in the text view. Pictures made before are
    /// in place when this returns, so an unchanged diagram does not flicker
    /// when the document around it changes.
    func resolve(theme: Theme) {
        guard let storage else { return }
        let occurrences = DeferredAttachment.all(in: storage)
        waiting = Dictionary(uniqueKeysWithValues: occurrences.map { (ObjectIdentifier($0.placeholder), $0.range) })

        // Bitmaps are made for this display, so they are sharp on it.
        let scale = geometry.textView.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        storage.beginEditing()
        for occurrence in occurrences { resolve(occurrence, theme: theme, scale: scale) }
        storage.endEditing()
    }

    /// Fits pictures to the column again after its width changed.
    func refit() {
        guard let storage else { return }
        storage.beginEditing()
        for occurrence in DeferredAttachment.all(in: storage) where occurrence.attachment.fitsToColumn {
            guard let image = occurrence.placeholder.image else { continue }
            let bounds = fitted(image)
            guard occurrence.placeholder.bounds != bounds else { continue }
            occurrence.placeholder.bounds = bounds
            storage.edited(.editedAttributes, range: occurrence.range, changeInLength: 0)
        }
        storage.endEditing()
    }

    private func resolve(_ occurrence: DeferredAttachment.Occurrence, theme: Theme, scale: CGFloat) {
        let attachment = occurrence.attachment
        let placeholder = occurrence.placeholder

        switch attachment.kind {
        case .image:
            images.image(for: attachment.source) { [weak self] image in
                guard let self else { return }
                if let image {
                    show(image, bounds: fitted(image), in: placeholder)
                } else {
                    replace(placeholder) { inherited in
                        var attributes = inherited
                        attributes[.foregroundColor] = theme.blockquoteColor
                        if attributes[.toolTip] == nil { attributes[.toolTip] = attachment.source }
                        return NSAttributedString(string: attachment.description, attributes: attributes)
                    }
                }
            }

        case .inlineMath, .displayMath:
            let span = MathSpan(latex: attachment.source, isDisplay: attachment.kind == .displayMath)
            math.image(for: span, fontSize: theme.bodyFontSize, color: theme.textColor, scale: scale) { [weak self] formula in
                guard let self else { return }
                if let formula {
                    show(formula.image, bounds: formula.layout.attachmentBounds, in: placeholder)
                } else {
                    replace(placeholder) { NSAttributedString(string: span.literal, attributes: $0) }
                }
            }

        case .diagram:
            diagrams.image(for: attachment.source, theme: theme, scale: scale) { [weak self] image in
                guard let self else { return }
                if let image {
                    show(image, bounds: fitted(image), in: placeholder)
                } else {
                    replace(placeholder) {
                        CodeBlock.diagramSource(attachment.source, theme: theme, inheriting: $0)
                    }
                }
            }
        }
    }

    private func show(_ image: NSImage, bounds: NSRect, in placeholder: NSTextAttachment) {
        guard let storage, let range = waiting.removeValue(forKey: ObjectIdentifier(placeholder)) else { return }
        placeholder.image = image
        placeholder.bounds = bounds
        storage.edited(.editedAttributes, range: range, changeInLength: 0)
    }

    private func replace(
        _ placeholder: NSTextAttachment,
        with text: ([NSAttributedString.Key: Any]) -> NSAttributedString
    ) {
        guard let storage, let range = waiting.removeValue(forKey: ObjectIdentifier(placeholder)) else { return }
        var inherited = storage.attributes(at: range.location, effectiveRange: nil)
        inherited[.attachment] = nil
        let replacement = text(inherited)
        storage.replaceCharacters(in: range, with: replacement)
        for (key, other) in waiting where other.location > range.location {
            waiting[key]?.location += replacement.length - range.length
        }
        scheduleTextMoved()
    }

    private func scheduleTextMoved() {
        guard !isTextMovedScheduled else { return }
        isTextMovedScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.isTextMovedScheduled = false
            self?.onTextMoved()
        }
    }

    private func fitted(_ image: NSImage) -> NSRect {
        let width = min(image.size.width, geometry.lineWidth)
        return NSRect(x: 0, y: 0, width: width, height: image.size.height * width / max(1, image.size.width))
    }
}

private extension DeferredAttachment {
    /// A formula keeps its size, because it has to match the text around it.
    var fitsToColumn: Bool { kind == .image || kind == .diagram }
}
