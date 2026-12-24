import AppKit
import UniformTypeIdentifiers

/// Settings: pick a theme, or import one.
@MainActor
final class ThemeSection: SettingsSection {

    let title = "Theme"
    let content: NSView
    let picker: ThemePickerGridView
    private let themes: ThemeManager

    init(themes: ThemeManager) {
        self.themes = themes
        picker = ThemePickerGridView(themes: themes)
        content = picker
        picker.onImportTheme = { [weak self] in self?.importTheme() }
    }

    func settingsDidChange() {
        picker.reload()
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ThemeImporter.fileExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.canChooseDirectories = false
        panel.message = "Choose an iTerm2 or VS Code theme file"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try themes.importTheme(from: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
