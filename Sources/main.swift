// ShotSaveClip — a tiny menu bar app. One shortcut captures a screen area,
// saves it to a folder and copies it to the clipboard at the same time.

import Cocoa

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
