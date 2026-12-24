import Foundation

extension URL {
    /// The address a link or an image names, as written in `document`. Nil
    /// for a relative path in text that did not come from a file.
    init?(linked: String, from document: URL?) {
        let base = linked.hasPrefix("/") ? document ?? URL(fileURLWithPath: "/") : document
        guard let url = URL(string: linked, relativeTo: base)?.absoluteURL, url.scheme != nil else { return nil }
        self = url
    }
}
