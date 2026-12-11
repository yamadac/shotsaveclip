import Carbon.HIToolbox

/// Turns key codes and modifier flags into what is printed on the keys.
enum KeyNames {
    /// Keycap labels for a shortcut: modifiers in the macOS order (⌃⌥⇧⌘), then the key.
    static func keycaps(for combo: HotKeyCombo) -> [String] {
        modifierSymbols(combo.modifiers) + [keyLabel(combo.keyCode)]
    }

    /// Compact form for menus, e.g. "⇧⌘2".
    static func displayString(for combo: HotKeyCombo) -> String {
        keycaps(for: combo).joined()
    }

    static func modifierSymbols(_ modifiers: UInt32) -> [String] {
        var symbols: [String] = []
        if modifiers & UInt32(controlKey) != 0 { symbols.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { symbols.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { symbols.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { symbols.append("⌘") }
        return symbols
    }

    static func keyLabel(_ keyCode: UInt32) -> String {
        if let name = specialKeys[Int(keyCode)] { return name }
        if let index = functionKeys.firstIndex(of: Int(keyCode)) { return "F\(index + 1)" }
        guard let character = character(for: keyCode) else { return "Key \(keyCode)" }
        return keypadKeys.contains(Int(keyCode)) ? "Num \(character)" : character
    }

    static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        functionKeys.contains(Int(keyCode))
    }

    /// Keys whose events always carry the Fn flag (function, arrow and navigation keys).
    static func alwaysCarriesFnFlag(_ keyCode: UInt32) -> Bool {
        isFunctionKey(keyCode) || navigationKeys.contains(Int(keyCode))
    }

    /// True for keys that type a character, as opposed to function and editing keys.
    static func typesCharacter(_ keyCode: UInt32) -> Bool {
        !isFunctionKey(keyCode) && specialKeys[Int(keyCode)] == nil
    }

    /// Replaces the keyboard layout lookup, so that the self-check does not depend on
    /// the layout of the Mac it runs on.
    static var characterOverride: ((UInt32) -> String?)?

    /// The character the key types on the current keyboard layout, uppercased.
    /// Used for display and to match character-based commands such as ⌘S.
    static func character(for keyCode: UInt32) -> String? {
        if let characterOverride { return characterOverride(keyCode) }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let rawLayout = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(rawLayout).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return OSStatus(paramErr)
            }
            return UCKeyTranslate(layout, UInt16(truncatingIfNeeded: keyCode), UInt16(kUCKeyActionDisplay), 0,
                                  UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                  &deadKeyState, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let string = String(utf16CodeUnits: characters, count: length).uppercased()
        let isPrintable = string.unicodeScalars.contains { !CharacterSet.whitespacesAndNewlines.contains($0)
            && !CharacterSet.controlCharacters.contains($0) }
        return isPrintable ? string : nil
    }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let navigationKeys: Set<Int> = [
        kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
        kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete, kVK_Help,
        kVK_ANSI_KeypadEnter, // Fn+Return on a compact keyboard
    ]

    private static let keypadKeys: Set<Int> = [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4,
        kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9,
        kVK_ANSI_KeypadDecimal, kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadDivide,
        kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadEquals, kVK_JIS_KeypadComma,
    ]

    private static let specialKeys: [Int: String] = [
        kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Space: "Space",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "esc", kVK_ANSI_KeypadClear: "⌧",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Help: "Help",
        kVK_JIS_Eisu: "英数", kVK_JIS_Kana: "かな",
    ]
}
