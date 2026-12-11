import Carbon.HIToolbox
import Cocoa
import Combine

/// State and actions behind the settings window.
final class SettingsModel: ObservableObject {
    @Published var combo: HotKeyCombo
    @Published var isRecording = false
    /// Modifier keys held down while recording, shown as a live preview.
    @Published var heldModifiers: UInt32 = 0
    /// Why the shortcut was refused or is not working. Shown prominently.
    @Published var problem: String?
    /// Collisions the user should know about. The shortcut works regardless.
    @Published var warnings: [String] = []
    @Published var saveDirectory: URL
    @Published var loginItem: LoginItem.State = .off
    @Published var isScreenRecordingGranted = true

    private let preferences: Preferences
    private let shortcuts: ShortcutManager
    private var keyMonitor: Any?

    init(preferences: Preferences, shortcuts: ShortcutManager) {
        self.preferences = preferences
        self.shortcuts = shortcuts
        combo = shortcuts.combo
        saveDirectory = preferences.saveDirectory
    }

    deinit {
        removeKeyMonitor()
    }

    /// Re-reads everything that can change outside the window.
    func refresh() {
        saveDirectory = preferences.saveDirectory
        loginItem = LoginItem.state
        isScreenRecordingGranted = ScreenRecording.isGranted
        guard !isRecording else { return }
        // Registering again notices a shortcut that another app took in the meantime.
        shortcuts.activate()
        showSavedShortcut()
    }

    // MARK: Shortcut recording

    func toggleRecording() {
        if isRecording {
            cancelRecording()
        } else {
            beginRecording()
        }
    }

    func cancelRecording() {
        guard isRecording else { return }
        stopRecording()
        shortcuts.activate()
        showSavedShortcut()
    }

    private func beginRecording() {
        shortcuts.suspend()
        isRecording = true
        heldModifiers = 0
        problem = nil
        warnings = []
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    private func stopRecording() {
        removeKeyMonitor()
        isRecording = false
        heldModifiers = 0
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }

    /// Handles a key event while recording. Returning nil swallows the event.
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard isRecording else { return event }
        let modifiers = Self.carbonModifiers(event.modifierFlags)
        guard event.type == .keyDown else {
            heldModifiers = modifiers
            return event
        }
        if event.isARepeat { return nil }
        let keyCode = UInt32(event.keyCode)
        if keyCode == UInt32(kVK_Escape), modifiers == 0 {
            cancelRecording()
            return nil
        }
        // Fn with an ordinary key is a different shortcut from the same key without it,
        // and a hot key cannot include Fn. Function and arrow keys always carry the flag.
        if event.modifierFlags.contains(.function), !KeyNames.alwaysCarriesFnFlag(keyCode) {
            problem = Strings.fnNotSupported
            return nil
        }
        let candidate = HotKeyCombo(keyCode: keyCode, modifiers: modifiers)
        guard HotKeyRules.isAcceptable(candidate) else {
            problem = Strings.needsModifier
            return nil
        }
        switch shortcuts.set(candidate) {
        case .success:
            stopRecording()
            showSavedShortcut()
        case .failure(let failure):
            problem = Strings.cannotRegister(failure)
        }
        return nil
    }

    private func showSavedShortcut() {
        combo = shortcuts.combo
        problem = shortcuts.failure.map(Strings.notWorking)
        warnings = shortcuts.failure == nil ? HotKeyRules.warnings(for: combo).map(Strings.warning) : []
    }

    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        return UInt32(modifiers)
    }

    // MARK: Save folder

    func chooseFolder(attachedTo window: NSWindow?) {
        cancelRecording()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = saveDirectory
        panel.prompt = Strings.chooseFolderPrompt
        panel.message = Strings.chooseFolderMessage
        let apply: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.preferences.customSaveDirectory = url
            self.saveDirectory = self.preferences.saveDirectory
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: apply)
        } else {
            apply(panel.runModal())
        }
    }

    // MARK: Login item and permission

    /// The switch shows what the app asked for. If the user turned the item off in
    /// System Settings it is still registered ("needs approval"): the switch stays on,
    /// with a hint, and switching it off removes the registration.
    var wantsLoginItem: Bool {
        loginItem == .on || loginItem == .needsApproval
    }

    func setLoginItem(_ enabled: Bool) {
        guard enabled != wantsLoginItem else { return }
        do {
            try LoginItem.setEnabled(enabled)
        } catch {
            let alert = NSAlert()
            alert.messageText = Strings.loginItemErrorTitle
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        loginItem = LoginItem.state
    }

    func openLoginItemSettings() {
        LoginItem.openSystemSettings()
    }

    func grantScreenRecording() {
        // macOS offers "Quit & Reopen" once the permission is switched on. Either way,
        // come back to this window afterwards so the result is visible.
        preferences.showsSettingsOnNextLaunch = true
        ScreenRecording.request()
        ScreenRecording.openSystemSettings()
    }

    func reopenApp() {
        preferences.showsSettingsOnNextLaunch = true
        Relauncher.relaunch()
    }

    func openRepository() {
        NSWorkspace.shared.open(Strings.repositoryURL)
    }
}
