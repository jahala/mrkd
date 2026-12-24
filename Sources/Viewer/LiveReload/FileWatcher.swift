import Foundation

protocol FileWatcherDelegate: AnyObject {
    func fileWatcher(_ watcher: FileWatcher, didDetectChangeFor url: URL)
    func fileWatcher(_ watcher: FileWatcher, didDetectDeletionOf url: URL)
}

/// Reports when a file changes, goes away, or comes back. Lives on the main
/// thread.
final class FileWatcher {

    private static let missingFileInterval: TimeInterval = 1

    weak var delegate: FileWatcherDelegate?
    private let url: URL
    private var source: DispatchSourceFileSystemObject?
    private var missingFileTimer: Timer?

    init(url: URL) {
        self.url = url
    }

    deinit {
        stop()
    }

    func start() {
        stop()
        if !watch() { waitForFile() }
    }

    func stop() {
        missingFileTimer?.invalidate()
        missingFileTimer = nil
        source?.cancel()
        source = nil
    }

    /// Watches the file at the path now. False when there is none.
    private func watch() -> Bool {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return false }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main
        )
        source.setCancelHandler { close(descriptor) }
        source.setEventHandler { [weak self, unowned source] in self?.handle(source.data) }
        source.resume()
        self.source = source
        return true
    }

    private func handle(_ event: DispatchSource.FileSystemEvent) {
        if event.isDisjoint(with: [.delete, .rename]) {
            delegate?.fileWatcher(self, didDetectChangeFor: url)
            return
        }
        // The file being watched is no longer the one at the path. Most
        // editors save by writing a new file and renaming it over the old
        // one, so look for the new one before calling it deleted.
        stop()
        if watch() {
            delegate?.fileWatcher(self, didDetectChangeFor: url)
        } else {
            waitForFile()
            delegate?.fileWatcher(self, didDetectDeletionOf: url)
        }
    }

    /// Looks for the file once a second until it is back, however long that
    /// takes: a git checkout or a build may bring it back minutes later.
    private func waitForFile() {
        let timer = Timer(timeInterval: Self.missingFileInterval, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            guard watch() else { return }
            timer.invalidate()
            missingFileTimer = nil
            delegate?.fileWatcher(self, didDetectChangeFor: url)
        }
        timer.tolerance = Self.missingFileInterval / 2
        RunLoop.main.add(timer, forMode: .common)
        missingFileTimer = timer
    }
}
