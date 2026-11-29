# CLAUDE.md

Guidance for agents working in this repository.

## What it is

NotarizeDMG is a macOS SwiftUI app (macOS 13.5+, Swift 5, no third-party dependencies) with two modes:

- **Build & Notarize** (default): builds a DMG from a signed `.app` with `appdmg` (LinusU/node-appdmg, npm), then signs, notarizes and staples it. Requires `appdmg`; without it the UI shows a notice and the action button is disabled.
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
    NotarizeDMG.entitlements       App Sandbox off (needed to run codesign, xcrun, node, appdmg)
    Model/
      NotarizationManager.swift    Both workflows, process runner (shell()), appdmg lookup,
                                   cancel/cleanup, existing-DMG conflict handling
      AppdmgBuilder.swift          Fills in the appdmg.json template per app, returns appdmg's arguments
      appdmg.json                  The DMG window spec (bundled resource, same for every DMG)
      DMGWindowDesign.swift        Arrow layout (read from appdmg.json) and the transparent arrow PNGs
      CredentialsManager.swift     Credentials model; KeychainHelper.swift stores them as one JSON item
    Views/                         ContentView (main window), DropAreaView, SettingsView, HelpView,
                                   LanguageSelectorView, VisualStyle (AppTheme, glassCard)
    Updater/GitHubUpdateChecker.swift  Checks GitHub Releases (perez987/NotarizeDMG), no Sparkle
    Languages/<lang>.lproj/Localizable.strings  en, es, de, fr, it
```

## How the DMG is built

The app runs `appdmg <json-path> <dmg-path>` (LinusU/node-appdmg, `npm install --global appdmg`; a `#!/usr/bin/env node` script). No create-dmg, no embedded Node script, no volume icon, no license agreement.

- The window spec is `Model/appdmg.json`, copied into the app bundle by the synchronized `Model` group and read with `Bundle.main.url(forResource: "appdmg", withExtension: "json")`. It is the same for every DMG: window size and position, `icon-size`, icon positions, format ULFO, filesystem APFS, `background`.
- `AppdmgBuilder.prepare` loads it, sets `title` (`CFBundleDisplayName|CFBundleName`, else the `.app` file name; cut to 27 characters, an appdmg/macos-alias limit) and the `path` of the first `file` entry (absolute `.app` path), draws the arrow as `background.png` / `background@2x.png` next to the filled-in JSON in a temp folder (spec paths are relative to the JSON file), and returns `[json, "<output>/<name> <version>.dmg"]`. The caller deletes the temp folder.
- appdmg itself does **not code-sign** here (no `code-sign` key): the next step signs with the identity from Settings (`codesign --timestamp`).
- appdmg's "Target already exists" error is what `NotarizationManager` matches to show the replace-DMG alert; keep that wording reaching the log. appdmg writes progress and errors to stderr.

Window design (`DMGWindowDesign`): 600 × 320 window, 128-pt icons centred at (150, 105) and (450, 105), no background picture — only a mid-grey arrow on a transparent image (window width × lowest icon y + 60 pt), drawn at 1x and 2x with DPI 72/144; appdmg joins them into a Retina TIFF. The arrow geometry is read from `appdmg.json`, so editing the JSON moves the arrow too; `DMGWindowDesign.defaultLayout` must match the JSON. The Finder draws a white window behind any background picture, in Light and Dark mode; the user accepted that. Same design as the sibling project Icns creator (`Scripts/dmg-arrow.swift`).

`appdmg` is looked up in trusted prefixes only (`/opt/homebrew`, `/usr/local`, system dirs, `~/.nvm`, `~/.volta`, `~/.npm-global`, pnpm, …; see `allowedToolExecutablePrefixes`). GUI apps get no shell PATH, so `shell()` builds one from the same search paths (`toolSearchPaths`); that is how appdmg's `env node` finds Node. Node may come from Homebrew (`/opt/homebrew/bin`, `/usr/local/bin`) or the nodejs.org installer (`/usr/local/bin`); both are covered. Help (`help_step2_body`) and README document both ways.

## Build and test

```bash
cd Xcode-project
xcodebuild -project NotarizeDMG.xcodeproj -scheme NotarizeDMG -configuration Debug -derivedDataPath <scratch dir> build
```

There are no unit tests. To check the DMG build without notarizing, compile a tiny harness with `DMGWindowDesign.swift` and `AppdmgBuilder.swift` that calls `AppdmgBuilder.prepare(appURL:outputFolder:templateURL:)` (pass `Model/appdmg.json`, there is no bundle) and runs `appdmg` with the returned arguments on any `.app`, then open the DMG and look at the window. Requires `npm install --global appdmg`.

## Conventions and cautions

- User-visible strings go through `NSLocalizedString`; add every new key to all five `Localizable.strings` and check them with `plutil -lint`. Strings shown in plain `Text` do not render Markdown (no backticks there); Help bodies do.
- Log messages in `NotarizationManager` are English only (not localized).
- Never run a real notarization (`notarytool submit`) or push/publish without the user's explicit OK: it uses their Apple credentials and is outward-facing.
- Release/publish scripts are not in this repo yet; the user plans to port them from Icns creator later.
- The user writes in Spanish; reply in Spanish.
