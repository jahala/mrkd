import Foundation

enum FileReader {

    enum Failure: Error, Equatable {
        case binary
        case notUTF8
        case unreadable(String)

        var message: String {
            switch self {
            case .binary: return "This file appears to be binary and cannot be displayed as markdown."
            case .notUTF8: return "This file is not UTF-8 text, so mrkd cannot display it."
            case .unreadable(let reason): return "Could not read file: \(reason)"
            }
        }
    }

    /// The markdown in `url`, ready for the renderer.
    static func read(url: URL) -> Result<String, Failure> {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            return .failure(.unreadable(error.localizedDescription))
        }
        // Text has no null bytes, and binary formats have one early on.
        guard !data.prefix(1024).contains(0) else { return .failure(.binary) }
        guard let text = String(data: data, encoding: .utf8) else { return .failure(.notUTF8) }
        return .success(text.normalizedMarkdown)
    }
}
