import Foundation

/// Builds the DMG with appdmg (LinusU/node-appdmg, npm): `appdmg <json-path> <dmg-path>`.
///
/// The window design lives in `appdmg.json`, bundled with the app (Model/appdmg.json in
/// the Xcode project): window size and position, icon size, icon positions, format and
/// filesystem. It is the same for every DMG; only two values change per app and are
/// filled in here: `title` (the volume name) and the `path` of the `file` entry (the
/// `.app`). NotarizeDMG also draws the `background` itself: a transparent image with only
/// a grey arrow from the app icon to the Applications link (see `DMGWindowDesign`).
///
/// The filled-in JSON and the arrow images go to a new temporary folder; the caller
/// removes `workDirectory` afterwards. appdmg writes the window layout into the DMG's
/// `.DS_Store` without scripting the Finder. The DMG is not code signed here: the next
/// step signs it with the identity set in Settings.
struct AppdmgBuilder {
    struct Invocation {
        /// `[<json-path>, <dmg-path>]`, the arguments for the appdmg executable.
        let arguments: [String]
        let dmgURL: URL
        let title: String
        let workDirectory: URL
    }

    enum BuildError: LocalizedError {
        case templateMissing
        case templateInvalid(String)

        var errorDescription: String? {
            switch self {
            case .templateMissing:
                return "appdmg.json is missing from the app bundle."
            case .templateInvalid(let reason):
                return "appdmg.json is not valid: \(reason)"
            }
        }
    }

    /// appdmg (through macos-alias) cannot handle longer volume names:
    /// https://github.com/LinusU/node-alias/issues/7
    static let maxTitleLength = 27

    static var bundledTemplateURL: URL? {
        Bundle.main.url(forResource: "appdmg", withExtension: "json")
    }

    /// `<CFBundleDisplayName|CFBundleName> <CFBundleShortVersionString>`, falling back to
    /// the `.app` file name; no version part when the app has none.
    static func dmgBaseName(for appURL: URL) -> (name: String, version: String?) {
        let info = NSDictionary(contentsOf: appURL.appendingPathComponent("Contents/Info.plist"))
        func value(_ key: String) -> String? {
            let trimmed = (info?[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        let name = value("CFBundleDisplayName")
            ?? value("CFBundleName")
            ?? appURL.deletingPathExtension().lastPathComponent
        return (name, value("CFBundleShortVersionString"))
    }

    static func dmgFileName(for appURL: URL) -> String {
        let (name, version) = dmgBaseName(for: appURL)
        return version.map { "\(name) \($0).dmg" } ?? "\(name).dmg"
    }

    static func prepare(
        appURL: URL,
        outputFolder: URL,
        templateURL: URL? = bundledTemplateURL
    ) throws -> Invocation {
        guard let templateURL, let data = try? Data(contentsOf: templateURL) else {
            throw BuildError.templateMissing
        }
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw BuildError.templateInvalid(error.localizedDescription)
        }
        guard var spec = parsed as? [String: Any] else {
            throw BuildError.templateInvalid("the top level is not an object")
        }

        let name = dmgBaseName(for: appURL).name
        let title = String(name.prefix(maxTitleLength))
        spec["title"] = title

        // The .app goes into the first `file` entry (added if the template has none).
        var contents = spec["contents"] as? [[String: Any]] ?? []
        if let index = contents.firstIndex(where: { $0["type"] as? String == "file" }) {
            contents[index]["path"] = appURL.path
        } else {
            contents.insert([
                "x": DMGWindowDesign.defaultLayout.appX,
                "y": DMGWindowDesign.defaultLayout.appY,
                "type": "file",
                "path": appURL.path,
            ], at: 0)
        }
        spec["contents"] = contents

        let layout = layout(from: spec)
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotarizeDMG-appdmg", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

            // Paths in the spec are relative to the JSON file, so the arrow sits next to it.
            if let background = spec["background"] as? String, !background.isEmpty {
                let baseName = URL(fileURLWithPath: background).deletingPathExtension().lastPathComponent
                let fileName = "\(baseName).png"
                try DMGWindowDesign.writeArrowPNGs(layout: layout, to: work.appendingPathComponent(fileName))
                spec["background"] = fileName
            }

            let jsonURL = work.appendingPathComponent("appdmg.json")
            let jsonData = try JSONSerialization.data(
                withJSONObject: spec,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
            try jsonData.write(to: jsonURL)

            let dmgURL = outputFolder.appendingPathComponent(dmgFileName(for: appURL))
            return Invocation(
                arguments: [jsonURL.path, dmgURL.path],
                dmgURL: dmgURL,
                title: title,
                workDirectory: work
            )
        } catch {
            try? FileManager.default.removeItem(at: work)
            throw error
        }
    }

    /// Window and icon geometry from the spec, for drawing the arrow.
    private static func layout(from spec: [String: Any]) -> DMGWindowDesign.Layout {
        var layout = DMGWindowDesign.defaultLayout
        if let size = (spec["window"] as? [String: Any])?["size"] as? [String: Any] {
            layout.windowWidth = size["width"] as? Int ?? layout.windowWidth
            layout.windowHeight = size["height"] as? Int ?? layout.windowHeight
        }
        layout.iconSize = spec["icon-size"] as? Int ?? layout.iconSize

        let contents = spec["contents"] as? [[String: Any]] ?? []
        if let app = contents.first(where: { $0["type"] as? String == "file" }) {
            layout.appX = app["x"] as? Int ?? layout.appX
            layout.appY = app["y"] as? Int ?? layout.appY
        }
        if let link = contents.first(where: { $0["type"] as? String == "link" }) {
            layout.applicationsX = link["x"] as? Int ?? layout.applicationsX
            layout.applicationsY = link["y"] as? Int ?? layout.applicationsY
        }
        return layout
    }
}
