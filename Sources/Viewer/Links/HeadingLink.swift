import Foundation

/// Links to a heading, such as `#getting-started`.
enum HeadingLink {

    /// The heading as GitHub writes it in a link: lowercase, spaces as
    /// hyphens, punctuation dropped. Applying it twice changes nothing.
    static func slug(_ text: String) -> String {
        var slug = ""
        for character in text.lowercased() {
            if character.isLetter || character.isNumber {
                slug.append(character)
            } else if character == "-" || character == "_" {
                if !slug.isEmpty { slug.append(character) }
            } else if character.isWhitespace, !slug.isEmpty, slug.last != "-" {
                slug.append("-")
            }
        }
        while slug.last == "-" || slug.last == "_" { slug.removeLast() }
        return slug
    }

    /// The heading a link means. When headings share a slug, GitHub numbers
    /// the later ones: `notes`, `notes-1`, `notes-2`.
    static func heading(for fragment: String, in entries: [TOCEntry]) -> TOCEntry? {
        let target = slug(fragment)
        var seen: [String: Int] = [:]
        return entries.first { entry in
            let base = slug(entry.text)
            let count = seen[base, default: 0]
            seen[base] = count + 1
            return target == (count == 0 ? base : "\(base)-\(count)")
        }
    }
}
