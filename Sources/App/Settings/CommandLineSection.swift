import AppKit

/// Settings: install the `mrkd` command.
@MainActor
final class CommandLineSection: SettingsSection {

    let title = "Command Line"
    let content: NSView
    let note: NSTextField? = SettingsForm.note()

    private let status = SettingsStatusView()
    private let button = NSButton(title: "Install", target: nil, action: nil)
    private let home = URL.homeDirectory
    private let destination: URL
    private let displayPath: String

    /// Unknown until the user's shell has answered. A Mac app does not get
    /// the PATH the user's terminal has.
    private var pathState: ShellPathState = .unknown
    private var didAskShell = false

    init() {
        destination = CommandLineLauncher.installURL(homeDirectory: home)
        displayPath = CommandLineLauncher.displayPath(destination, homeDirectory: home)
        content = SettingsForm.group([
            SettingsForm.row(
                title: "mrkd command",
                subtitle: "Open Markdown from Terminal with mrkd FILE.",
                controls: [status, button]
            ),
        ])
        button.target = self
        button.action = #selector(install)
        showStatus()
    }

    func willAppear() {
        showStatus()
        askShellForPath()
    }

    /// The script to install for this copy of the app.
    private var script: String? {
        Bundle.main.executableURL.map(CommandLineLauncher.script(appExecutable:))
    }

    private func showStatus() {
        guard let script else {
            status.show(
                "Unavailable", tone: .attention,
                details: "mrkd cannot locate its own executable, so the command cannot be installed."
            )
            button.isHidden = true
            return
        }
        let installed = LauncherInstaller.status(
            existing: LauncherInstallation.existingEntry(at: destination), desired: script
        )
        let row = LauncherInstaller.settingsStatus(status: installed, displayPath: displayPath, pathState: pathState)
        let details = LauncherInstaller.statusText(status: installed, displayPath: displayPath, pathState: pathState)
        show(row, details: details, in: status, button: button)
    }

    @objc private func install() {
        guard let script else { return }
        do {
            if try LauncherInstallation.install(script: script, at: destination) == .refused {
                let alert = NSAlert()
                alert.messageText = "Something else is already at \(displayPath)"
                alert.informativeText = "mrkd left it alone. Move that file aside and install again."
                alert.runModal()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn’t install the mrkd command"
            alert.runModal()
        }
        showStatus()
        // The user may have just changed their PATH.
        didAskShell = false
        askShellForPath()
    }

    private func askShellForPath() {
        guard !didAskShell else { return }
        didAskShell = true
        let directory = destination.deletingLastPathComponent()
        let home = home
        Task {
            pathState = await Task.detached(priority: .utility) {
                guard let path = LoginShellPath.read() else { return ShellPathState.unknown }
                return ShellPath.contains(directory, in: path, homeDirectory: home) ? .onPath : .missing
            }.value
            showStatus()
        }
    }
}
