import XCTest
import AppKit
@testable import mrkd

/// A test that needs files on disk, settings, or a real document in a real
/// (offscreen) window. Everything it makes is in one temporary folder, the
/// settings included, so nothing touches the settings of the mrkd installed
/// on this Mac.
@MainActor
class DocumentTestCase: XCTestCase {

    private(set) var folder: URL!
    private(set) var themes: ThemeManager!
    private var windows: [NSWindow] = []
    private var savedAppearance: NSAppearance?
    private var savedFindString: String?

    /// Searching writes the find string that every app on this Mac shares. A
    /// class that searches says so here, and gets it put back. The test
    /// script runs these classes one after another.
    var usesFindPasteboard: Bool { false }

    override func setUp() async throws {
        // Bring the shared application up before anything reads `NSApp`:
        // these tests can be the first thing to run in the process.
        savedAppearance = NSApplication.shared.appearance
        if usesFindPasteboard { savedFindString = NSPasteboard(name: .find).string(forType: .string) }
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("mrkd-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        themes = makeThemes()
    }

    override func tearDown() async throws {
        for window in windows { window.contentViewController = nil }
        windows.removeAll()
        themes = nil
        NSApp.appearance = savedAppearance
        if usesFindPasteboard {
            let findPasteboard = NSPasteboard(name: .find)
            findPasteboard.clearContents()
            if let savedFindString { findPasteboard.setString(savedFindString, forType: .string) }
        }
        try FileManager.default.removeItem(at: folder)
    }

    /// Settings kept in this test's folder. Calling it twice is what quitting
    /// and starting mrkd again looks like to the settings.
    func makeThemes() -> ThemeManager {
        ThemeManager(preferences: preferences, themesDirectory: folder.appendingPathComponent("Themes"))
    }

    /// A preference domain can be a path as well as a name.
    var preferences: PreferenceStore {
        PreferenceStore(domain: folder.appendingPathComponent("settings").path)
    }

    func writeFixture(name: String, contents: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Runs the main run loop until `condition` holds. The timeout is there
    /// to end a hang, so it is generous: this Mac is often busy.
    @discardableResult
    func waitUntil(timeout: TimeInterval = 30, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return condition()
    }

    func spinRunLoop(for duration: TimeInterval) {
        waitUntil(timeout: duration) { false }
    }

    func makeController(for url: URL, width: CGFloat = 1000, height: CGFloat = 800) -> MarkdownViewController {
        host(MarkdownViewController(fileURL: url, themes: themes), width: width, height: height)
    }

    /// Puts the controller in a window. Without one the text view never grows
    /// past the viewport, and scroll positions mean nothing.
    @discardableResult
    func host(
        _ controller: MarkdownViewController,
        width: CGFloat = 1000,
        height: CGFloat = 800
    ) -> MarkdownViewController {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.setContentSize(NSSize(width: width, height: height))
        window.layoutIfNeeded()
        windows.append(window)
        return controller
    }

    func first<View: NSView>(_ type: View.Type, in view: NSView) -> View? {
        if let match = view as? View { return match }
        return view.subviews.lazy.compactMap { self.first(type, in: $0) }.first
    }

    func textView(in view: NSView) -> NSTextView? {
        first(NSTextView.self, in: view)
    }
}
