# CLAUDE.md

Guidance for agents working in this repository.

## What it is

NotarizeDMG is a macOS SwiftUI app (macOS 13.5+, Swift 5, no third-party dependencies) with two modes:

- **Build & Notarize** (default): builds a DMG from a signed `.app` with a built-in Swift port of `appdmg` (LinusU/node-appdmg), then signs, notarizes and staples it. Needs no Node/npm.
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
    NotarizeDMG.entitlements       App Sandbox off (needed to run codesign, xcrun, hdiutil, ditto)
    Model/
      NotarizationManager.swift    Both workflows, process runner (shell()), cancel/cleanup,
                                   existing-DMG conflict handling
      AppdmgBuilder.swift          Fills in the appdmg.json template per app, parses it into a Spec
      AppdmgPipeline.swift         Swift port of appdmg's lib/appdmg.js (hdiutil, ditto, tiffutil, bless)
      DSStoreWriter.swift          Swift port of ds-store + macos-alias (.DS_Store and background alias)
      appdmg.json                  The DMG window spec (bundled resource, same for every DMG)
      DMGWindowDesign.swift        Arrow layout (read from appdmg.json) and the transparent arrow PNGs
      CredentialsManager.swift     Credentials model; KeychainHelper.swift stores them as one JSON item
    Views/                         ContentView (main window), DropAreaView, SettingsView, HelpView,
                                   LanguageSelectorView, VisualStyle (AppTheme, glassCard)
    Updater/GitHubUpdateChecker.swift  Checks GitHub Releases (perez987/NotarizeDMG), no Sparkle
    Languages/<lang>.lproj/Localizable.strings  en, es, de, fr, it
```

## How the DMG is built

The app builds the DMG itself with a Swift port of appdmg 0.6.6 (LinusU/node-appdmg, MIT) and of its `ds-store` 0.1.6 and `macos-alias` 0.2.12 dependencies. No Node, no npm, no native modules, no create-dmg, no volume icon, no license agreement. The original sources (github.com/LinusU/node-appdmg, node-ds-store, node-alias) are the reference the port follows; they are not in this repo.

- The window spec is `Model/appdmg.json` (appdmg's format), copied into the app bundle by the synchronized `Model` group and read with `Bundle.main.url(forResource: "appdmg", withExtension: "json")`. It is the same for every DMG: window size and position, `icon-size`, icon positions, format ULFO, filesystem APFS, `background`.
- `AppdmgBuilder.prepare` loads it, sets `title` (`CFBundleDisplayName|CFBundleName`, else the `.app` file name; cut to 27 characters, the alias record's volume-name limit) and the `path` of the first `file` entry (absolute `.app` path), draws the arrow as `background.png` / `background@2x.png` in a temp folder, and returns an `Invocation` with the parsed `Spec` and `"<output>/<name> <version>.dmg"`. The caller deletes the temp folder.
- `AppdmgBuilder.build` (`AppdmgPipeline.swift`) runs appdmg's steps: create the target exclusively ("Target already exists" → `PipelineError.targetExists`, which `NotarizationManager` turns into the replace-DMG alert), `du -sm` for the size, `hdiutil create`/`attach`, `.background` with `tiffutil -cathidpicheck` (1x + @2x → Retina TIFF), symlinks, `ditto` the `.app`, write `.DS_Store` (`DSStoreWriter`), `bless` (skipped on APFS), `hdiutil detach`/`convert`. Every tool runs through the manager's `shell()` (quiet, output shown on failure), so Cancel interrupts it; cleanup (detach, temp image, target on failure) always runs.
- `DSStoreWriter` fills ds-store's fixed empty "Bud1" store (embedded as byte runs) with one leaf node of records (`vSrn`, `bwsp`, `icvp` with the background alias, `Iloc` per item). Its output was checked against Node appdmg: identical records, except the alias's two timestamps.
- The DMG is **not code-signed** in the build: the next step signs with the identity from Settings (`codesign --timestamp`).

Window design (`DMGWindowDesign`): 600 × 320 window, 128-pt icons centred at (150, 105) and (450, 105), no background picture — only a mid-grey arrow on a transparent image (window width × lowest icon y + 60 pt), drawn at 1x and 2x with DPI 72/144; the build joins them into a Retina TIFF. The arrow geometry is read from `appdmg.json`, so editing the JSON moves the arrow too; `DMGWindowDesign.defaultLayout` must match the JSON. The Finder draws a white window behind any background picture, in Light and Dark mode; the user accepted that. Same design as the sibling project Icns creator (`Scripts/dmg-arrow.swift`).

## Build and test

```bash
cd Xcode-project
xcodebuild -project NotarizeDMG.xcodeproj -scheme NotarizeDMG -configuration Debug -derivedDataPath <scratch dir> build
```

There are no unit tests. To check the DMG build without notarizing, compile a tiny harness with `DMGWindowDesign.swift`, `AppdmgBuilder.swift`, `AppdmgPipeline.swift` and `DSStoreWriter.swift` that calls `AppdmgBuilder.prepare(appURL:outputFolder:templateURL:)` (pass `Model/appdmg.json`, there is no bundle) and then `AppdmgBuilder.build` with a `Process`-based runner on any `.app`; open the DMG and look at the window. To compare with the original, build the same spec with the `appdmg` npm CLI (needs Node) and diff the decoded `.DS_Store` records.

## Conventions and cautions

- User-visible strings go through `NSLocalizedString`; add every new key to all five `Localizable.strings` and check them with `plutil -lint`. Strings shown in plain `Text` do not render Markdown (no backticks there); Help bodies do.
- Log messages in `NotarizationManager` are English only (not localized).
- Never run a real notarization (`notarytool submit`) or push/publish without the user's explicit OK: it uses their Apple credentials and is outward-facing.
- Release/publish scripts are not in this repo yet; the user plans to port them from Icns creator later.
- The user writes in Spanish; reply in Spanish.
