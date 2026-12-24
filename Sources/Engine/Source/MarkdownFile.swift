/// The files mrkd treats as markdown. The app's Info.plist lists the same
/// extensions for Finder, and a test keeps the two the same.
enum MarkdownFile {
    static let extensions = ["md", "markdown", "mdown", "mkd"]
}
