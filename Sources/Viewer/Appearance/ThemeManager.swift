import AppKit
import os

/// The reader's choice of theme, fonts and reading width, and the `Theme`
/// they add up to. Posts `themeDidChangeNotification` with itself as the
/// object whenever the answer changes.
@MainActor
final class ThemeManager {

    /// The settings the app and the Quick Look extension share. Only the two
    /// entry points name it; everything below them is handed a manager.
    static let shared = ThemeManager(
        preferences: .mrkd,
        themesDirectory: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.mrkd.app/Themes", isDirectory: true)
    )

    static let themeDidChangeNotification = Notification.Name("ThemeDidChange")

    static let defaultFontSize: CGFloat = 13
    static let fontSizes: ClosedRange<CGFloat> = 9...36

    private static let builtIn: [String: (light: ThemePalette, dark: ThemePalette)] = [
        "Default": (.system, .system),
        "GitHub": (.gitHubLight, .gitHubDark),
        "Monokai": (.monokai, .monokai),
        "Catppuccin Mocha": (.catppuccinMocha, .catppuccinMocha),
        "Snazzy": (.snazzy, .snazzy),
    ]

    private struct ImportedTheme {
        let palette: ThemePalette
        let file: URL
    }

    private static let log = Logger(subsystem: "com.mrkd.app", category: "Themes")

    private let preferences: PreferenceStore
    private let themesDirectory: URL
    private var imported: [String: ImportedTheme] = [:]
    private var appearanceObservation: NSKeyValueObservation?
    private var contrastObserver: NSObjectProtocol?

    init(preferences: PreferenceStore, themesDirectory: URL) {
        self.preferences = preferences
        self.themesDirectory = themesDirectory
        loadImportedThemes()
        observeSystemAppearance()
    }

    deinit {
        if let contrastObserver { NotificationCenter.default.removeObserver(contrastObserver) }
    }

    // MARK: - Settings

    var selectedThemeName: String {
        get { preferences.string(.selectedTheme) ?? "Default" }
        set { store(newValue, for: .selectedTheme) }
    }

    var fontSize: CGFloat {
        get {
            guard let stored = preferences.double(.fontSize), stored > 0 else { return Self.defaultFontSize }
            return CGFloat(stored)
        }
        set { store(Double(newValue), for: .fontSize) }
    }

    var fontFamily: String {
        get { preferences.string(.fontFamily) ?? "SF Mono" }
        set { store(newValue, for: .fontFamily) }
    }

    var codeFontFamily: String {
        get { preferences.string(.codeFontFamily) ?? "JetBrains Mono" }
        set { store(newValue, for: .codeFontFamily) }
    }

    /// How wide the text column may grow, in every window and preview.
    var readingWidth: ReadingWidth {
        get { preferences.string(.readingWidth).flatMap(ReadingWidth.init(rawValue:)) ?? .defaultWidth }
        set { store(newValue.rawValue, for: .readingWidth) }
    }

    /// Zoom: a point larger or smaller, within `fontSizes`.
    func changeFontSize(by points: CGFloat) {
        let size = min(max(fontSize + points, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
        if size != fontSize { fontSize = size }
    }

    private func store(_ value: Any, for key: PreferenceStore.Key) {
        preferences.set(value, for: key)
        notifyThemeChange()
    }

    // MARK: - Themes

    var themeNames: [String] {
        Set(Self.builtIn.keys).union(imported.keys).sorted()
    }

    var currentTheme: Theme {
        let palette = palette(named: selectedThemeName) ?? .system
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return theme(increaseContrast ? palette.increasedContrast : palette)
    }

    /// A theme by name, in the reader's fonts, for the current appearance.
    func theme(named name: String) -> Theme? {
        palette(named: name).map(theme)
    }

    private func theme(_ palette: ThemePalette) -> Theme {
        Theme(palette, baseFontSize: fontSize, fontFamily: fontFamily, codeFontFamily: codeFontFamily)
    }

    private func palette(named name: String) -> ThemePalette? {
        if let theme = imported[name] { return theme.palette }
        guard let variants = Self.builtIn[name] else { return nil }
        let isDark = NSApplication.shared.effectiveAppearance
            .bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark ? variants.dark : variants.light
    }

    // MARK: - Imported themes

    /// Copies a theme file into mrkd's folder and selects it. A theme with a
    /// name mrkd already has replaces the earlier import, so an edited theme
    /// can be imported again.
    func importTheme(from url: URL) throws {
        let palette = try ThemeImporter.parse(from: url)
        let data = try Data(contentsOf: url)

        // Named after the theme, because that is what an iTerm2 file's own
        // name means when it is read back.
        let file = themesDirectory
            .appendingPathComponent(palette.name.replacingOccurrences(of: "/", with: "-"))
            .appendingPathExtension(url.pathExtension.lowercased())
        try FileManager.default.createDirectory(at: themesDirectory, withIntermediateDirectories: true)
        if let earlier = imported[palette.name]?.file {
            try FileManager.default.trashItem(at: earlier, resultingItemURL: nil)
        }
        try data.write(to: file, options: .atomic)
        imported[palette.name] = ImportedTheme(palette: palette, file: file)
        selectedThemeName = palette.name
    }

    private func loadImportedThemes() {
        guard FileManager.default.fileExists(atPath: themesDirectory.path) else { return }
        do {
            let files = try FileManager.default
                .contentsOfDirectory(at: themesDirectory, includingPropertiesForKeys: nil)
                .filter { ThemeImporter.fileExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.path < $1.path }
            for file in files {
                do {
                    let palette = try ThemeImporter.parse(from: file)
                    imported[palette.name] = ImportedTheme(palette: palette, file: file)
                } catch {
                    Self.log.error("Skipped theme \(file.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
        } catch {
            Self.log.error("Could not read the themes folder: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - System appearance

    private func observeSystemAppearance() {
        appearanceObservation = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.notifyThemeChange() }
        }
        contrastObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.notifyThemeChange() }
        }
    }

    private func notifyThemeChange() {
        NotificationCenter.default.post(name: Self.themeDidChangeNotification, object: self)
    }
}
