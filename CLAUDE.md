# CLAUDE.md

Guidance for agents working in this repository.

## What it is

NotarizeDMG is a macOS SwiftUI app (macOS 13.5+, Swift 5, no third-party dependencies) with two modes:

- **Build & Notarize** (default): builds a DMG from a signed `.app` with `create-dmg` (npm), then signs, notarizes and staples it. Requires `create-dmg`; without it the UI shows a notice and the action button is disabled.
- **Notarize DMG**: signs (if needed), notarizes and staples an existing `.dmg`. Needs nothing beyond Xcode's command-line tools.

There is **no Finder/AppleScript path** any more. It was removed on purpose: the Finder often fails to persist the DMG window layout on macOS Tahoe (icon view options, background and arrangement are not written to `.DS_Store`, even though the script sets them). Do not reintroduce AppleScript, Finder automation, `NSAppleEventsUsageDescription` or the `com.apple.security.automation.apple-events` entitlement.

## Layout

```
README.md, README-es.md            User docs (English, Spanish); keep both in sync
Images/                            README screenshots and app icon art
Xcode-project/
  NotarizeDMG.xcodeproj            Scheme and target: NotarizeDMG (file-system synchronized groups:
                                   new files in Model/, Views/, Updater/, Languages/ are picked up automatically)
  NotarizeDMG/
    NotarizeDMGApp.swift           @main, windows (main, Help), menu commands
    NotarizeDMG.entitlements       App Sandbox off (needed to run codesign, xcrun, node, create-dmg)
    Model/
      NotarizationManager.swift    Both workflows, process runner (shell()), create-dmg lookup,
                                   cancel/cleanup, existing-DMG conflict handling
      CreateDMGNoBackground.swift  Runs create-dmg's own pieces through an embedded Node script
      DMGWindowDesign.swift        DMG window layout constants and the transparent arrow PNGs
      CredentialsManager.swift     Credentials model; KeychainHelper.swift stores them as one JSON item
    Views/                         ContentView (main window), DropAreaView, SettingsView, HelpView,
                                   LanguageSelectorView, VisualStyle (AppTheme, glassCard)
    Updater/GitHubUpdateChecker.swift  Checks GitHub Releases (perez987/NotarizeDMG), no Sparkle
    Languages/<lang>.lproj/Localizable.strings  en, es, de, fr, it
```

## How the DMG is built

`create-dmg` (sindresorhus, npm) has no option to change its background. Instead of running its CLI, `CreateDMGNoBackground.prepare` writes a small ES-module Node script plus `background.png` / `background@2x.png` to a temp folder and runs `/usr/bin/env node script.mjs <create-dmg package dir> <app> <output folder> <background> <layout JSON>`. The script mirrors create-dmg 8.x `cli.js`:

- loads `appdmg` from create-dmg's own `node_modules` (via `createRequire`), plus `compose-icon.js` (volume icon) and `sla.js` (license) from the package folder; both are optional
- DMG name `<CFBundleDisplayName|CFBundleName> <CFBundleShortVersionString>.dmg`, format ULFO, filesystem APFS, title ≤ 27 characters
- **does not code-sign**: the next step signs with the identity from Settings (`codesign --timestamp`)
- appdmg's "Target already exists" error is what `NotarizationManager` matches to show the replace-DMG alert; keep that wording reaching the log

If the resolved `create-dmg` is not the npm package (no `cli.js` + `package.json` named `create-dmg` + `appdmg`), `prepare` returns nil and the app runs that binary as is.

Window design (`DMGWindowDesign`): 600 × 320 window, 128-pt icons centred at (150, 105) and (450, 105), no background picture — only a mid-grey arrow on a transparent image 165 pt tall, drawn at 1x and 2x with DPI 72/144. The Finder draws a white window behind any background picture, in Light and Dark mode; the user accepted that. Same design as the sibling project Icns creator (`Scripts/dmg-arrow.swift`).

`create-dmg` is looked up in trusted prefixes only (`/opt/homebrew`, `/usr/local`, system dirs, `~/.nvm`, `~/.volta`, `~/.npm-global`, pnpm, …; see `allowedCreateDMGExecutablePrefixes`). GUI apps get no shell PATH, so `shell()` builds one from the same search paths; that is how `env node` finds Node.

## Build and test

```bash
cd Xcode-project
xcodebuild -project NotarizeDMG.xcodeproj -scheme NotarizeDMG -configuration Debug -derivedDataPath <scratch dir> build
```

There are no unit tests. To check the DMG build without notarizing, compile a tiny harness with `DMGWindowDesign.swift` and `CreateDMGNoBackground.swift` that calls `CreateDMGNoBackground.prepare(...)` and runs the returned invocation on any `.app`, then open the DMG and look at the window. Requires `npm install --global create-dmg` (Node 20+).

## Conventions and cautions

- User-visible strings go through `NSLocalizedString`; add every new key to all five `Localizable.strings` and check them with `plutil -lint`. Strings shown in plain `Text` do not render Markdown (no backticks there); Help bodies do.
- Log messages in `NotarizationManager` are English only (not localized).
- Never run a real notarization (`notarytool submit`) or push/publish without the user's explicit OK: it uses their Apple credentials and is outward-facing.
- Release/publish scripts are not in this repo yet; the user plans to port them from Icns creator later.
- The user writes in Spanish; reply in Spanish.
