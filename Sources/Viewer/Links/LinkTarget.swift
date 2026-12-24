import Foundation
import UniformTypeIdentifiers

/// What a link in a document leads to.
enum LinkTarget: Equatable {
    /// A heading in the same document.
    case heading(String)
    /// Another markdown file, and maybe a heading in it.
    case document(URL, heading: String?)
    /// A file, folder or address to open in the app it belongs to.
    case open(URL)
    /// A file to show in Finder rather than open.
    case reveal(URL)

    /// Reads `link` as written in `document`. Nil when it leads nowhere, such
    /// as a relative path in text that did not come from a file.
    init?(_ link: String, in document: URL?) {
        if link.hasPrefix("#") {
            let fragment = String(link.dropFirst())
            self = .heading(fragment.removingPercentEncoding ?? fragment)
            return
        }
        guard let url = URL(linked: link, from: document) else { return nil }
        guard url.isFileURL else {
            self = .open(url)
            return
        }

        let file = URL(fileURLWithPath: url.path)
        if MarkdownFile.extensions.contains(file.pathExtension.lowercased()) {
            self = .document(file, heading: url.fragment(percentEncoded: false))
        } else {
            self = Self.isSafeToOpen(file) ? .open(file) : .reveal(file)
        }
    }

    /// True for files that opening only shows. A document can come from
    /// anywhere, and opening a script or an app would run it.
    private static func isSafeToOpen(_ file: URL) -> Bool {
        let values = try? file.resourceValues(forKeys: [.contentTypeKey])
        guard let type = values?.contentType ?? UTType(filenameExtension: file.pathExtension) else { return false }
        let runs: [UTType] = [.script, .executable, .application]
        let shows: [UTType] = [.image, .pdf, .audiovisualContent, .html, .folder, .text]
        return !runs.contains(where: type.conforms) && shows.contains(where: type.conforms)
    }
}
