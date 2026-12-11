// Developer tool, built from the app's sources (everything but main.swift).
//
//   devtool check
//       Self-check of the logic that is easy to break without noticing.
//   devtool render-settings <out.png> [--lang en|ja] [--dark] [--state NAME]
//       Draws the settings window off screen. States: idle, warning, recording,
//       refused, in-use, needs-permission, not-installed.
//   devtool render-icon <out.png>
//       Draws the 1024 px app icon.

import Carbon.HIToolbox
import Cocoa
import SwiftUI

// MARK: - check

var failures = 0

func expect(_ condition: @autoclosure () -> Bool, _ what: String, line: UInt = #line) {
    if condition() {
        print("  ok    \(what)")
    } else {
        failures += 1
        print("  FAIL  \(what)  (line \(line))")
    }
}

func combo(_ key: Int, _ modifiers: Int) -> HotKeyCombo {
    HotKeyCombo(keyCode: UInt32(key), modifiers: UInt32(modifiers))
}

/// US layout for the keys the checks use, so the result is the same on any keyboard.
let usLayout: [Int: String] = [
    kVK_ANSI_A: "A", kVK_ANSI_Q: "Q", kVK_ANSI_S: "S", kVK_ANSI_2: "2", kVK_ANSI_4: "4",
]

func runChecks() {
    Language.override = .english
    KeyNames.characterOverride = { usLayout[Int($0)] }
    defer { KeyNames.characterOverride = nil }

    print("Shortcuts that are refused")
    expect(!HotKeyRules.isAcceptable(combo(kVK_ANSI_A, 0)), "a plain letter is refused")
    expect(!HotKeyRules.isAcceptable(combo(kVK_ANSI_A, shiftKey)), "⇧ + letter is refused")
    expect(!HotKeyRules.isAcceptable(combo(kVK_Space, 0)), "plain Space is refused")
    expect(HotKeyRules.isAcceptable(combo(kVK_ANSI_2, cmdKey | shiftKey)), "⇧⌘2 is accepted")
    expect(HotKeyRules.isAcceptable(combo(kVK_ANSI_A, optionKey)), "⌥A is accepted")
    expect(HotKeyRules.isAcceptable(combo(kVK_F5, 0)), "a function key alone is accepted")

    print("Warnings")
    let noSystemShortcuts: [HotKeyCombo] = []
    expect(HotKeyRules.warnings(for: combo(kVK_ANSI_Q, cmdKey | shiftKey), macOSShortcuts: noSystemShortcuts)
           == [.systemCommand(name: "Log Out")], "⇧⌘Q warns about Log Out")
    expect(HotKeyRules.warnings(for: combo(kVK_ANSI_S, cmdKey), macOSShortcuts: noSystemShortcuts)
           == [.appCommand(name: "Save")], "⌘S warns about Save")
    expect(HotKeyRules.warnings(for: combo(kVK_ANSI_4, cmdKey | shiftKey),
                                macOSShortcuts: [combo(kVK_ANSI_4, cmdKey | shiftKey)])
           == [.macOSShortcut(name: "Screenshot")], "an enabled macOS shortcut is named")
    expect(HotKeyRules.warnings(for: combo(kVK_F13, controlKey), macOSShortcuts: [combo(kVK_F13, controlKey)])
           == [.macOSShortcut(name: nil)], "an unnamed macOS shortcut still warns")
    expect(HotKeyRules.warnings(for: combo(kVK_ANSI_A, optionKey), macOSShortcuts: noSystemShortcuts)
           == [.typesCharacter], "⌥A warns about typing")
    expect(HotKeyRules.warnings(for: combo(kVK_ANSI_2, cmdKey | shiftKey), macOSShortcuts: noSystemShortcuts).isEmpty,
           "⇧⌘2 has no warning")
    expect(HotKeyRules.warnings(for: combo(kVK_F5, optionKey), macOSShortcuts: noSystemShortcuts).isEmpty,
           "⌥F5 has no typing warning")

    print("Key names")
    expect(KeyNames.keycaps(for: combo(kVK_ANSI_Q, cmdKey | shiftKey)) == ["⇧", "⌘", "Q"], "⇧⌘Q keycaps")
    expect(KeyNames.modifierSymbols(UInt32(cmdKey | shiftKey | optionKey | controlKey)) == ["⌃", "⌥", "⇧", "⌘"],
           "modifiers come in the macOS order")
    expect(KeyNames.keyLabel(UInt32(kVK_F12)) == "F12", "function keys are named")
    expect(KeyNames.keyLabel(UInt32(kVK_Space)) == "Space", "Space is named")
    expect(HotKeyCombo(keyCode: 1, modifiers: UInt32(cmdKey) | 0x20000).modifiers == UInt32(cmdKey),
           "flags other than ⌃⌥⇧⌘ are dropped")
    expect(KeyNames.alwaysCarriesFnFlag(UInt32(kVK_F5)) && KeyNames.alwaysCarriesFnFlag(UInt32(kVK_LeftArrow))
           && !KeyNames.alwaysCarriesFnFlag(UInt32(kVK_ANSI_A)), "only function and navigation keys carry Fn")

    print("macOS shortcut list")
    let system = SymbolicHotKeys.enabled()
    expect(!system.isEmpty, "the macOS shortcut list can be read (\(system.count) entries)")
    expect(system.allSatisfy { $0.modifiers & ~HotKeyCombo.modifierMask == 0 }, "entries carry only ⌃⌥⇧⌘")

    print("Preferences")
    let suite = "shotsaveclip.check.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = Preferences(defaults: defaults)
    expect(preferences.hotKey == .fallback, "a fresh install uses ⇧⌘2")
    preferences.hotKey = combo(kVK_ANSI_Q, cmdKey | shiftKey)
    expect(Preferences(defaults: defaults).hotKey == combo(kVK_ANSI_Q, cmdKey | shiftKey), "the shortcut is saved")
    defaults.set(-5, forKey: "hotKeyCode")
    expect(preferences.hotKey == .fallback, "a broken saved value falls back to ⇧⌘2")
    expect(preferences.customSaveDirectory == nil, "no folder is picked at first")
    preferences.customSaveDirectory = URL(fileURLWithPath: "/tmp/shots", isDirectory: true)
    expect(preferences.saveDirectory.path == "/tmp/shots", "the picked folder wins")

    print("File names and saving")
    let date = Date(timeIntervalSince1970: 1_797_000_000)
    let english = Strings.screenshotName(date)
    expect(english.hasPrefix("Screenshot ") && english.contains(" at "), "English name: \(english)")
    Language.override = .japanese
    let japanese = Strings.screenshotName(date)
    expect(japanese.hasPrefix("スクリーンショット ") && !japanese.contains("at"), "Japanese name: \(japanese)")
    Language.override = .english

    let fileManager = FileManager.default
    let work = fileManager.temporaryDirectory.appendingPathComponent("shotsaveclip-check-\(UUID().uuidString)")
    defer { try? fileManager.removeItem(at: work) }
    let destination = work.appendingPathComponent("new folder/shots")
    do {
        try fileManager.createDirectory(at: work, withIntermediateDirectories: true)
        var saved: [URL] = []
        for index in 1...3 {
            let source = work.appendingPathComponent("capture-\(index).png")
            try Data("image \(index)".utf8).write(to: source)
            saved.append(try Capturer.save(source, into: destination, name: "Shot"))
        }
        expect(saved.map(\.lastPathComponent) == ["Shot.png", "Shot (2).png", "Shot (3).png"],
               "a taken name gets a number instead of being overwritten")
        expect((try? String(contentsOf: saved[0], encoding: .utf8)) == "image 1", "the first file is untouched")
        expect(fileManager.fileExists(atPath: destination.path), "a missing folder is created")
    } catch {
        expect(false, "saving threw \(error)")
    }

    print("Clipboard")
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("shotsaveclip.check.\(UUID().uuidString)"))
    defer { pasteboard.releaseGlobally() }
    let image = NSImage(size: NSSize(width: 4, height: 4))
    image.lockFocus()
    NSColor.red.setFill()
    NSRect(x: 0, y: 0, width: 4, height: 4).fill()
    image.unlockFocus()
    if let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
       let png = bitmap.representation(using: .png, properties: [:]) {
        expect(Capturer.copyToPasteboard(png, pasteboard: pasteboard), "copying reports success")
        expect(pasteboard.data(forType: .png) == png, "the PNG itself is on the clipboard")
        expect(pasteboard.data(forType: .tiff) != nil, "a TIFF copy is there too")
        expect(pasteboard.string(forType: .fileURL) == nil, "no file reference is put on the clipboard")
        expect(Capturer.isCompletePNG(png), "a whole PNG is recognised")
        expect(!Capturer.isCompletePNG(png.dropLast(5)) && !Capturer.isCompletePNG(Data()),
               "a cut-off PNG is not")
        expect(Capturer.pngWrittenByScreencapture(on: pasteboard) == nil,
               "a picture copied with other types (PNG + TIFF) is not taken for screencapture's")
        pasteboard.clearContents()
        let lonePNG = NSPasteboardItem()
        lonePNG.setData(png, forType: .png)
        pasteboard.writeObjects([lonePNG])
        expect(Capturer.pngWrittenByScreencapture(on: pasteboard) == png,
               "a lone PNG item, as screencapture writes it, is taken")
        pasteboard.clearContents()
        pasteboard.setString("text", forType: .string)
        expect(Capturer.pngWrittenByScreencapture(on: pasteboard) == nil, "text on the clipboard is not taken")
    } else {
        expect(false, "could not make a test image")
    }

    print("Settings window")
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        let windowDefaults = UserDefaults(suiteName: suite + ".window")!
        defer { windowDefaults.removePersistentDomain(forName: suite + ".window") }
        let windowPreferences = Preferences(defaults: windowDefaults)
        let model = SettingsModel(preferences: windowPreferences,
                                  shortcuts: ShortcutManager(preferences: windowPreferences, hotKeys: HotKeyCenter()))
        let controller = SettingsWindowController(model: model)
        let window = controller.makeWindow()
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let before = window.frame
        model.problem = Strings.cannotRegister(.inUse)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let after = window.frame
        expect(before.height > 300 && after.height > before.height + 10,
               "the window grows when a notice appears (\(before.height) → \(after.height))")
        expect(abs(after.maxY - before.maxY) < 0.5, "the title bar stays where it is")
        model.problem = nil
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        expect(abs(window.frame.height - before.height) < 0.5, "and shrinks back when it goes away")

        // Layout must survive rapid changes and repeated show/hide (AppKit throws
        // if a window keeps asking for constraint updates during layout).
        for round in 0..<40 {
            model.problem = round.isMultiple(of: 2) ? Strings.needsModifier : nil
            model.warnings = round.isMultiple(of: 3) ? [Strings.warning(.typesCharacter)] : []
            model.isScreenRecordingGranted = !round.isMultiple(of: 5)
            if round.isMultiple(of: 8) { window.orderOut(nil) } else { window.orderBack(nil) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        window.orderOut(nil)
        expect(true, "the window survives 40 rapid state changes")
    }

    print("Known shortcuts")
    var seen = Set<String>()
    var duplicates: [String] = []
    for shortcut in KnownShortcut.all {
        let key = "\(shortcut.key)/\(shortcut.modifiers)"
        if !seen.insert(key).inserted { duplicates.append(key) }
    }
    expect(duplicates.isEmpty, "no shortcut is listed twice \(duplicates)")
}

