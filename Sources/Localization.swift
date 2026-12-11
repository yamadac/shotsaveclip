import Foundation

/// The app localizes itself in code (Info.plist lists the languages under
/// CFBundleLocalizations): every string is checked by the compiler and there are no
/// resource files to get out of step.
enum Language {
    case english, japanese

    /// Fixed language for the self-check and the preview renderer.
    static var override: Language?

    static var current: Language {
        if let override { return override }
        // Follows the system language order and the per-app language setting.
        let best = Bundle.preferredLocalizations(from: ["en", "ja"]).first ?? "en"
        return best.hasPrefix("ja") ? .japanese : .english
    }
}

/// Picks the string for the current language.
func L(_ english: String, _ japanese: String) -> String {
    Language.current == .japanese ? japanese : english
}

enum Strings {
    static let appName = "ShotSaveClip"
    static let repositoryURL = URL(string: "https://github.com/yamadac/shotsaveclip")!

    // MARK: Menu

    static func menuCapture(_ shortcut: String) -> String {
        L("Capture Area (\(shortcut))", "撮影（\(shortcut)）")
    }
    static var menuCaptureWithoutShortcut: String { L("Capture Area", "撮影") }
    static var menuShortcutProblem: String {
        L("Shortcut isn't working — Open Settings…", "ショートカットが動いていません — 設定を開く…")
    }
    static var menuOpenFolder: String { L("Open Screenshots Folder", "保存先フォルダを開く") }
    static var menuSettings: String { L("Settings…", "設定…") }
    static var menuQuit: String { L("Quit ShotSaveClip", "ShotSaveClip を終了") }

    // MARK: Settings window

    static var settingsWindowTitle: String { L("ShotSaveClip Settings", "ShotSaveClip の設定") }
    static var tagline: String {
        L("Capture once — saved and ready to paste.", "撮って、保存して、そのまま貼る。")
    }
    static var shortcutSection: String { L("Shortcut", "ショートカット") }
    static var clickToChange: String { L("Click to change", "クリックして変更") }
    static var pressNewShortcut: String { L("Press the new shortcut", "新しいキーを押してください") }
    static var escToCancel: String { L("esc to cancel", "esc で取り消し") }
    static var changeShortcutHelp: String { L("Change the capture shortcut", "撮影のショートカットを変更") }

    static var needsModifier: String {
        L("Combine the key with ⌘, ⌥ or ⌃. A key used for typing can't be a shortcut by itself.",
          "⌘・⌥・⌃ のどれかと組み合わせてください。文字を打つキーだけでは登録できません。")
    }

    static var fnNotSupported: String {
        L("The Fn (🌐) key can't be part of a shortcut. Use ⌘, ⌥, ⌃ or ⇧.",
          "Fn（🌐）キーはショートカットに使えません。⌘・⌥・⌃・⇧ を使ってください。")
    }

    static func cannotRegister(_ failure: HotKeyCenter.Failure) -> String {
        switch failure {
        case .inUse:
            return L("macOS or another app already owns this shortcut. Try a different one.",
                     "このキーは macOS かほかのアプリが使っているため、登録できません。別のキーを押してください。")
        case .system(let code):
            return L("This shortcut couldn't be registered (error \(code)). Try a different one.",
                     "このキーは登録できませんでした（エラー \(code)）。別のキーを押してください。")
        }
    }

    static func notWorking(_ failure: HotKeyCenter.Failure) -> String {
        switch failure {
        case .inUse:
            return L("macOS or another app owns this shortcut, so it isn't working. Choose a different one.",
                     "このショートカットは macOS かほかのアプリが使っているため、いまは動いていません。別のキーに変更してください。")
        case .system(let code):
            return L("This shortcut couldn't be registered, so it isn't working (error \(code)).",
                     "このショートカットは登録できなかったため、いまは動いていません（エラー \(code)）。")
        }
    }

