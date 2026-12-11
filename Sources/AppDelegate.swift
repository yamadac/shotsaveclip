import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let showSettingsNotification = Notification.Name("io.github.yamadac.shotsaveclip.showSettings")

    private let preferences = Preferences.shared
    private let hotKeys = HotKeyCenter()
    private lazy var shortcuts = ShortcutManager(preferences: preferences, hotKeys: hotKeys)
    private lazy var capturer = Capturer(preferences: preferences)
    private lazy var settings = SettingsWindowController(
        model: SettingsModel(preferences: preferences, shortcuts: shortcuts))

    private var statusItem: NSStatusItem?
    private let captureMenuItem = NSMenuItem()
    private let problemMenuItem = NSMenuItem()

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one copy may run: two would both react to the shortcut.
        guard InstanceLock.acquire() else {
            askRunningCopyToShowSettings()
            NSApp.terminate(nil)
            return
        }
        // Listen right away, so that a second copy started a moment later is heard.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(showSettings), name: Self.showSettingsNotification, object: nil)

        hotKeys.onPressed = { [weak self] in self?.capture() }
        shortcuts.onChange = { [weak self] in self?.updateStatusItem() }
        capturer.onProblem = { [weak self] problem in self?.report(problem) }
        capturer.onLaunchFailed = { [weak self] error in self?.reportLaunchFailure(error) }

        setUpStatusItem()
        shortcuts.activate()
        enableLoginItemOnFirstRun()

        // First launch: show where the shortcut and the permission are. The window
        // also comes back after the app was reopened from it.
        if !preferences.hasLaunchedBefore || preferences.showsSettingsOnNextLaunch {
            preferences.hasLaunchedBefore = true
            preferences.showsSettingsOnNextLaunch = false
            showSettings()
        }
    }

    /// Opening the app again (from Finder, Spotlight …) shows the settings, since a
    /// menu bar app has no other window to bring up.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        capturer.finishBeforeQuit()
    }

    /// A second copy (say, one opened from the disk image while another is installed)
    /// asks the running one to show its settings, then quits. The request is sent
    /// twice in case the running copy is itself only just starting.
    private func askRunningCopyToShowSettings() {
        for attempt in 0..<2 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.4) }
            DistributedNotificationCenter.default().postNotificationName(
                Self.showSettingsNotification, object: nil, userInfo: nil, deliverImmediately: true)
        }
    }

    private func enableLoginItemOnFirstRun() {
        // Only from a real install location, and only once: afterwards the switch in
        // the settings belongs to the user.
        guard !preferences.hasAutoEnabledLoginItem, LoginItem.isInstalled else { return }
        preferences.hasAutoEnabledLoginItem = true
        guard LoginItem.state == .off else { return }
        do {
            try LoginItem.setEnabled(true)
        } catch {
            NSLog("ShotSaveClip: could not enable the login item: %@", String(describing: error))
        }
    }

    // MARK: Capture

    @objc private func captureFromMenu() {
        // Let the menu close first so that it is not in the picture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.capture() }
    }

    private func capture() {
        guard ScreenRecording.isGranted else {
            // The first call brings up the macOS prompt; the settings window explains the rest.
            ScreenRecording.request()
            showSettings()
            return
        }
        capturer.capture()
    }

    private func report(_ problem: Capturer.Problem) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.addButton(withTitle: Strings.ok)

        if problem.isIncomplete {
            alert.messageText = Strings.captureIncompleteTitle
            alert.informativeText = Strings.captureIncompleteInfo
        } else if let saveError = problem.saveError {
            var lines = [(problem.saveDirectory.path as NSString).abbreviatingWithTildeInPath,
                         saveError.localizedDescription, ""]
            if !problem.copyFailed { lines.append(Strings.saveFailedStillOnClipboard) }
            if problem.keptFile != nil { lines.append(Strings.saveFailedKeptFile) }
            alert.messageText = Strings.saveFailedTitle
            alert.informativeText = lines.joined(separator: "\n")
        } else {
            // Saved, but the clipboard refused the image.
            alert.messageText = Strings.copyFailedTitle
            alert.informativeText = Strings.copyFailedButSaved
        }

        // Optional buttons, in the order they are added.
        var actions: [() -> Void] = []
        if problem.saveError != nil, !problem.isIncomplete {
            alert.addButton(withTitle: Strings.openSettings)
            actions.append { [weak self] in self?.showSettings() }
        }
        if let keptFile = problem.keptFile {
            alert.addButton(withTitle: Strings.showKeptFile)
            actions.append { NSWorkspace.shared.activateFileViewerSelecting([keptFile]) }
        }

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        let index = response.rawValue - NSApplication.ModalResponse.alertSecondButtonReturn.rawValue
        if actions.indices.contains(index) {
            actions[index]()
        }
    }

    private func reportLaunchFailure(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = Strings.captureFailedTitle
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        let menu = NSMenu()
        menu.delegate = self

        captureMenuItem.action = #selector(captureFromMenu)
        captureMenuItem.target = self
        menu.addItem(captureMenuItem)

        problemMenuItem.title = Strings.menuShortcutProblem
        problemMenuItem.action = #selector(showSettings)
        problemMenuItem.target = self
        menu.addItem(problemMenuItem)

        let openFolder = NSMenuItem(title: Strings.menuOpenFolder, action: #selector(openSaveFolder), keyEquivalent: "")
        openFolder.target = self
        menu.addItem(openFolder)

        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: Strings.menuSettings, action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: Strings.menuQuit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = menu
        statusItem = item
        updateStatusItem()
    }

    /// Reflects the current shortcut, and whether it is working, in the menu bar.
    private func updateStatusItem() {
        let isWorking = shortcuts.failure == nil
        let symbol = isWorking ? "plus.viewfinder" : "exclamationmark.triangle"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: Strings.appName)
        image?.isTemplate = true
        statusItem?.button?.image = image
        captureMenuItem.title = isWorking
            ? Strings.menuCapture(KeyNames.displayString(for: shortcuts.combo))
            : Strings.menuCaptureWithoutShortcut
        problemMenuItem.isHidden = isWorking
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateStatusItem()
    }

    @objc private func openSaveFolder() {
        let directory = preferences.saveDirectory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(directory)
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = Strings.openFolderFailedTitle
            alert.informativeText = [(directory.path as NSString).abbreviatingWithTildeInPath,
                                     error.localizedDescription].joined(separator: "\n")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func showSettings() {
        settings.show()
    }
}
