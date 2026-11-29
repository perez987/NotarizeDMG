# NotarizeDMG

![Platform](https://img.shields.io/badge/macOS-13-orange.svg)
![Swift](https://img.shields.io/badge/Swift-5-blue.svg)
![Xcode](https://img.shields.io/badge/Xcode-16-lavender.svg)
<!-- [![Spanish](https://shields.io/badge/Idioma-Español-green.svg)](README-es.md) -->

  <p align="center">
     <img width=164 src=Images/AppIcon1.png>
  </p>

A macOS SwiftUI utility that notarizes a signed or unsigned DMG image with Apple, all from a single window. In Build & Notarize mode it builds the DMG with `appdmg` first.

| |
|:----:|
| ![Main window](Images/createdmg.png) |

## Features

| | |
|---|---|
| **Two modes** | **Notarize DMG** — sign and notarize an existing `.dmg`. **Build & Notarize** — create a DMG from a `.app`, then sign and notarize it, using `appdmg`, which must be installed. |
| **Drag-and-drop** | Drop a `.dmg` or `.app` onto the window, or use *Browse…* to locate it. |
| **Output folder** | In Build & Notarize mode, pick the folder where the resulting DMG will be saved. The choice is remembered between sessions. |
| **One-click action** | Runs `codesign`, `xcrun notarytool submit --wait`, and `xcrun stapler staple` in sequence (preceded by `appdmg` in Build & Notarize mode). |
| **Cancel** | Stop a running operation at any time with the *Cancel* button. |
| **Live log** | Command output streams into a scrollable log area in real time, with *Copy* and *Clear* buttons. |
| **Secure credentials** | Apple ID, Team ID, signing identity, and app-specific password are stored as a single JSON item in the system Keychain — never plain text. |
| **Settings sheet** | Open with the *Settings…* button or ⌘, to enter / update credentials. |
| **Help sheet** | In-app help covering DMG creation, `appdmg` installation and the DMG window design, opened via the **?** button. |
| **Language system** | English (default), Spanish, French, German, and Italian. Change via the *Language* menu (⌘L). |

## Add-on

NotarizeDMG requires a DMG file (digitally signed or not) as its source. This DMG contains a macOS application digitally signed with an Apple Development ID. There are ways to create the DMG image, including built-in macOS tools, but when you open the DMG in the Finder window, its design is very basic, with a large window and small icons.

To easily create a DMG image with a more elegant look, NotarizeDMG uses the free command-line tool [appdmg](https://github.com/LinusU/node-appdmg) by *LinusU*. It is a simple tool: `appdmg <json-path> <dmg-path>` builds the DMG described by a JSON specification file.

NotarizeDMG adds `appdmg` integration with a Build & Notarize mode that delegates DMG creation to the user's already-installed `appdmg` npm CLI. `appdmg` is required for this mode; the Notarize DMG mode works without it. When it is not installed, the app shows a notice and the *Build & Notarize* button stays disabled.

Earlier versions fell back to an AppleScript + Finder workflow, and later used `create-dmg`. The AppleScript workflow was removed because:

- the Finder often failed to apply the DMG window layout on macOS Tahoe (it worked on Golden Gate)
- AppleScript requires the user to grant permissions in Privacy & Security → Automation
- applying the design to the DMG window was quite slow.

`appdmg` writes the window layout directly into the DMG, without scripting the Finder, so it works on every macOS version and needs no Automation permission.

The prerequisite to have `appdmg` is Node.js installed. There are two ways to get it:

- through the Homebrew package manager (an extra step, but it can help you avoid permissions errors and other issues)
- or with a prebuilt Node.js installer for macOS from [the Node.js website](https://nodejs.org/en/download).

1.- Install Node, either with Homebrew:

- Install Homebrew:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

- Install Node:

```bash
brew install node
```

or with the installer downloaded from [nodejs.org](https://nodejs.org/en/download).

2.- Install appdmg:

```bash
npm install --global appdmg
```

`appdmg` is installed in `/usr/local/bin/appdmg` (Intel Mac) or `/opt/homebrew/bin/appdmg` (Apple Silicon Mac). NotarizeDMG detects it automatically.

### The appdmg.json file

The DMG window design is the same for every DMG, so NotarizeDMG ships one `appdmg.json` inside the app bundle (`Xcode-project/NotarizeDMG/Model/appdmg.json` in the project). Nothing has to be placed anywhere by hand. For each DMG, NotarizeDMG copies it to a temporary folder, fills in the volume `title` (the app name) and the `path` of the `file` entry (the `.app`), draws the arrow image named in `background`, and runs `appdmg <temp>/appdmg.json "<output folder>/<App name> <version>.dmg"`.

```json
{
  "title": "Set by NotarizeDMG",
  "background": "background.png",
  "icon-size": 128,
  "format": "ULFO",
  "filesystem": "APFS",
  "window": {
    "position": { "x": 200, "y": 120 },
    "size": { "width": 600, "height": 320 }
  },
  "contents": [
    { "x": 150, "y": 105, "type": "file", "path": "Set by NotarizeDMG.app" },
    { "x": 450, "y": 105, "type": "link", "path": "/Applications" }
  ]
}
```

The resulting window, and the process is really fast:

- 2 icons: app and Applications link
- 128-point icons in a 600 × 320 window
- no background picture: only the icons and a grey arrow pointing from the app to the Applications link, drawn on a transparent image at 1x and 2x (the Finder shows the window white, in Light and Dark mode alike)
- the DMG is named `<App name> <version>.dmg`; the volume name is limited to 27 characters by appdmg
- the DMG is signed in the next step with the identity set in Settings.

To change the design (window size, icon size or positions), edit `appdmg.json` and rebuild NotarizeDMG; the arrow follows the icon positions.

![DMG window](Images/Finder-createdmg.png)

## Note

- Why does the DMG window have no background picture? It keeps the window clean: only the app, the arrow and the Applications link. The arrow is drawn by the app at build time on a transparent image (`DMGWindowDesign.swift`).

## Requirements

- macOS 13 Ventura or later
- Xcode 15 or later
- An Apple Developer account with a **Developer ID Application** certificate
- An **app-specific password** generated at [appleid.apple.com](https://appleid.apple.com)

## Getting started

1. Open `NotarizeDMG.xcodeproj` in Xcode.
2. In the project editor, set your **Team** under *Signing & Capabilities*.
3. Build and run (`⌘R`).
4. Click **Settings…** (or press ⌘,) and fill in:
   - **Signing Identity** — the full string from Keychain Access, e.g. `Developer ID Application: Your Name (XXXXXXXXXX)`
   - **Apple ID** — your developer Apple ID email
   - **Team ID** — your 10-character team identifier
   - **App-Specific Password** — generated at appleid.apple.com
5. Save (credentials are stored in the system Keychain).
6. Modes:
   - **Notarize DMG mode:** drop (or browse to) a `.dmg`, then click **Notarize**
   - **Build & Notarize mode:** drop (or browse to) a `.app`, choose an output folder, then click **Build & Notarize DMG**.

## Notarization workflow

The app executes the following commands in order:

```bash
# 1. Sign the DMG with a secure timestamp (skipped if already signed)
codesign --sign "<Signing Identity>" --timestamp "<path/to/file.dmg>"

# 2. Submit to Apple and wait for the result
xcrun notarytool submit "<path/to/file.dmg>" \
    --apple-id  "<Apple ID>" \
    --password  "<App-Specific Password>" \
    --team-id   "<Team ID>" \
    --wait

# 3. Attach the notarization ticket to the DMG
xcrun stapler staple "<path/to/file.dmg>"
```
Before the notarization workflow (Build & Notarize mode) → The `appdmg` executable is detected automatically at `/usr/local/bin/appdmg` (Intel) or `/opt/homebrew/bin/appdmg` (Apple Silicon), among other common locations. NotarizeDMG builds the DMG with it and then continues with signing, notarization, and stapling.

## Security notes

- App Sandbox is **disabled** (`com.apple.security.app-sandbox = false`). This is required so the app can invoke `codesign`, `xcrun`, `node` and `appdmg` as child processes.
- All four credentials are stored as a single JSON item in the system Keychain under the service name `perez987.notarizedmg` using `kSecAttrAccessibleWhenUnlocked`. They are never written to disk in plain text.
- The app password field uses `SecureField` and is never logged.
- Legacy per-field Keychain items (from earlier versions) are automatically migrated to the combined format on first launch and then deleted.
