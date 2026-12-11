import Cocoa
import os

/// Runs the macOS `screencapture` tool for an interactive area capture, then copies
/// the image to the clipboard and moves the file into the save folder.
///
/// `screencapture -i` provides the standard crosshair, the Space key for window
/// capture and the shutter sound, and starts immediately because this app is already
/// running when the shortcut is pressed.
final class Capturer {
    /// What went wrong with a capture that was taken. Both parts can apply at once.
    struct Problem {
        /// The tool stopped while writing the picture; nothing was copied or saved.
        var isIncomplete = false
        /// The image did not reach the clipboard.
        var copyFailed = false
        /// Why the image could not be put into the save folder.
        var saveError: Error?
        let saveDirectory: URL
        /// Where the image was left when it could not be saved.
        var keptFile: URL?
    }

    var onProblem: ((Problem) -> Void)?
    /// Called when `screencapture` could not be launched at all.
    var onLaunchFailed: ((Error) -> Void)?

    private struct Session {
        let process: Process
        let workDirectory: URL
        let capturedFile: URL
        let name: String
        let clipboardChangeCount: Int
    }

    /// The capture in progress, from the key press until its result is dealt with.
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "shotsaveclip", category: "capture")

    private var session: Session?
    private let preferences: Preferences
    private let pasteboard: NSPasteboard

    init(preferences: Preferences, pasteboard: NSPasteboard = .general) {
        self.preferences = preferences
        self.pasteboard = pasteboard
    }

    var isCapturing: Bool { session != nil }

    /// Starts a capture. A press while one is in progress is ignored.
    func capture() {
        guard session == nil else { return }

        // The name carries the time of the key press. The tool writes into a private
        // folder first: if the capture is cancelled with esc no file appears there,
        // whatever happens to exist in the save folder under the same name.
        let name = Strings.screenshotName(Date())
        let workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("shotsaveclip-\(UUID().uuidString)", isDirectory: true)
        let capturedFile = workDirectory.appendingPathComponent("capture.png")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // "-t png": without it the tool follows the user's default screenshot format.
        process.arguments = ["-i", "-t", "png", capturedFile.path]
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.finish(reportingProblems: true) }
        }
        do {
            try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
            try process.run()
            session = Session(process: process, workDirectory: workDirectory, capturedFile: capturedFile,
                              name: name, clipboardChangeCount: pasteboard.changeCount)
        } catch {
            try? FileManager.default.removeItem(at: workDirectory)
            onLaunchFailed?(error)
        }
    }

    /// Called when the app quits. A selection still on screen is abandoned; a capture
    /// that has just been taken is saved and copied before the app goes away.
    func finishBeforeQuit() {
        guard let session else { return }
        if session.process.isRunning {
            // Take the session before waiting: waitUntilExit() runs the run loop, and the
            // termination handler must then find nothing left to finish. Nothing is kept,
            // since a file written while the tool was being stopped may be incomplete.
            self.session = nil
            session.process.terminate()
            session.process.waitUntilExit()
            try? FileManager.default.removeItem(at: session.workDirectory)
        } else {
            finish(reportingProblems: false)
        }
    }

    /// Deals with the result of the capture. Runs once per capture: the session is
    /// taken at the start, so a second call (termination handler after a quit) is a no-op.
    private func finish(reportingProblems: Bool) {
        guard let session else { return }
        self.session = nil
        var keepsWorkDirectory = false
        defer {
            if !keepsWorkDirectory {
                try? FileManager.default.removeItem(at: session.workDirectory)
            }
        }

        let status = session.process.terminationStatus
        let fileData = try? Data(contentsOf: session.capturedFile)
        let clipboardChanges = pasteboard.changeCount - session.clipboardChangeCount
        // Public on purpose: these three values say which path was taken, and nothing about the image.
        Self.log.notice("""
            capture ended (status \(status, privacy: .public), \
            file \(fileData == nil ? "no" : "yes", privacy: .public), \
            clipboard changes \(clipboardChanges, privacy: .public))
            """)

        var problem = Problem(saveDirectory: preferences.saveDirectory)
        if let fileData {
            if Self.isCompletePNG(fileData) {
                // Clipboard first: the image stays usable even if saving fails.
                problem.copyFailed = !Self.copyToPasteboard(fileData, pasteboard: pasteboard)
            } else {
                // The tool stopped while writing. Half a picture must not replace the
                // clipboard or land in the folder under a normal name.
                problem.isIncomplete = true
                if !fileData.isEmpty {
                    problem.keptFile = session.capturedFile
                    keepsWorkDirectory = true
                }
            }
        } else if status == 0, clipboardChanges == 1,
                  let clipboardData = Self.pngWrittenByScreencapture(on: pasteboard) {
            // ⌃ was held down when the selection was finished. screencapture then sends
            // the picture to the clipboard and writes no file; it is saved all the same.
            // The picture is only taken if the clipboard changed exactly once since the
            // capture started and holds what screencapture writes (see below).
            do {
                try clipboardData.write(to: session.capturedFile)
            } catch {
                problem.saveError = error
            }
        } else {
            // Cancelled with esc: there is no picture, and nothing must change.
            return
        }

        if !problem.isIncomplete, problem.saveError == nil {
            do {
                try Self.save(session.capturedFile, into: problem.saveDirectory, name: session.name)
            } catch {
                problem.saveError = error
                // Keep the picture where it can be found — under its proper name if possible.
                keepsWorkDirectory = true
                problem.keptFile = session.capturedFile
                let named = session.workDirectory.appendingPathComponent("\(session.name).png")
                if (try? FileManager.default.moveItem(at: session.capturedFile, to: named)) != nil {
                    problem.keptFile = named
                }
            }
        }

        guard problem.isIncomplete || problem.copyFailed || problem.saveError != nil else { return }
        // The error text and the path can name the user's folders, so they stay private in the log.
        Self.log.error("""
            capture problem (incomplete: \(problem.isIncomplete, privacy: .public), \
            copy failed: \(problem.copyFailed, privacy: .public), \
            save error: \(problem.saveError.map { String(describing: $0) } ?? "none"), \
            kept: \(problem.keptFile?.path ?? "none"))
            """)
        if reportingProblems {
            onProblem?(problem)
        }
    }

    /// Puts the image itself (not a file reference) on the clipboard, as PNG and TIFF.
    @discardableResult
    static func copyToPasteboard(_ png: Data, pasteboard: NSPasteboard) -> Bool {
        pasteboard.clearContents()
        let copied = pasteboard.setData(png, forType: .png)
        if let tiff = NSImage(data: png)?.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
        return copied
    }

    /// The picture that `screencapture` itself put on the clipboard, if that is what
    /// the clipboard holds: the tool writes a single item with PNG data and nothing
    /// else (measured on macOS 26). Pictures copied by apps carry more types (TIFF,
    /// file references, HTML …), so they are not mistaken for it.
    static func pngWrittenByScreencapture(on pasteboard: NSPasteboard) -> Data? {
        guard let items = pasteboard.pasteboardItems, items.count == 1, items[0].types == [.png],
              let png = items[0].data(forType: .png), isCompletePNG(png) else { return nil }
        return png
    }

    /// True if the data is a whole PNG file: it starts with the PNG signature and ends
    /// with the IEND chunk, which is written last.
    static func isCompletePNG(_ data: Data) -> Bool {
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let end: [UInt8] = [0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82]
        return data.count >= signature.count + end.count
            && data.prefix(signature.count).elementsEqual(signature)
            && data.suffix(end.count).elementsEqual(end)
    }

    /// Moves `file` into `directory` as "<name>.png" without ever overwriting: if the
    /// name is taken, " (2)", " (3)" … is appended. Creates the folder if needed.
    @discardableResult
    static func save(_ file: URL, into directory: URL, name: String) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        for attempt in 1...999 {
            let fileName = attempt == 1 ? "\(name).png" : "\(name) (\(attempt)).png"
            let destination = directory.appendingPathComponent(fileName)
            do {
                // moveItem fails, rather than replaces, when the destination exists.
                try fileManager.moveItem(at: file, to: destination)
                return destination
            } catch CocoaError.fileWriteFileExists {
                continue
            }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