// MARK: - render

@MainActor
func png<Content: View>(of view: Content, dark: Bool, scale: CGFloat = 2) -> Data? {
    let hosting = NSHostingView(rootView: view)
    let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: hosting.fittingSize),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = hosting
    window.orderBack(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    // Controls report their real size only once they are in a window.
    let size = hosting.fittingSize
    window.setContentSize(size)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))

    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    bitmap.size = size
    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
    window.orderOut(nil)
    return bitmap.representation(using: .png, properties: [:])
}

@MainActor
func renderSettings(to path: String, state: String, dark: Bool) -> Bool {
    let suite = "shotsaveclip.render.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = Preferences(defaults: defaults)
    preferences.customSaveDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Screenshots", isDirectory: true)
    let model = SettingsModel(preferences: preferences,
                              shortcuts: ShortcutManager(preferences: preferences, hotKeys: HotKeyCenter()))
    model.loginItem = .on
    model.isScreenRecordingGranted = true

    switch state {
    case "idle":
        break
    case "warning":
        model.combo = combo(kVK_ANSI_Q, cmdKey | shiftKey)
        model.warnings = [Strings.warning(.systemCommand(name: KnownShortcut.matching(model.combo)?.name ?? "Log Out"))]
    case "recording":
        model.isRecording = true
        model.heldModifiers = UInt32(cmdKey | shiftKey)
    case "refused":
        model.isRecording = true
        model.problem = Strings.needsModifier
    case "in-use":
        model.isRecording = true
        model.problem = Strings.cannotRegister(.inUse)
    case "needs-permission":
        model.isScreenRecordingGranted = false
    case "not-installed":
        model.loginItem = .unavailable
    default:
        print("unknown state: \(state)")
        return false
    }

    let view = SettingsView(model: model)
        .environment(\.colorScheme, dark ? .dark : .light)
    guard let data = png(of: view, dark: dark) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

/// The app icon: the logo tile on the macOS icon grid (824 pt tile on a 1024 pt canvas).
struct IconArtwork: View {
    var body: some View {
        LogoMark()
            .frame(width: 824, height: 824)
            .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 8)
            .frame(width: 1024, height: 1024)
    }
}

@MainActor
func renderIcon(to path: String) -> Bool {
    let renderer = ImageRenderer(content: IconArtwork())
    renderer.scale = 1
    guard let image = renderer.cgImage else { return false }
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let data = bitmap.representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

// MARK: - main

let arguments = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    return arguments[index + 1]
}

switch arguments.first {
case "check":
    runChecks()
    print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) FAILED.")
    exit(failures == 0 ? 0 : 1)

case "render-settings" where arguments.count >= 2:
    _ = NSApplication.shared
    Language.override = option("--lang") == "ja" ? .japanese : .english
    let done = MainActor.assumeIsolated {
        renderSettings(to: arguments[1], state: option("--state") ?? "idle", dark: arguments.contains("--dark"))
    }
    exit(done ? 0 : 1)

case "render-icon" where arguments.count >= 2:
    _ = NSApplication.shared
    let done = MainActor.assumeIsolated { renderIcon(to: arguments[1]) }
    exit(done ? 0 : 1)

default:
    print("usage: devtool check | render-settings <out.png> [--lang en|ja] [--dark] [--state NAME] | render-icon <out.png>")
    exit(2)
}
