import Foundation

/// The user's settings, kept in the app's defaults.
final class Preferences {
    static let shared = Preferences()

    private enum Key {
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let saveDirectory = "saveDirectory"
        static let hasLaunchedBefore = "hasLaunchedBefore"
        static let hasAutoEnabledLoginItem = "hasAutoEnabledLoginItem"
        static let showsSettingsOnNextLaunch = "showsSettingsOnNextLaunch"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hotKey: HotKeyCombo {
        get {
            guard let code = defaults.object(forKey: Key.hotKeyCode) as? Int,
                  let modifiers = defaults.object(forKey: Key.hotKeyModifiers) as? Int,
                  (0..<0xFFFF).contains(code), modifiers >= 0 else { return .fallback }
            return HotKeyCombo(keyCode: UInt32(code), modifiers: UInt32(truncatingIfNeeded: modifiers))
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: Key.hotKeyCode)
            defaults.set(Int(newValue.modifiers), forKey: Key.hotKeyModifiers)
        }
    }

    /// The folder the user picked, if any.
    var customSaveDirectory: URL? {
        get {
            guard let path = defaults.string(forKey: Key.saveDirectory), !path.isEmpty else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        set {
            defaults.set(newValue?.path, forKey: Key.saveDirectory)
        }
    }

    /// Where screenshots go: the picked folder, else the folder macOS itself saves
    /// screenshots to, else the Desktop. The folder is created on first save, and it is
    /// deliberately not touched before that (Desktop access asks for permission).
    var saveDirectory: URL {
        customSaveDirectory ?? Self.systemScreenshotDirectory() ?? Self.desktopDirectory
    }

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Key.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Key.hasLaunchedBefore) }
    }

    var hasAutoEnabledLoginItem: Bool {
        get { defaults.bool(forKey: Key.hasAutoEnabledLoginItem) }
        set { defaults.set(newValue, forKey: Key.hasAutoEnabledLoginItem) }
    }

    /// Set before the app is reopened for the Screen Recording permission.
    var showsSettingsOnNextLaunch: Bool {
        get { defaults.bool(forKey: Key.showsSettingsOnNextLaunch) }
        set { defaults.set(newValue, forKey: Key.showsSettingsOnNextLaunch) }
    }

    static var desktopDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    /// The "Save to" location of the macOS Screenshot app (⇧⌘5 › Options), if one is set.
    static func systemScreenshotDirectory() -> URL? {
        let value = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString)
        guard let location = value as? String, !location.isEmpty else { return nil }
        let path = (location as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
