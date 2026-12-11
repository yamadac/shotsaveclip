import Cocoa
import SwiftUI

/// Owns the settings window. It is created on first use and reused afterwards.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: SettingsModel
    private var window: NSWindow?

    init(model: SettingsModel) {
        self.model = model
    }

    func show() {
        let window = self.window ?? makeWindow()
        if !window.isVisible {
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Builds the window. Internal so that the self-check can exercise it.
    func makeWindow() -> NSWindow {
        let view = SettingsView(
            model: model,
            window: { [weak self] in self?.window },
            onHeightChange: { [weak self] height in
                // Never resize from inside a layout pass: do it on the next turn of the run loop.
                DispatchQueue.main.async { self?.fitWindow(toContentHeight: height) }
            })
        let hosting = NSHostingView(rootView: view)
        let firstGuess = hosting.fittingSize
        // The window is sized by hand (see fitWindow). When Auto Layout drove the window
        // size from the SwiftUI content, AppKit on macOS 26 could throw during the first
        // layout ("more Update Constraints in Window passes than there are views").
        hosting.sizingOptions = []

        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsView.width, height: max(firstGuess.height, 200)),
            styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.contentView = hosting
        window.title = Strings.settingsWindowTitle
        window.titleVisibility = .hidden
        // The title bar shows the window background, which is the paper colour.
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = Palette.windowBackground
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        return window
    }

    /// Makes the window as tall as its content, keeping the title bar where it is.
    private func fitWindow(toContentHeight height: CGFloat) {
        guard let window, height > 0 else { return }
        let contentSize = NSSize(width: SettingsView.width, height: height.rounded(.up))
        let frameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize)).size
        var frame = window.frame
        guard abs(frame.height - frameSize.height) > 0.5 || abs(frame.width - frameSize.width) > 0.5 else { return }
        frame.origin.y += frame.height - frameSize.height
        frame.size = frameSize
        window.setFrame(frame, display: true)
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        // The permission or the login item may have been changed in System Settings.
        model.refresh()
    }

    func windowDidResignKey(_ notification: Notification) {
        model.cancelRecording()
    }

    func windowWillClose(_ notification: Notification) {
        model.cancelRecording()
    }
}

/// An accessory app has no menu bar of its own, so ⌘W is handled here.
private final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.type == .keyDown, modifiers == .command, event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
