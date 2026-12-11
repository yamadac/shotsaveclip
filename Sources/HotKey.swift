import Carbon.HIToolbox

/// A global shortcut: a physical key (virtual key code) plus Carbon modifier flags.
///
/// The key is stored by position, not by character, so the shortcut does not change
/// with the keyboard layout (⇧2 types `"` on a JIS keyboard and `@` on an ANSI one).
struct HotKeyCombo: Equatable {
    static let modifierMask = UInt32(cmdKey | shiftKey | optionKey | controlKey)
    /// The shortcut of a fresh install: ⇧⌘2 — next to ⇧⌘3/4/5 and unused by macOS.
    static let fallback = HotKeyCombo(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey))

    let keyCode: UInt32
    let modifiers: UInt32

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Self.modifierMask
    }
}

/// Registers one global shortcut through Carbon's `RegisterEventHotKey`.
/// Carbon hot keys need no Accessibility or Input Monitoring permission.
final class HotKeyCenter {
    enum Failure: Error, Equatable {
        /// macOS or another app owns the shortcut exclusively.
        case inUse
        case system(OSStatus)
    }

    fileprivate static let signature: OSType = 0x5353_4331 // 'SSC1'

    var onPressed: (() -> Void)?
    private(set) var active: HotKeyCombo?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), hotKeyEventHandler, 1, &spec,
                                         Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
        if status != noErr {
            NSLog("ShotSaveClip: InstallEventHandler failed (%d)", status)
        }
    }

    deinit {
        unregister()
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    /// Replaces the registered shortcut with `combo`.
    ///
    /// Apps normally register shortcuts non-exclusively and macOS has no API to list
    /// them, so a clash with such an app cannot be detected: both apps simply react.
    /// What can be detected is an *exclusive* owner (Spotlight, Mission Control, the
    /// app switcher …). A normal registration would succeed but never fire, so an
    /// exclusive registration is attempted first as a probe.
    @discardableResult
    func register(_ combo: HotKeyCombo) -> Result<Void, Failure> {
        unregister()
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let target = GetApplicationEventTarget()

        var probe: EventHotKeyRef?
        let probeStatus = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, target,
                                              OptionBits(kEventHotKeyExclusive), &probe)
        if let probe { UnregisterEventHotKey(probe) }
        guard probeStatus == noErr else {
            return .failure(probeStatus == OSStatus(eventHotKeyExistsErr) ? .inUse : .system(probeStatus))
        }

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, target, 0, &ref)
        guard status == noErr, let ref else {
            return .failure(status == OSStatus(eventHotKeyExistsErr) ? .inUse : .system(status))
        }
        hotKeyRef = ref
        active = combo
        return .success(())
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        active = nil
    }

    fileprivate func handlePress() {
        onPressed?()
    }
}

/// Carbon calls back through a C function pointer; `userData` carries the center.
private func hotKeyEventHandler(_: EventHandlerCallRef?, _ event: EventRef?,
                                _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, id.signature == HotKeyCenter.signature else { return OSStatus(eventNotHandledErr) }
    Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue().handlePress()
    return noErr
}

/// Keeps the saved shortcut and its registration in step.
final class ShortcutManager {
    /// The saved shortcut. It may be inactive: see `failure`.
    private(set) var combo: HotKeyCombo
    /// Why the saved shortcut is not working, if it is not.
    private(set) var failure: HotKeyCenter.Failure?
    var onChange: (() -> Void)?

    private let preferences: Preferences
    private let hotKeys: HotKeyCenter

    init(preferences: Preferences, hotKeys: HotKeyCenter) {
        self.preferences = preferences
        self.hotKeys = hotKeys
        combo = preferences.hotKey
    }

    /// Registers the saved shortcut: at launch, after recording is cancelled, and
    /// whenever the settings window opens (another app may have taken it meanwhile).
    func activate() {
        switch hotKeys.register(combo) {
        case .success: failure = nil
        case .failure(let reason): failure = reason
        }
        onChange?()
    }

    /// Releases the shortcut while a new one is being recorded, so that pressing the
    /// current keys reaches the recorder instead of starting a capture.
    func suspend() {
        hotKeys.unregister()
    }

    /// Tries `newCombo`. On success it is saved; on failure nothing is registered and
    /// the saved shortcut stays as it was (call `activate()` to restore it).
    func set(_ newCombo: HotKeyCombo) -> Result<Void, HotKeyCenter.Failure> {
        let result = hotKeys.register(newCombo)
        if case .success = result {
            combo = newCombo
            preferences.hotKey = newCombo
            failure = nil
            onChange?()
        }
        return result
    }
}
