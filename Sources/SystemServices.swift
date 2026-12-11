import Cocoa
import ServiceManagement

/// The Screen Recording permission. `screencapture` runs as a child of this app, so
/// macOS asks for — and checks — the permission of ShotSaveClip itself.
enum ScreenRecording {
    static var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Shows the macOS prompt the first time, which also adds the app to the list in
    /// System Settings. Later calls show nothing.
    static func request() {
        CGRequestScreenCaptureAccess()
    }

    static func openSystemSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        if let url = URL(string: pane) {
            NSWorkspace.shared.open(url)
        }
    }
}

/// "Launch at login", through SMAppService (macOS 13+).
enum LoginItem {
    enum State: Equatable {
        case on
        case off
        /// Registered, but switched off by the user in System Settings › Login Items.
        case needsApproval
        /// The app runs from a disk image or a quarantine location; registering it
        /// would point the login item at a path that goes away.
        case unavailable
    }

    static var state: State {
        guard isInstalled else { return .unavailable }
        switch SMAppService.mainApp.status {
        case .enabled: return .on
        case .requiresApproval: return .needsApproval
        default: return .off
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// False while the app still sits on its disk image, or runs "translocated"
    /// (macOS does that to a downloaded app that was opened without being moved).
    static var isInstalled: Bool {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.path.contains("/AppTranslocation/") { return false }
        let values = try? bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        return values?.volumeIsReadOnly != true
    }
}

/// Lets only one copy of the app run. The first copy holds a lock on a file for as
/// long as it lives; the lock goes away with the process, also after a crash.
enum InstanceLock {
    private static var descriptor: Int32 = -1

    /// False if another copy holds the lock.
    static func acquire() -> Bool {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ShotSaveClip", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // O_CLOEXEC: child processes (screencapture, the relaunch helper) must not inherit the lock.
        let file = open(directory.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard file >= 0 else { return true } // Cannot tell; running is better than refusing to start.
        if flock(file, LOCK_EX | LOCK_NB) == 0 {
            descriptor = file
            return true
        }
        close(file)
        return false
    }
}

enum Relauncher {
    /// Quits and opens the app again. The new copy is started only after this process
    /// is gone, so it never meets the old one.
    static func relaunch() {
        let waitThenOpen = "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.1; done; /usr/bin/open \"$0\""
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", waitThenOpen, Bundle.main.bundlePath,
                          String(ProcessInfo.processInfo.processIdentifier)]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            NSLog("ShotSaveClip: relaunch failed: %@", String(describing: error))
        }
    }
}
