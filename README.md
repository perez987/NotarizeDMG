# NotarizeDMG

![Platform](https://img.shields.io/badge/macOS-13-orange.svg)
![Swift](https://img.shields.io/badge/Swift-5-blue.svg)
![Xcode](https://img.shields.io/badge/Xcode-16-lavender.svg)
<!-- [![Spanish](https://shields.io/badge/Idioma-Español-green.svg)](README-es.md) -->

  <p align="center">
     <img width=164 src=Images/AppIcon1.png>
  </p>

A macOS SwiftUI utility that notarizes a signed or unsigned DMG image with Apple, all from a single window. In Build & Notarize mode it builds the DMG with `create-dmg` first.

| |
|:----:|
| ![Main window](Images/createdmg.png) |

## Features

| | |
|---|---|
| **Two modes** | **Notarize DMG** — sign and notarize an existing `.dmg`. **Build & Notarize** — create a DMG from a `.app`, then sign and notarize it, using `create-dmg`, which must be installed. |
| **Drag-and-drop** | Drop a `.dmg` or `.app` onto the window, or use *Browse…* to locate it. |
| **Output folder** | In Build & Notarize mode, pick the folder where the resulting DMG will be saved. The choice is remembered between sessions. |
| **One-click action** | Runs `codesign`, `xcrun notarytool submit --wait`, and `xcrun stapler staple` in sequence (preceded by `create-dmg` in Build & Notarize mode). |
| **Cancel** | Stop a running operation at any time with the *Cancel* button. |
| **Live log** | Command output streams into a scrollable log area in real time, with *Copy* and *Clear* buttons. |
| **Secure credentials** | Apple ID, Team ID, signing identity, and app-specific password are stored as a single JSON item in the system Keychain — never plain text. |
| **Settings sheet** | Open with the *Settings…* button or ⌘, to enter / update credentials. |
| **Help sheet** | In-app help covering DMG creation, `create-dmg` installation and the DMG window design, opened via the **?** button. |
| **Language system** | English (default), Spanish, French, German, and Italian. Change via the *Language* menu (⌘L). |

## Add-on

NotarizeDMG requires a DMG file (digitally signed or not) as its source. This DMG contains a macOS application digitally signed with an Apple Development ID. There are ways to create the DMG image, including built-in macOS tools, but when you open the DMG in the Finder window, its design is very basic, with a large window and small icons.

To easily create a DMG image with a more elegant look, I like the free command-line tool [create-dmg](https://github.com/sindresorhus/create-dmg) by *Sindresorhus*.

NotarizeDMG adds `create-dmg` integration with a Build & Notarize mode that delegates DMG creation to the user's already-installed `create-dmg` npm CLI. `create-dmg` is required for this mode; the Notarize DMG mode works without it. When it is not installed, the app shows a notice and the *Build & Notarize* button stays disabled.

Earlier versions fell back to an AppleScript + Finder workflow when `create-dmg` was missing. It was removed because:

- the Finder often failed to apply the DMG window layout on macOS Tahoe (it worked on Golden Gate)
- AppleScript requires the user to grant permissions in Privacy & Security → Automation
- applying the design to the DMG window was quite slow.

`create-dmg` writes the window layout directly into the DMG, without scripting the Finder, so it works on every macOS version and needs no Automation permission.

The prerequisite to have `create-dmg` is Node.js 20 or later installed. One way to install Node is through the Homebrew package manager. While this is an extra step compared to installing Node directly from its own installer, it can help you avoid permissions errors and other issues.

1.- Install Homebrew:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

2.- Install Node:

`brew install node`

3.- Install create-dmg:

- Run<br>`npm install --global create-dmg`
- Optional: If you get a message about<br>`allow-scripts=fs-xattr,macos-alias`<br>run<br>`npm config set allow-scripts=fs-xattr,macos-alias --location=user`
- `create-dmg` is available in `/usr/local/bin/create-dmg` (Intel Mac) or `/opt/homebrew/bin/create-dmg` (Silicon Mac)

NotarizeDMG uses `create-dmg`'s own building blocks (its bundled `appdmg`, the volume icon and the license agreement) with its own window design, and the process is really fast:

- 2 icons: app and Applications link
- 128-point icons in a 600 × 320 window
- no background picture: only the icons and a grey arrow pointing from the app to the Applications link (the Finder shows the window white, in Light and Dark mode alike)
- the open disk image icon has the application icon integrated
- the DMG is signed in the next step with the identity set in Settings.

| create-dmg |
|:----|
| ![create-dmg](Images/Finder-createdmg.png) |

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
Before the notarization workflow (Build & Notarize mode) → The `create-dmg` binary is detected automatically at `/usr/local/bin/create-dmg` (Intel) or `/opt/homebrew/bin/create-dmg` (Apple Silicon), among other common locations. NotarizeDMG builds the DMG with it and then continues with signing, notarization, and stapling.

## Security notes

- App Sandbox is **disabled** (`com.apple.security.app-sandbox = false`). This is required so the app can invoke `codesign`, `xcrun`, `node` and `create-dmg` as child processes.
- All four credentials are stored as a single JSON item in the system Keychain under the service name `perez987.notarizedmg` using `kSecAttrAccessibleWhenUnlocked`. They are never written to disk in plain text.
- The app password field uses `SecureField` and is never logged.
- Legacy per-field Keychain items (from earlier versions) are automatically migrated to the combined format on first launch and then deleted.
