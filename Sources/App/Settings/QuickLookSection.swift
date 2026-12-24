import AppKit

/// Settings: whether Finder shows mrkd's previews, and a button to fix it.
@MainActor
final class QuickLookSection: SettingsSection {

    let title = "Quick Look"
    let content: NSView
    let note: NSTextField? = SettingsForm.note()

    private let status = SettingsStatusView()
    private let button = NSButton(title: "Fix", target: nil, action: nil)
    private let checkAtLaunch = NSSwitch()
    private let preferences = QuickLookCheckPreferences(defaults: .standard)
    private let appURL = Bundle.main.bundleURL

    /// The last answer, which the button acts on.
    private var report: QuickLookReport?
    /// A second check during a repair would see it half done, so only one of
    /// either runs at a time.
    private var isBusy = false

    init() {
        content = SettingsForm.group([
            SettingsForm.row(title: "Finder previews", controls: [status, button]),
            SettingsForm.row(title: "Check when mrkd starts", controls: [checkAtLaunch]),
        ])
        status.show("Checking…", tone: .neutral)
        button.isHidden = true
        button.target = self
        button.action = #selector(repair)
        checkAtLaunch.controlSize = .small
        checkAtLaunch.target = self
        checkAtLaunch.action = #selector(checkAtLaunchChanged)
        checkAtLaunch.setAccessibilityLabel("Check when mrkd starts")
    }

    func willAppear() {
        checkAtLaunch.state = preferences.checksAtLaunch ? .on : .off
        check(after: [])
    }

    @objc private func repair() {
        guard let report, !isBusy else { return }
        status.show("Fixing…", tone: .neutral)
        check(after: QuickLookCheck.repairSteps(for: report, appPath: appURL.path))
    }

    @objc private func checkAtLaunchChanged() {
        preferences.checksAtLaunch = checkAtLaunch.state == .on
    }

    private func check(after steps: [QuickLookStep]) {
        guard !isBusy else { return }
        isBusy = true
        button.isEnabled = false
        let appURL = appURL
        Task {
            let (failure, report) = await Task.detached(priority: .userInitiated) {
                (QuickLookMaintenance.perform(steps), QuickLookMaintenance.check(appURL: appURL))
            }.value
            isBusy = false
            show(report, repairFailure: failure)
        }
    }

    private func show(_ report: QuickLookReport, repairFailure: String?) {
        self.report = report
        let details = QuickLookCheck.statusText(report, homeDirectory: .homeDirectory)
        show(QuickLookCheck.settingsStatus(report), details: details, in: status, button: button)
        if let repairFailure {
            status.show(
                "Fix didn’t work", tone: .attention,
                details: "The fix did not finish. \(repairFailure).\n\n\(details)"
            )
        }
    }
}
