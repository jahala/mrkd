import Foundation

/// The process half of the Quick Look check: run the commands `QuickLookCheck`
/// chooses and hand their output back to it. Nothing here decides policy.
/// Every function blocks, so call them off the main thread.
enum QuickLookMaintenance {

    /// Runs `pluginkit -m` (read-only) and reports what it says about this copy.
    static func check(appURL: URL) -> QuickLookReport {
        let appPath = appURL.path
        let outsideApplications = QuickLookCheck.isOutsideApplications(appPath: appPath)

        let appex = QuickLookCheck.appexPath(appPath: appPath)
        guard FileManager.default.fileExists(atPath: appex) else {
            // A build without the extension, such as `swift run`.
            return QuickLookReport(
                registration: .couldNotCheck("This copy of mrkd has no Quick Look extension at \(appex)."),
                outsideApplications: outsideApplications
            )
        }

        return QuickLookCheck.report(listOutcome: run(QuickLookCheck.listStep), appPath: appPath)
    }

    /// Runs the steps in order and stops at the first that fails. Returns that
    /// failure in words, or nil when every step succeeded.
    static func perform(_ steps: [QuickLookStep]) -> String? {
        for step in steps {
            if let failure = QuickLookCheck.failure(of: step, run(step)) {
                return failure
            }
        }
        return nil
    }

    static func run(_ step: QuickLookStep, timeout: TimeInterval = 20) -> Subprocess.Outcome {
        Subprocess.run(step.executable, step.arguments, timeout: timeout)
    }
}
