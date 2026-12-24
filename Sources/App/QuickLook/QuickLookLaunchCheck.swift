import AppKit
import os

/// What mrkd does about Quick Look when it starts: registers this copy,
/// refreshes the preview after an update, and offers to fix it when Finder
/// would not show it.
@MainActor
enum QuickLookLaunchCheck {

    private nonisolated static let log = Logger(subsystem: "com.mrkd.app", category: "QuickLook")
    private static let lastVersionKey = "lastRegisteredVersion"

    static func run(appURL: URL = Bundle.main.bundleURL, defaults: UserDefaults = .standard) {
        // Makes the preview known to macOS when the app is not in
        // /Applications.
        LSRegisterURL(appURL as CFURL, true)

        let isUpdated = recordVersion(in: defaults)
        // A build without the preview inside, such as `swift run`, has nothing
        // to check. Settings still says so.
        guard FileManager.default.fileExists(atPath: QuickLookCheck.appexPath(appPath: appURL.path)) else { return }
        let checksAtLaunch = QuickLookCheckPreferences(defaults: defaults).checksAtLaunch
        guard isUpdated || checksAtLaunch else { return }

        Task {
            let refreshFailure = isUpdated ? await refresh(appURL) : nil
            guard checksAtLaunch else { return }
            let report = await Task.detached(priority: .utility) { QuickLookMaintenance.check(appURL: appURL) }.value
            offerFix(for: report, refreshFailure: refreshFailure, appURL: appURL, defaults: defaults)
        }
    }

    /// True the first time this version runs.
    private static func recordVersion(in defaults: UserDefaults) -> Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] ?? "")-\(info["CFBundleVersion"] ?? "")"
        guard defaults.string(forKey: lastVersionKey) != version else { return false }
        defaults.set(version, forKey: lastVersionKey)
        return true
    }

    /// Quick Look keeps the old preview loaded after an update. This comes
    /// before the check, so the check sees the new one.
    private static func refresh(_ appURL: URL) async -> String? {
        let steps = QuickLookCheck.refreshSteps(appPath: appURL.path)
        let failure = await perform(steps, priority: .utility)
        if let failure { log.error("Quick Look refresh after update failed: \(failure, privacy: .public)") }
        return failure
    }

    private static func perform(_ steps: [QuickLookStep], priority: TaskPriority) async -> String? {
        await Task.detached(priority: priority) { QuickLookMaintenance.perform(steps) }.value
    }

    /// Asks once, and only about a problem a button can fix. A problem the
    /// user waved away stays quiet until it changes.
    private static func offerFix(
        for report: QuickLookReport, refreshFailure: String?, appURL: URL, defaults: UserDefaults
    ) {
        let preferences = QuickLookCheckPreferences(defaults: defaults)
        let decision = QuickLookCheck.launchAlert(
            report: report, refreshFailure: refreshFailure, dismissed: preferences.dismissedProblem
        )
        preferences.dismissedProblem = decision.dismissed
        guard decision.show else { return }

        var details = QuickLookCheck.statusText(report, homeDirectory: .homeDirectory)
        if let refreshFailure {
            details += "\n\nmrkd could not refresh Quick Look after the update: \(refreshFailure)."
        }
        let alert = NSAlert()
        alert.messageText = "Quick Look may not show mrkd’s preview"
        alert.informativeText = details
        alert.addButton(withTitle: QuickLookCheck.actionTitle(report.registration) ?? "Fix")
        alert.addButton(withTitle: "Not Now")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don’t check Quick Look when mrkd starts"

        let response = alert.runModal()
        if alert.suppressionButton?.state == .on { preferences.checksAtLaunch = false }
        guard response == .alertFirstButtonReturn else {
            preferences.dismissedProblem = QuickLookCheck.problemKey(report)
            return
        }

        Task {
            let steps = QuickLookCheck.repairSteps(for: report, appPath: appURL.path)
            guard let failure = await perform(steps, priority: .userInitiated) else { return }
            let failed = NSAlert()
            failed.messageText = "Couldn’t fix Quick Look"
            failed.informativeText = failure + "."
            failed.runModal()
        }
    }
}