    static func warning(_ warning: HotKeyRules.Warning) -> String {
        switch warning {
        case .macOSShortcut(let name?):
            return L("Conflicts with the macOS shortcut “\(name)”. Turn that one off in System Settings › Keyboard › Keyboard Shortcuts, or choose another.",
                     "macOS のショートカット「\(name)」と重なっています。システム設定 › キーボード › キーボードショートカット でそちらをオフにするか、別のキーにしてください。")
        case .macOSShortcut(nil):
            return L("Conflicts with a macOS shortcut. Turn that one off in System Settings › Keyboard › Keyboard Shortcuts, or choose another.",
                     "macOS のショートカットと重なっています。システム設定 › キーボード › キーボードショートカット でそちらをオフにするか、別のキーにしてください。")
        case .systemCommand(let name):
            return L("Same keys as “\(name)” in macOS. While ShotSaveClip is running, it takes over.",
                     "macOS の「\(name)」と同じキーです。ShotSaveClip が動いている間は、こちらが優先されます。")
        case .appCommand(let name):
            return L("Same keys as “\(name)” in most apps. While ShotSaveClip is running, that command can't be used from the keyboard.",
                     "多くのアプリの「\(name)」と同じキーです。ShotSaveClip が動いている間は、その操作がキーでは使えなくなります。")
        case .typesCharacter:
            return L("⌥ combinations type special characters. That character can no longer be typed.",
                     "⌥ との組み合わせは記号の入力に使われます。その記号がキーで打てなくなります。")
        }
    }

    static var saveToSection: String { L("Save to", "保存先") }
    static var changeFolder: String { L("Change…", "変更…") }
    static var chooseFolderPrompt: String { L("Choose", "選択") }
    static var chooseFolderMessage: String {
        L("Choose the folder screenshots are saved to.", "スクリーンショットの保存先フォルダを選んでください。")
    }

    static var launchAtLogin: String { L("Launch at login", "ログイン時に起動") }
    static var loginNeedsApproval: String {
        L("Waiting for approval in System Settings › General › Login Items.",
          "システム設定 › 一般 › ログイン項目 で許可待ちです。")
    }
    static var loginOpenSettings: String { L("Open", "開く") }
    static var loginMoveToApplications: String {
        L("Move ShotSaveClip to the Applications folder to turn this on.",
          "ShotSaveClip をアプリケーションフォルダに移すと、オンにできます。")
    }
    static var loginItemErrorTitle: String {
        L("The login item couldn't be changed", "ログイン時の起動を切り替えられませんでした")
    }

    static var screenRecording: String { L("Screen Recording permission", "画面収録の許可") }
    static var granted: String { L("Granted", "許可済み") }
    static var grantAccess: String { L("Grant Access…", "許可する…") }
    static var screenRecordingHint: String {
        L("Needed to capture the screen. After turning it on, reopen ShotSaveClip.",
          "撮影に必要です。オンにしたあと、ShotSaveClip を開き直してください。")
    }
    static var reopenApp: String { L("Reopen", "開き直す") }

    static func version(_ number: String) -> String { L("Version \(number)", "バージョン \(number)") }
    static var sourceLink: String { "GitHub" }

    // MARK: Capture

    /// Same pattern as macOS: "Screenshot 2026-12-11 at 09.30.15".
    static func screenshotName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = L("yyyy-MM-dd 'at' HH.mm.ss", "yyyy-MM-dd HH.mm.ss")
        return L("Screenshot", "スクリーンショット") + " " + formatter.string(from: date)
    }

    static var saveFailedTitle: String { L("The screenshot couldn't be saved", "スクリーンショットを保存できませんでした") }
    static var saveFailedStillOnClipboard: String {
        L("The image is on the clipboard, so you can still paste it.",
          "画像はクリップボードに入っているので、貼り付けはできます。")
    }
    static var openFolderFailedTitle: String {
        L("The screenshots folder couldn't be opened", "保存先フォルダを開けませんでした")
    }
    static var saveFailedKeptFile: String {
        L("The picture itself was kept in a temporary folder.", "画像そのものは、一時フォルダに残してあります。")
    }
    static var showKeptFile: String { L("Show the Picture", "画像を表示") }
    static var copyFailedTitle: String {
        L("The screenshot couldn't be copied to the clipboard", "スクリーンショットをクリップボードにコピーできませんでした")
    }
    static var copyFailedButSaved: String { L("The file was saved.", "ファイルは保存されています。") }
    static var captureIncompleteTitle: String {
        L("The capture didn't finish properly", "撮影が正しく終わりませんでした")
    }
    static var captureIncompleteInfo: String {
        L("Nothing was copied or saved. Please capture again.", "コピーも保存もしていません。もう一度撮ってください。")
    }
    static var captureFailedTitle: String { L("The capture couldn't be started", "撮影を始められませんでした") }
    static var ok: String { "OK" }
    static var openSettings: String { L("Open Settings", "設定を開く") }
}
