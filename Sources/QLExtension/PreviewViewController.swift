import AppKit
import Quartz

/// The Quick Look preview: the app's own document view, so a preview looks
/// the same as the document does in mrkd.
final class PreviewViewController: NSViewController, QLPreviewingController {

    private static let maxFileSize = 10_000_000

    override func loadView() {
        view = NSView()
        view.autoresizingMask = [.width, .height]
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.maxFileSize else { throw PreviewError.fileTooLarge }
        } catch {
            handler(error)
            return
        }

        FontRegistrar.registerBundledFonts()
        let document = MarkdownViewController(fileURL: url, themes: .shared)
        // A preview has no menu bar to handle the find shortcuts.
        document.handlesFindKeyEquivalents = true
        // Quick Look takes the preview as it is when the handler is called, so
        // wait until the document and its sidebar are there.
        document.onFirstDisplay = { [weak self] in
            DispatchQueue.main.async {
                self?.view.layoutSubtreeIfNeeded()
                handler(nil)
            }
        }
        addChild(document)
        document.view.frame = view.bounds
        view.addSubview(document.view)
    }
}

private enum PreviewError: LocalizedError {
    case fileTooLarge

    var errorDescription: String? { "File too large for preview" }
}
