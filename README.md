# ShotSaveClip

**One shortcut. The screenshot is saved to a folder *and* copied to the clipboard.**

[Website](https://yamadac.github.io/shotsaveclip/) · [日本語の説明はこちら](README.ja.md)

macOS can save an area screenshot (⇧⌘4) or copy it (⌃⇧⌘4), but not both at once.
ShotSaveClip does both with a single shortcut, using the standard macOS crosshair, so you
can paste the picture right away — into a chat, a document, or an AI coding tool in the
terminal — and still find the file later.

<img src="docs/images/settings-en.png" width="440" alt="The ShotSaveClip settings window">

## Features

- **One global shortcut** (⇧⌘2 by default). Change it in the settings; collisions that can be detected are shown.
- **The macOS capture you already know.** Drag to select, Space to pick a window, esc to cancel. The crosshair appears immediately.
- **Saved as PNG** in the folder you choose (by default the folder macOS itself saves screenshots to). An existing file is never overwritten.
- **Copied as an image**, not as a file reference, so ⌘V (or Ctrl+V in terminal apps) just works.
- **Stays out of the way.** Menu bar only, starts at login, about 2 MB.
- **Private.** No network access, no analytics, no account.
- English and Japanese.

## Install

Requires macOS 13 or later, on Apple silicon or Intel.

1. Download **ShotSaveClip.dmg** from the [latest release](https://github.com/yamadac/shotsaveclip/releases/latest), open it, and drag ShotSaveClip into Applications.
2. Open ShotSaveClip. macOS shows a warning and does not open it, because the app is not notarized by Apple.
   Close the warning, open **System Settings › Privacy & Security**, scroll down to **Security**, and click **Open Anyway**
   (on macOS 27: **Open**, then **Open Anyway**). If macOS asks once more, choose **Open Anyway** again and enter your password. The button is there for about an hour after you try to open the app.
   This is needed only once. See [Apple's guide](https://support.apple.com/guide/mac-help/mh40616/mac).
3. The settings window opens. Click **Grant Access…**, turn on ShotSaveClip under Screen Recording, and reopen the app when macOS asks.
4. Press **⇧⌘2** and drag over the area you want.

To remove it, quit ShotSaveClip from its menu bar icon and move the app to the Trash.

## Using it

| Action | Result |
|---|---|
| Press the shortcut, drag | The area is saved and copied |
| Space while selecting | Capture a window instead |
| esc | Cancel — nothing is saved, the clipboard is untouched |
| Menu bar icon | Capture, open the folder, settings, quit |

Files are named like the macOS ones: `Screenshot 2026-12-11 at 09.30.15.png`.

## Choosing a shortcut: what is checked, and what cannot be

| Checked | What happens |
|---|---|
| No modifier, or ⇧ only (it would break typing) | Refused. Function keys are fine on their own. |
| A key that macOS or another app owns exclusively (Spotlight's ⌘Space, the app switcher ⌘Tab, Mission Control …) | Refused, with a message |
| An enabled shortcut from System Settings › Keyboard › Keyboard Shortcuts | Warning |
| A command nearly every app has (⌘S Save, ⌘W Close …) or a system one (⇧⌘Q Log Out) | Warning |
| ⌥ or ⌥⇧ with a character key (types a special character) | Warning |

Limits of macOS that you should know about:

- **Shortcuts that other apps registered the usual way cannot be detected.** macOS offers no list of them. If two apps use the same keys, both react — which is how you notice.
- **Keys that macOS itself handles first, such as ⇧⌘3/4/5, never reach the recorder.** Pressing them starts the macOS screenshot. To use one of them, turn it off first in System Settings › Keyboard › Keyboard Shortcuts › Screenshots.
- Reading the menus of every app would need the Accessibility permission. ShotSaveClip asks only for Screen Recording, so it uses a list of common commands instead.

## Build from source

Only the Xcode Command Line Tools are needed (`xcode-select --install`), not Xcode.

```sh
git clone https://github.com/yamadac/shotsaveclip.git
cd shotsaveclip
./build.sh --check     # optional: build and run the self-check
./build.sh --install   # build, put the app into ~/Applications and start it
```

By default the build is ad-hoc signed. macOS then treats every rebuild as a new app and asks
for the Screen Recording permission again. To avoid that, run `./make_cert.sh` once: it
creates a self-signed code-signing certificate in your login keychain, and `build.sh` uses it
from then on.

`./build.sh --universal` builds for Apple silicon and Intel together, and `./make_dmg.sh` packs that build into `build/ShotSaveClip.dmg`.

## How it works

- The shortcut is a Carbon hot key (`RegisterEventHotKey`), stored by key position, so it does not move with the keyboard layout and needs no Accessibility permission.
- A press runs `/usr/sbin/screencapture -i` into a private temporary folder. If a file appears, its PNG data goes to the clipboard (as PNG and TIFF) and the file is moved into the save folder without overwriting.
- "Launch at login" uses `SMAppService`.
- The settings window is SwiftUI; the rest is AppKit. No third-party code.

Design notes, in Japanese: [docs/design-notes.ja.md](docs/design-notes.ja.md).

## Status

A small personal tool, shared as is. Bug reports are welcome, but there is no promise of support.

## License

[MIT](LICENSE)
