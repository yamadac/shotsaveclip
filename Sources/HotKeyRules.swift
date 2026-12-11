import Carbon.HIToolbox

/// Decides which shortcuts are refused and which ones deserve a warning.
///
/// Limits worth knowing:
/// - Shortcuts that other apps registered the usual (non-exclusive) way are invisible
///   to macOS APIs, so they cannot be warned about.
/// - Menu commands of individual apps could only be read with the Accessibility
///   permission. A list of commands that nearly every app has is used instead.
enum HotKeyRules {
    enum Warning: Equatable {
        /// An enabled entry of System Settings › Keyboard › Keyboard Shortcuts uses the same keys.
        case macOSShortcut(name: String?)
        /// Same keys as a system-wide command such as Log Out.
        case systemCommand(name: String)
        /// Same keys as a command nearly every app has, such as Save.
        case appCommand(name: String)
        /// ⌥ (or ⌥⇧) with a character key types a special character.
        case typesCharacter
    }

    /// A shortcut that would get in the way of plain typing is refused: no modifier at
    /// all, or ⇧ alone. Function keys are fine on their own.
    static func isAcceptable(_ combo: HotKeyCombo) -> Bool {
        if KeyNames.isFunctionKey(combo.keyCode) { return true }
        return combo.modifiers & UInt32(cmdKey | optionKey | controlKey) != 0
    }

    static func warnings(for combo: HotKeyCombo,
                         macOSShortcuts: [HotKeyCombo] = SymbolicHotKeys.enabled()) -> [Warning] {
        var result: [Warning] = []
        let known = KnownShortcut.matching(combo)
        if macOSShortcuts.contains(combo) {
            result.append(.macOSShortcut(name: known?.name))
        } else if let known {
            result.append(known.scope == .system ? .systemCommand(name: known.name) : .appCommand(name: known.name))
        }
        let withoutShift = combo.modifiers & ~UInt32(shiftKey)
        if withoutShift == UInt32(optionKey), KeyNames.typesCharacter(combo.keyCode) {
            result.append(.typesCharacter)
        }
        return result
    }
}

/// The shortcuts listed in System Settings › Keyboard › Keyboard Shortcuts.
enum SymbolicHotKeys {
    static func enabled() -> [HotKeyCombo] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let entries = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        let fnFlag = Int(kEventKeyModifierFnMask)
        return entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int, (0..<0xFFFF).contains(code),
                  let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            // Fn is part of every function/arrow key event; on other keys it makes a
            // different shortcut (Fn+Q …) that this app can never be set to.
            if modifiers & fnFlag != 0, !KeyNames.alwaysCarriesFnFlag(UInt32(code)) { return nil }
            return HotKeyCombo(keyCode: UInt32(code), modifiers: UInt32(truncatingIfNeeded: modifiers))
        }
    }
}

/// Well-known commands, used to name what a shortcut collides with.
struct KnownShortcut {
    enum Scope { case system, apps }
    enum Key {
        case character(String)
        case code(Int)
    }

    let key: Key
    let modifiers: Int
    let scope: Scope
    let english: String
    let japanese: String

    var name: String { L(english, japanese) }

    static func matching(_ combo: HotKeyCombo) -> KnownShortcut? {
        let character = KeyNames.character(for: combo.keyCode)
        return all.first { shortcut in
            guard UInt32(shortcut.modifiers) == combo.modifiers else { return false }
            switch shortcut.key {
            case .character(let expected): return expected == character
            case .code(let code): return UInt32(code) == combo.keyCode
            }
        }
    }

    private static func system(_ key: Key, _ modifiers: Int, _ en: String, _ ja: String) -> KnownShortcut {
        KnownShortcut(key: key, modifiers: modifiers, scope: .system, english: en, japanese: ja)
    }

    private static func apps(_ character: String, _ modifiers: Int, _ en: String, _ ja: String) -> KnownShortcut {
        KnownShortcut(key: .character(character), modifiers: modifiers, scope: .apps, english: en, japanese: ja)
    }

    static let all: [KnownShortcut] = [
        system(.character("Q"), cmdKey | shiftKey, "Log Out", "ログアウト"),
        system(.character("Q"), cmdKey | shiftKey | optionKey, "Log Out", "ログアウト"),
        system(.character("Q"), cmdKey | controlKey, "Lock Screen", "画面をロック"),
        system(.code(kVK_Escape), cmdKey | optionKey, "Force Quit", "強制終了"),
        system(.code(kVK_Tab), cmdKey, "Switch Apps", "アプリの切り替え"),
        system(.code(kVK_Space), cmdKey, "Spotlight", "Spotlight"),
        system(.code(kVK_Space), cmdKey | optionKey, "Finder Search", "Finder の検索"),
        system(.code(kVK_Space), controlKey, "Switch Input Source", "入力ソースの切り替え"),
        system(.code(kVK_Space), controlKey | optionKey, "Switch Input Source", "入力ソースの切り替え"),
        system(.code(kVK_Space), cmdKey | controlKey, "Emoji & Symbols", "絵文字と記号"),
        system(.character("3"), cmdKey | shiftKey, "Screenshot", "スクリーンショット"),
        system(.character("4"), cmdKey | shiftKey, "Screenshot", "スクリーンショット"),
        system(.character("5"), cmdKey | shiftKey, "Screenshot", "スクリーンショット"),
        system(.character("3"), cmdKey | shiftKey | controlKey, "Screenshot", "スクリーンショット"),
        system(.character("4"), cmdKey | shiftKey | controlKey, "Screenshot", "スクリーンショット"),
        system(.character("D"), cmdKey | optionKey, "Show/Hide Dock", "Dock の表示/非表示"),

        apps("Q", cmdKey, "Quit", "終了"),
        apps("W", cmdKey, "Close", "閉じる"),
        apps("H", cmdKey, "Hide", "隠す"),
        apps("H", cmdKey | optionKey, "Hide Others", "ほかを隠す"),
        apps("M", cmdKey, "Minimize", "しまう"),
        apps(",", cmdKey, "Settings", "設定"),
        apps("F", cmdKey | controlKey, "Full Screen", "フルスクリーン"),
        apps("C", cmdKey, "Copy", "コピー"),
        apps("V", cmdKey, "Paste", "ペースト"),
        apps("X", cmdKey, "Cut", "カット"),
        apps("A", cmdKey, "Select All", "すべてを選択"),
        apps("Z", cmdKey, "Undo", "取り消す"),
        apps("Z", cmdKey | shiftKey, "Redo", "やり直す"),
        apps("S", cmdKey, "Save", "保存"),
        apps("S", cmdKey | shiftKey, "Save As", "別名で保存"),
        apps("O", cmdKey, "Open", "開く"),
        apps("N", cmdKey, "New", "新規"),
        apps("N", cmdKey | shiftKey, "New Folder / New Window", "新規フォルダ / 新規ウインドウ"),
        apps("P", cmdKey, "Print", "プリント"),
        apps("F", cmdKey, "Find", "検索"),
        apps("G", cmdKey, "Find Next", "次を検索"),
        apps("T", cmdKey, "New Tab", "新規タブ"),
        apps("T", cmdKey | shiftKey, "Reopen Closed Tab", "閉じたタブを開く"),
        apps("R", cmdKey, "Reload", "再読み込み"),
        apps("B", cmdKey, "Bold", "太字"),
        apps("I", cmdKey, "Italic", "斜体"),
        apps("U", cmdKey, "Underline", "下線"),
    ]
}
