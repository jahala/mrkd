import AppKit

extension NSAttributedString.Key {
    /// Which kind of deferred content an attachment stands in for — the
    /// raw value of `DeferredAttachmentKind`.
    fileprivate static let deferredAttachmentKind = NSAttributedString.Key("MrkdDeferredKind")

    /// What that content is made from: an image's URL string, a
    /// formula's LaTeX, or a diagram's Mermaid source.
    fileprivate static let deferredAttachmentSource = NSAttributedString.Key("MrkdDeferredSource")

    /// The words that stand for it.
    fileprivate static let deferredAttachmentDescription = NSAttributedString.Key("MrkdDeferredDescription")
}

/// The kinds of content `MarkdownRenderer` cannot finish on the spot.
enum DeferredAttachmentKind: String {
    /// A linked image, loaded from disk or the network.
    case image
    /// `$…$`, rendered onto the surrounding text's baseline.
    case inlineMath
    /// `$$…$$`, rendered centred on a line of its own.
    case displayMath
    /// A ```` ```mermaid ```` block, rasterised in the document's own colours.
    case diagram
}

/// Content the renderer leaves as a placeholder for the view to fill in.
///
/// One concept for images, math and diagrams: a source string that becomes a
/// bitmap later, in the document's colours and at the display's scale. The
/// renderer leaves an attachment stamped with a kind and a source, and
/// `AttachmentResolver` hands each to the provider for its kind.
struct DeferredAttachment: Equatable {
    let kind: DeferredAttachmentKind
    let source: String
    /// Words for the picture: what VoiceOver says, and what shows in its
    /// place when it cannot be loaded.
    var description = ""

    /// The attachment that stands in until the content is ready. Without
    /// `bounds` it shows a grey box, because the size is not known yet.
    func placeholder(
        _ attributes: [NSAttributedString.Key: Any] = [:],
        bounds: NSRect? = nil
    ) -> NSAttributedString {
        let attachment = NSTextAttachment()
        if let bounds {
            attachment.bounds = bounds
        } else {
            attachment.image = Self.greyBox
        }
        let run = NSMutableAttributedString(attributedString: NSAttributedString(attachment: attachment))
        run.addAttributes(attributes, range: run.fullRange)
        run.addAttributes([
            .deferredAttachmentKind: kind.rawValue,
            .deferredAttachmentSource: source,
            .deferredAttachmentDescription: description,
        ], range: run.fullRange)
        return run
    }

    /// A deferred attachment where it stands in a document.
    struct Occurrence {
        let attachment: DeferredAttachment
        /// What the text system lays out in its place.
        let placeholder: NSTextAttachment
        let range: NSRange
    }

    /// Every deferred attachment in `text`, in document order.
    static func all(in text: NSAttributedString) -> [Occurrence] {
        var found: [Occurrence] = []
        // By attachment, not by kind: two images of the same kind side by
        // side are one run of the kind attribute.
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let placeholder = value as? NSTextAttachment else { return }
            let attributes = text.attributes(at: range.location, effectiveRange: nil)
            guard let kind = (attributes[.deferredAttachmentKind] as? String).flatMap(DeferredAttachmentKind.init),
                  let source = attributes[.deferredAttachmentSource] as? String else { return }
            let description = attributes[.deferredAttachmentDescription] as? String ?? ""
            found.append(Occurrence(
                attachment: DeferredAttachment(kind: kind, source: source, description: description),
                placeholder: placeholder,
                range: range
            ))
        }
        return found
    }

    private static let greyBox = NSImage(size: NSSize(width: 300, height: 150), flipped: false) { rect in
        let box = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        NSColor.separatorColor.withAlphaComponent(0.15).setFill()
        box.fill()
        NSColor.separatorColor.withAlphaComponent(0.3).setStroke()
        box.stroke()
        return true
    }
}
