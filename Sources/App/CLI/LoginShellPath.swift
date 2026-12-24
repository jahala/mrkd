import Foundation

/// A GUI app's own PATH comes from launchd and says nothing about what the
/// user's terminal will find, so the only honest way to answer "is
/// ~/.local/bin on your PATH?" is to ask the login shell.
enum LoginShellPath {

    private static let beginMarker = "MRKD-PATH:"

    /// Runs the user's login shell as an interactive login shell and reads its
    /// PATH. Returns nil if the shell could not be asked — the caller must say
    /// "unknown" rather than guess. Blocks, so call it off the main thread.
    static func read(timeout: TimeInterval = 4) -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        guard FileManager.default.isExecutableFile(atPath: shell) else { return nil }

        // -l -i so profile *and* rc files are read: PATH is set in .zshrc as
        // often as in .zprofile. The marker separates our answer from anything
        // a noisy startup file prints.
        let script = "printf '\\n\(beginMarker)%s' \"$PATH\""
        guard case .exited(0, let output, _) = Subprocess.run(shell, ["-l", "-i", "-c", script], timeout: timeout),
              let marker = output.range(of: beginMarker, options: .backwards) else { return nil }
        let path = String(output[marker.upperBound...])
        return path.isEmpty ? nil : path
    }
}
