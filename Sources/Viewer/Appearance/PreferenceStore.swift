import Foundation

/// mrkd's settings on disk.
///
/// Read and written through CFPreferences under an explicit domain, because
/// `UserDefaults.standard` in the Quick Look extension is the extension's own
/// domain. Naming the app's domain gives both processes the same settings,
/// and lets a test use a domain of its own.
struct PreferenceStore {

    enum Key: String {
        case selectedTheme, fontSize, fontFamily, codeFontFamily, readingWidth
    }

    static let mrkd = PreferenceStore(domain: "com.mrkd.app")

    let domain: String

    func string(_ key: Key) -> String? { value(key) as? String }
    func double(_ key: Key) -> Double? { value(key) as? Double }

    /// Stores the value and flushes it, so the extension sees it at once.
    func set(_ value: Any?, for key: Key) {
        CFPreferencesSetAppValue(key.rawValue as CFString, value as CFPropertyList?, domain as CFString)
        CFPreferencesAppSynchronize(domain as CFString)
    }

    private func value(_ key: Key) -> Any? {
        CFPreferencesCopyAppValue(key.rawValue as CFString, domain as CFString)
    }
}
